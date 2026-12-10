import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/notifications/notification_service.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../weekly_routine/data/routine_providers.dart';
import 'samsung_time_dialog.dart';

class DailyReminderCard extends ConsumerStatefulWidget {
  const DailyReminderCard({super.key});

  @override
  ConsumerState<DailyReminderCard> createState() => _DailyReminderCardState();
}

class _DailyReminderCardState extends ConsumerState<DailyReminderCard> {
  bool _isEnabled = false;
  int _hour = 18; // Default to 6:00 PM unified check-in
  int _minute = 0;

  final _notificationService = NotificationService();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isEnabled = prefs.getBool('is_reminder_enabled') ?? false;
      _hour = prefs.getInt('reminder_hour') ?? 18;
      _minute = prefs.getInt('reminder_minute') ?? 0;
    });
  }

  String _formatTime12h(int hour, int minute) {
    final amPm = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    final displayMinute = minute.toString().padLeft(2, '0');
    return '$displayHour:$displayMinute $amPm';
  }

  Future<void> _openTimePicker() async {
    final granted = await _notificationService.requestPermission();
    if (!granted) {
      if (mounted) setState(() => _isEnabled = false);
      return;
    }

    final exactGranted = await _notificationService
        .requestExactAlarmsPermission();
    if (!exactGranted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ref.read(trProvider('exact_alarm_warning'))),
          duration: const Duration(seconds: 4),
        ),
      );
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => SamsungTimeDialog(
        initialHour: _hour,
        initialMinute: _minute,
        onSave: (hour, minute) async {
          Navigator.pop(ctx);
          setState(() {
            _isEnabled = true;
            _hour = hour;
            _minute = minute;
          });

          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('is_reminder_enabled', true);
          await prefs.setInt('reminder_hour', hour);
          await prefs.setInt('reminder_minute', minute);

          await _notificationService.scheduleDailyReminder(hour, minute);
          await ref
              .read(routineLogicProvider)
              .rescheduleUnifiedEveningCheckIn();
        },
      ),
    );
  }

  Future<void> _toggleReminder(bool value) async {
    if (value) {
      await _openTimePicker();
    } else {
      setState(() => _isEnabled = false);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_reminder_enabled', false);
      await _notificationService.cancelReminder();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.notifications_active_outlined,
          color: Colors.amber,
          size: 22,
        ),
      ),
      title: Text(
        ref.watch(trProvider('daily_reminder')),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        _isEnabled
            ? '${ref.watch(trProvider('daily_reminder_at'))} ${_formatTime12h(_hour, _minute)}'
            : ref.watch(trProvider('daily_reminder_desc')),
        style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
      ),
      trailing: Switch(value: _isEnabled, onChanged: _toggleReminder),
      onTap: _openTimePicker,
    );
  }
}
