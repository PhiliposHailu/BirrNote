import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/locale_provider.dart';
import 'time_roller_column.dart';

class SamsungTimeDialog extends ConsumerStatefulWidget {
  final int initialHour;
  final int initialMinute;
  final Future<void> Function(int hour, int minute) onSave;

  const SamsungTimeDialog({
    super.key,
    required this.initialHour,
    required this.initialMinute,
    required this.onSave,
  });

  @override
  ConsumerState<SamsungTimeDialog> createState() => _SamsungTimeDialogState();
}

class _SamsungTimeDialogState extends ConsumerState<SamsungTimeDialog> {
  late int _selectedHourIndex;
  late int _selectedMinute;
  late int _selectedAmPmIndex;

  @override
  void initState() {
    super.initState();
    _selectedMinute = widget.initialMinute;

    int displayHour = widget.initialHour % 12;
    if (displayHour == 0) displayHour = 12;
    _selectedHourIndex = displayHour - 1;
    _selectedAmPmIndex = widget.initialHour >= 12 ? 1 : 0;
  }

  void _handleSave() {
    final finalHourVal = _selectedHourIndex + 1;
    final isPm = _selectedAmPmIndex == 1;

    int final24hHour = finalHourVal;
    if (isPm) {
      if (finalHourVal != 12) final24hHour += 12;
    } else {
      if (finalHourVal == 12) final24hHour = 0;
    }

    widget.onSave(final24hHour, _selectedMinute);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text(
        ref.watch(trProvider('set_reminder')),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      content: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TimeRollerColumn(
            label: ref.watch(trProvider('hours')),
            maxCount: 12,
            initialItem: _selectedHourIndex,
            is12Hour: true,
            onChanged: (val) => _selectedHourIndex = val,
          ),
          Text(
            ':',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          TimeRollerColumn(
            label: ref.watch(trProvider('minutes')),
            maxCount: 60,
            initialItem: _selectedMinute,
            onChanged: (val) => _selectedMinute = val,
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ref.watch(trProvider('ampm')),
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: 50,
                height: 150,
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    setState(() {});
                    return false;
                  },
                  child: ListWheelScrollView(
                    itemExtent: 50,
                    perspective: 0.005,
                    diameterRatio: 1.2,
                    physics: const FixedExtentScrollPhysics(),
                    controller: FixedExtentScrollController(
                      initialItem: _selectedAmPmIndex,
                    ),
                    onSelectedItemChanged: (index) =>
                        _selectedAmPmIndex = index,
                    children: ['AM', 'PM'].map((label) {
                      final isSelected =
                          (_selectedAmPmIndex == 0 && label == 'AM') ||
                          (_selectedAmPmIndex == 1 && label == 'PM');
                      return Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: isSelected ? 22 : 17,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? colorScheme.onSurface
                                : colorScheme.onSurface.withValues(alpha: 0.4),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(ref.watch(trProvider('cancel'))),
        ),
        FilledButton(
          onPressed: _handleSave,
          child: Text(ref.watch(trProvider('save'))),
        ),
      ],
    );
  }
}
