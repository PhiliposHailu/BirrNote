import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_provider.dart';
import 'sms_listener_service.dart';
import 'sms_models.dart';

const String kAutoTrackSmsKey = 'auto_track_sms';

class SmsTrackingNotifier extends StateNotifier<bool> {
  SmsTrackingNotifier({bool initial = false}) : super(initial) {
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(kAutoTrackSmsKey) ?? false;
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kAutoTrackSmsKey, enabled);
  }
}

/// Controls whether background SMS tracking is active
final smsTrackingEnabledProvider =
    StateNotifierProvider<SmsTrackingNotifier, bool>((ref) {
      return SmsTrackingNotifier();
    });

class SmsController {
  final Ref _ref;
  SmsController(this._ref);

  Future<void> startIfEnabledAndPermitted() async {
    final prefs = await SharedPreferences.getInstance();
    final isEnabled = prefs.getBool(kAutoTrackSmsKey) ?? false;
    if (!isEnabled) return;

    final status = await Permission.sms.status;
    if (!status.isGranted) {
      await _ref.read(smsTrackingEnabledProvider.notifier).setEnabled(false);
      return;
    }

    final expenseDao = _ref.read(expenseDaoProvider);
    await SmsListenerService().startListening(expenseDao: expenseDao);
  }

  Future<bool> enableAndStart() async {
    final status = await Permission.sms.request();
    if (!status.isGranted) return false;
    await _ref.read(smsTrackingEnabledProvider.notifier).setEnabled(true);
    final expenseDao = _ref.read(expenseDaoProvider);
    await SmsListenerService().startListening(expenseDao: expenseDao);
    return true;
  }

  Future<void> disableAndStop() async {
    await _ref.read(smsTrackingEnabledProvider.notifier).setEnabled(false);
    SmsListenerService().stopListening();
  }
}

final smsControllerProvider = Provider<SmsController>((ref) {
  return SmsController(ref);
});

final pendingSmsTransactionProvider = StateProvider<ParsedBankSms?>(
  (ref) => null,
);
