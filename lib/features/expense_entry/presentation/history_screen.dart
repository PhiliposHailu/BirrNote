import 'package:abushakir/abushakir.dart';
import 'package:ethiopian_datetime_picker/ethiopian_datetime_picker.dart'
    as et_picker;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/calendar_type_provider.dart';
import '../../../core/utils/locale_provider.dart';
import '../data/expense_providers.dart';
import 'widgets/manual_entry_sheet.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  List<DateTime> _generateTimelineDates(DateTime selectedDate) {
    final today = DateTime.now();
    final todayMidnight = DateTime(today.year, today.month, today.day);
    final selectedMidnight = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );

    final daysFromToday = todayMidnight.difference(selectedMidnight).inDays;

    int shift = 3;
    if (daysFromToday < 3) {
      shift = daysFromToday;
    }

    return List.generate(7, (index) {
      final diff = shift - index;
      return selectedMidnight.add(Duration(days: diff));
    });
  }

  Future<void> _selectCalendarDate(
    BuildContext context,
    WidgetRef ref,
    DateTime currentDate,
    CalendarType calendarType,
  ) async {
    if (calendarType == CalendarType.ethiopian) {
      final noonCurrent = currentDate.add(const Duration(hours: 12));
      final etCurrent = EtDatetime.fromMillisecondsSinceEpoch(
        noonCurrent.millisecondsSinceEpoch,
      );
      final et_picker.ETDateTime? picked = await et_picker.showETDatePicker(
        context: context,
        initialDate: et_picker.ETDateTime(
          etCurrent.year,
          etCurrent.month,
          etCurrent.day,
        ),
        firstDate: et_picker.ETDateTime(2010, 1, 1),
        lastDate: et_picker.ETDateTime(2030, 13, 6),
      );
      if (picked != null) {
        final etDate = EtDatetime(
          year: picked.year,
          month: picked.month,
          day: picked.day,
        );
        final convertedNoon = DateTime.fromMillisecondsSinceEpoch(
          etDate.moment + 43200000,
        );
        final safeMidnight = DateTime(
          convertedNoon.year,
          convertedNoon.month,
          convertedNoon.day,
        );
        if (!_isSameDay(safeMidnight, currentDate)) {
          ref.read(historyDateProvider.notifier).state = safeMidnight;
        }
      }
    } else {
      final DateTime? picked = await showDatePicker(
        context: context,
        initialDate: currentDate,
        firstDate: DateTime(2020),
        lastDate: DateTime(2030),
      );
      if (picked != null && !_isSameDay(picked, currentDate)) {
        ref.read(historyDateProvider.notifier).state = DateTime(
          picked.year,
          picked.month,
          picked.day,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(historyDateProvider);
    final historyExpenses = ref.watch(historyExpensesStreamProvider);
    final calendarType = ref.watch(calendarTypeProvider);
    final todayMidnight = ref.watch(todayProvider);
    final isTodaySelected = _isSameDay(selectedDate, todayMidnight);
    final colorScheme = Theme.of(context).colorScheme;

    final timelineDates = _generateTimelineDates(selectedDate);
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const etMonths = [
      'Mesk',
      'Tik',
      'Hidar',
      'Tahsas',
      'Tir',
      'Yakatit',
      'Magabit',
      'Miyazya',
      'Ginbot',
      'Sene',
      'Hamle',
      'Nehase',
      'Pagume',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(ref.watch(trProvider('history'))),
        centerTitle: true,
        actions: [
          if (!isTodaySelected)
            TextButton(
              onPressed: () {
                ref.read(historyDateProvider.notifier).state = todayMidnight;
              },
              child: Text(ref.watch(trProvider('today'))),
            ),
          IconButton(
            icon: const Icon(Icons.calendar_today_outlined),
            onPressed: () =>
                _selectCalendarDate(context, ref, selectedDate, calendarType),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (context) => ManualEntrySheet(initialDate: selectedDate),
          );
        },
        tooltip: ref.watch(trProvider('log_past_expense')),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          // 1. 7-DAY TIMELINE STRIP WITH STEP ARROWS
          SizedBox(
            height: 86,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    ref.read(historyDateProvider.notifier).state = selectedDate
                        .subtract(const Duration(days: 1));
                  },
                ),
                Expanded(
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: timelineDates.length,
                    itemBuilder: (context, index) {
                      final date = timelineDates[index];
                      final isSelected = _isSameDay(date, selectedDate);
                      final dayLabel = weekdays[date.weekday - 1];

                      String monthText;
                      String dayText;
                      if (calendarType == CalendarType.ethiopian) {
                        final noonDate = date.add(const Duration(hours: 12));
                        final etDate = EtDatetime.fromMillisecondsSinceEpoch(
                          noonDate.millisecondsSinceEpoch,
                        );
                        monthText = etMonths[etDate.month - 1];
                        dayText = etDate.day.toString();
                      } else {
                        monthText = months[date.month - 1];
                        dayText = date.day.toString();
                      }

                      return GestureDetector(
                        onTap: () {
                          ref.read(historyDateProvider.notifier).state = date;
                        },
                        child: Container(
                          width: 50,
                          margin: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colorScheme.primary
                                : colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                dayLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? colorScheme.onPrimary
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                dayText,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? colorScheme.onPrimary
                                      : colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                monthText,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected
                                      ? colorScheme.onPrimary.withValues(
                                          alpha: 0.85,
                                        )
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: !isTodaySelected
                      ? () {
                          final next = selectedDate.add(
                            const Duration(days: 1),
                          );
                          if (!next.isAfter(todayMidnight)) {
                            ref.read(historyDateProvider.notifier).state = next;
                          }
                        }
                      : null,
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // 2. FILTERED EXPENSE LIST
          Expanded(
            child: historyExpenses.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Text('${ref.watch(trProvider('error_prefix'))}$error'),
              ),
              data: (expenses) {
                if (expenses.isEmpty) {
                  return Center(
                    child: Text(
                      ref.watch(trProvider('no_spending_on_day')),
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: expenses.length,
                  itemBuilder: (context, index) {
                    final expense = expenses[index];

                    return ListTile(
                      onTap: () {
                        if (!expense.isPendingAi) {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (context) =>
                                ManualEntrySheet(existingExpense: expense),
                          );
                        }
                      },
                      leading: const Icon(Icons.receipt_long),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              expense.rawNote,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${expense.amount.toStringAsFixed(2)} ETB',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        expense.quantity > 1
                            ? '${expense.category} × ${expense.quantity}'
                            : expense.category,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: IconButton(
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.error,
                        ),
                        onPressed: () async {
                          final logic = ref.read(expenseLogicProvider);
                          final snapshot = await logic.deleteExpenseForUndo(
                            expense.id,
                          );
                          if (snapshot == null) return;

                          if (context.mounted) {
                            final messenger = ScaffoldMessenger.of(context);
                            messenger.clearSnackBars();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${ref.read(trProvider('deleted'))}"${expense.rawNote}"',
                                ),
                                action: SnackBarAction(
                                  label: ref.read(trProvider('undo')),
                                  onPressed: () async {
                                    await logic.restoreDeletedExpense(snapshot);
                                  },
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
