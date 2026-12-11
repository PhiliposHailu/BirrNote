import 'package:abushakir/abushakir.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/dtos/category_sum.dart';
import '../../../core/database/dtos/trend_bar_data.dart';
import '../../../core/utils/calendar_type_provider.dart';
import '../../expense_entry/data/expense_providers.dart';

class PeriodWindow {
  final DateTime? start;
  final DateTime? end;
  final String label;

  const PeriodWindow({
    required this.start,
    required this.end,
    required this.label,
  });
}

const List<String> _gregShortMonths = [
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

const List<String> _etShortMonths = [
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

DateTime _fromEtMidnight(EtDatetime et) {
  final noon = DateTime.fromMillisecondsSinceEpoch(et.moment + 43200000);
  return DateTime(noon.year, noon.month, noon.day);
}

EtDatetime _toEtNoon(DateTime d) {
  final noon = DateTime(d.year, d.month, d.day, 12);
  return EtDatetime.fromMillisecondsSinceEpoch(noon.millisecondsSinceEpoch);
}

/// Computes the exact `[start, end)` calendar window and display label for
/// any negative [offset] (`0` = current period, `-1` = previous period, ...).
PeriodWindow resolvePeriodWindow(
  String activeFilter,
  int offset,
  CalendarType calendarType,
  DateTime nowMidnight,
) {
  final safeOffset = offset > 0 ? 0 : offset;

  if (activeFilter == 'All Time') {
    return const PeriodWindow(start: null, end: null, label: 'All Time');
  }

  if (activeFilter == 'This Week') {
    final currentWeekStart = nowMidnight.subtract(
      Duration(days: nowMidnight.weekday - 1),
    );
    final start = currentWeekStart.add(Duration(days: safeOffset * 7));
    final end = start.add(const Duration(days: 7));
    final endInclusive = end.subtract(const Duration(days: 1));
    final label = calendarType == CalendarType.ethiopian
        ? '${_etShortMonths[_toEtNoon(start).month - 1]} ${_toEtNoon(start).day} – ${_etShortMonths[_toEtNoon(endInclusive).month - 1]} ${_toEtNoon(endInclusive).day}'
        : '${_gregShortMonths[start.month - 1]} ${start.day} – ${_gregShortMonths[endInclusive.month - 1]} ${endInclusive.day}';
    return PeriodWindow(start: start, end: end, label: label);
  }

  if (activeFilter == 'This Month') {
    if (calendarType == CalendarType.ethiopian) {
      final etNow = _toEtNoon(nowMidnight);
      final totalMonths = etNow.year * 13 + (etNow.month - 1) + safeOffset;
      final targetYear = totalMonths ~/ 13;
      final targetMonth = (totalMonths % 13) + 1;
      final start = _fromEtMidnight(
        EtDatetime(year: targetYear, month: targetMonth, day: 1),
      );
      final end = targetMonth == 13
          ? _fromEtMidnight(EtDatetime(year: targetYear + 1, month: 1, day: 1))
          : _fromEtMidnight(
              EtDatetime(year: targetYear, month: targetMonth + 1, day: 1),
            );
      return PeriodWindow(
        start: start,
        end: end,
        label: '${_etShortMonths[targetMonth - 1]} $targetYear',
      );
    }

    final start = DateTime(nowMidnight.year, nowMidnight.month + safeOffset, 1);
    final end = DateTime(start.year, start.month + 1, 1);
    return PeriodWindow(
      start: start,
      end: end,
      label: '${_gregShortMonths[start.month - 1]} ${start.year}',
    );
  }

  if (activeFilter == 'Last 3 Months') {
    if (calendarType == CalendarType.ethiopian) {
      final etNow = _toEtNoon(nowMidnight);
      final anchorTotal = etNow.year * 13 + (etNow.month - 1) + safeOffset * 3;
      final endYear = anchorTotal ~/ 13;
      final endMonth = (anchorTotal % 13) + 1;

      final startTotal = anchorTotal - 2;
      final startYear = startTotal ~/ 13;
      final startMonth = (startTotal % 13) + 1;

      final start = _fromEtMidnight(
        EtDatetime(year: startYear, month: startMonth, day: 1),
      );
      final end = endMonth == 13
          ? _fromEtMidnight(EtDatetime(year: endYear + 1, month: 1, day: 1))
          : _fromEtMidnight(
              EtDatetime(year: endYear, month: endMonth + 1, day: 1),
            );
      return PeriodWindow(
        start: start,
        end: end,
        label:
            '${_etShortMonths[startMonth - 1]} – ${_etShortMonths[endMonth - 1]} $endYear',
      );
    }

    final endAnchor = DateTime(
      nowMidnight.year,
      nowMidnight.month + safeOffset * 3,
      1,
    );
    final start = DateTime(endAnchor.year, endAnchor.month - 2, 1);
    final end = DateTime(endAnchor.year, endAnchor.month + 1, 1);
    return PeriodWindow(
      start: start,
      end: end,
      label:
          '${_gregShortMonths[start.month - 1]} – ${_gregShortMonths[endAnchor.month - 1]} ${endAnchor.year}',
    );
  }

  return PeriodWindow(
    start: nowMidnight.subtract(const Duration(days: 6)),
    end: nowMidnight.add(const Duration(days: 1)),
    label: 'This Week',
  );
}

final chartTypeProvider = StateProvider<String>((ref) => 'Bar');
final timeFilterProvider = StateProvider<String>((ref) => 'This Month');
final periodOffsetProvider = StateProvider<int>((ref) => 0);
final customInspectWindowProvider = StateProvider<PeriodWindow?>((ref) => null);

final activePeriodWindowProvider = Provider<PeriodWindow>((ref) {
  final custom = ref.watch(customInspectWindowProvider);
  if (custom != null) return custom;

  final activeFilter = ref.watch(timeFilterProvider);
  final offset = ref.watch(periodOffsetProvider);
  final calendarType = ref.watch(calendarTypeProvider);
  final nowMidnight = ref.watch(todayProvider);
  return resolvePeriodWindow(activeFilter, offset, calendarType, nowMidnight);
});

final categoryTotalsProvider = StreamProvider<List<CategorySum>>((ref) {
  final expenseDao = ref.watch(expenseDaoProvider);
  final window = ref.watch(activePeriodWindowProvider);
  return expenseDao.watchTotalSpentByCategory(
    startDate: window.start,
    endDate: window.end,
  );
});

final trendTotalsProvider = StreamProvider<List<TrendBarData>>((ref) {
  final expenseDao = ref.watch(expenseDaoProvider);
  final activeFilter = ref.watch(timeFilterProvider);
  final calendarType = ref.watch(calendarTypeProvider);
  ref.watch(todayProvider);
  final isEthiopian = calendarType == CalendarType.ethiopian;

  if (activeFilter == 'This Month') {
    return expenseDao.watchFullWeeklyTrends(isEthiopian: isEthiopian);
  } else if (activeFilter == 'Last 3 Months') {
    return expenseDao.watchFullMonthlyTrends(isEthiopian: isEthiopian);
  } else if (activeFilter == 'All Time') {
    return expenseDao.watchFullYearlyTrends(isEthiopian: isEthiopian);
  } else {
    return expenseDao.watchFullDailyTrends(isEthiopian: isEthiopian);
  }
});

final categoryExpensesProvider = StreamProvider.family<List<Expense>, String>((
  ref,
  categoryName,
) {
  final expenseDao = ref.watch(expenseDaoProvider);
  final window = ref.watch(activePeriodWindowProvider);
  return expenseDao.watchExpensesByCategory(
    categoryName,
    startDate: window.start,
    endDate: window.end,
  );
});
