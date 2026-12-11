import 'package:abushakir/abushakir.dart';
import 'package:drift/drift.dart';
import '../app_database.dart';
import '../dtos/category_sum.dart';
import '../dtos/trend_bar_data.dart';
import '../tables/expenses_table.dart';

part 'expense_dao.g.dart';

@DriftAccessor(tables: [Expenses])
class ExpenseDao extends DatabaseAccessor<AppDatabase> with _$ExpenseDaoMixin {
  ExpenseDao(super.db);

  // 1. Live stream of expenses
  Stream<List<Expense>> watchExpenses() {
    return select(expenses).watch();
  }

  // 2. Insert expense
  Future<int> insertExpense(ExpensesCompanion companion) {
    return into(expenses).insert(companion);
  }

  // 3. Delete expense (atomic with linked amortizations & routine occurrences)
  Future<int> deleteExpense(int id) async {
    return transaction(() async {
      await (delete(
        db.amortizations,
      )..where((tbl) => tbl.expenseId.equals(id))).go();
      await (update(
        db.routineOccurrences,
      )..where((tbl) => tbl.loggedExpenseId.equals(id))).write(
        RoutineOccurrencesCompanion(
          status: const Value('skipped'),
          loggedExpenseId: const Value(null),
          resolvedAt: Value(DateTime.now()),
        ),
      );
      return (delete(expenses)..where((tbl) => tbl.id.equals(id))).go();
    });
  }

  Future<Expense?> getExpenseById(int id) {
    return (select(
      expenses,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  // 3.5 Update expense (preserves omitted columns such as source & txnRef)
  Future<bool> updateExpense(ExpensesCompanion companion) async {
    if (!companion.id.present) return false;
    final updatedRows = await (update(
      expenses,
    )..where((tbl) => tbl.id.equals(companion.id.value))).write(companion);
    return updatedRows > 0;
  }

  // 3.6 Check duplicate transaction reference (for SMS tracking)
  Future<bool> hasExpenseWithTxnRef(String txnRef) async {
    final query = select(expenses)..where((tbl) => tbl.txnRef.equals(txnRef));
    final match = await query.getSingleOrNull();
    return match != null;
  }

  // 3.7 Fetch expense by transaction reference
  Future<Expense?> getExpenseByTxnRef(String txnRef) {
    return (select(
      expenses,
    )..where((tbl) => tbl.txnRef.equals(txnRef))).getSingleOrNull();
  }

  // 4. Pie Chart Query (Group by Category with optional start/end bounds)
  Stream<List<CategorySum>> watchTotalSpentByCategory({
    DateTime? startDate,
    DateTime? endDate,
  }) {
    String sql =
        'SELECT category, SUM(amount) as total FROM expenses WHERE is_pending_ai = 0';
    final List<Variable> variables = [];

    if (startDate != null) {
      sql += ' AND date >= ?';
      variables.add(Variable.withDateTime(startDate));
    }
    if (endDate != null) {
      sql += ' AND date < ?';
      variables.add(Variable.withDateTime(endDate));
    }

    sql += ' GROUP BY category ORDER BY total DESC';

    final query = customSelect(
      sql,
      variables: variables,
      readsFrom: {expenses},
    );

    return query.watch().map((rows) {
      return rows
          .map(
            (row) => CategorySum(
              row.read<String>('category'),
              row.read<double>('total'),
            ),
          )
          .toList();
    });
  }

  // 4.5. Accordion Sub-expenses Query (Highest to Lowest)
  Stream<List<Expense>> watchExpensesByCategory(
    String categoryName, {
    DateTime? startDate,
    DateTime? endDate,
  }) {
    var query = select(expenses)
      ..where(
        (tbl) =>
            tbl.category.equals(categoryName) & tbl.isPendingAi.equals(false),
      );

    if (startDate != null) {
      query = query..where((tbl) => tbl.date.isBiggerOrEqualValue(startDate));
    }
    if (endDate != null) {
      query = query..where((tbl) => tbl.date.isSmallerThanValue(endDate));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm(expression: t.amount, mode: OrderingMode.desc),
      ]);
    return query.watch();
  }

  // Noon-safe Ethiopian calendar helpers
  static EtDatetime _toEtNoon(DateTime date) {
    final noon = DateTime(date.year, date.month, date.day, 12);
    return EtDatetime.fromMillisecondsSinceEpoch(noon.millisecondsSinceEpoch);
  }

  static DateTime _fromEtToMidnight(EtDatetime et) {
    final noon = DateTime.fromMillisecondsSinceEpoch(et.moment + 43200000);
    return DateTime(noon.year, noon.month, noon.day);
  }

  static const List<String> _gregMonths = [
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

  static const List<String> _etMonths = [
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

  // 5. Full-history Daily Trends (earliest expense up to today, capped safely at 180 days minimum for clean UX)
  Stream<List<TrendBarData>> watchFullDailyTrends({bool isEthiopian = false}) {
    return (select(expenses)
          ..where((tbl) => tbl.isPendingAi.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .watch()
        .map((rows) {
          final now = DateTime.now();
          final todayMidnight = DateTime(now.year, now.month, now.day);
          if (rows.isEmpty) {
            return List.generate(7, (i) {
              final d = todayMidnight.subtract(Duration(days: 6 - i));
              return TrendBarData(
                _formatDayLabel(d, isEthiopian: isEthiopian),
                0.0,
                periodStart: d,
                periodEnd: d.add(const Duration(days: 1)),
              );
            });
          }

          final firstRow = rows.first.date;
          final earliestMidnight = DateTime(
            firstRow.year,
            firstRow.month,
            firstRow.day,
          );
          final capStart = todayMidnight.subtract(const Duration(days: 180));
          final minSevenDays = todayMidnight.subtract(const Duration(days: 6));
          DateTime startDay = earliestMidnight.isBefore(capStart)
              ? capStart
              : earliestMidnight;
          if (startDay.isAfter(minSevenDays)) {
            startDay = minSevenDays;
          }

          final Map<DateTime, double> dayTotals = {};
          for (
            var d = startDay;
            !d.isAfter(todayMidnight);
            d = d.add(const Duration(days: 1))
          ) {
            dayTotals[d] = 0.0;
          }

          for (final row in rows) {
            final day = DateTime(row.date.year, row.date.month, row.date.day);
            if (!day.isBefore(startDay) && !day.isAfter(todayMidnight)) {
              dayTotals[day] = (dayTotals[day] ?? 0.0) + row.amount;
            }
          }

          return dayTotals.entries.map((entry) {
            return TrendBarData(
              _formatDayLabel(entry.key, isEthiopian: isEthiopian),
              entry.value,
              periodStart: entry.key,
              periodEnd: entry.key.add(const Duration(days: 1)),
            );
          }).toList();
        });
  }

  String _formatDayLabel(DateTime d, {required bool isEthiopian}) {
    if (isEthiopian) {
      final et = _toEtNoon(d);
      return '${_etMonths[et.month - 1]} ${et.day}';
    }
    return '${_gregMonths[d.month - 1]} ${d.day}';
  }

  // 6. Full-history Weekly Trends (Monday-anchored weeks from earliest expense up to current week)
  Stream<List<TrendBarData>> watchFullWeeklyTrends({bool isEthiopian = false}) {
    return (select(expenses)
          ..where((tbl) => tbl.isPendingAi.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .watch()
        .map((rows) {
          final now = DateTime.now();
          final todayMidnight = DateTime(now.year, now.month, now.day);
          final currentWeekStart = todayMidnight.subtract(
            Duration(days: todayMidnight.weekday - 1),
          );

          if (rows.isEmpty) {
            return List.generate(4, (i) {
              final ws = currentWeekStart.subtract(Duration(days: (3 - i) * 7));
              return TrendBarData(
                _formatDayLabel(ws, isEthiopian: isEthiopian),
                0.0,
                periodStart: ws,
                periodEnd: ws.add(const Duration(days: 7)),
              );
            });
          }

          final firstRow = rows.first.date;
          final earliestMidnight = DateTime(
            firstRow.year,
            firstRow.month,
            firstRow.day,
          );
          final earliestWeekStart = earliestMidnight.subtract(
            Duration(days: earliestMidnight.weekday - 1),
          );
          final minFourWeeks = currentWeekStart.subtract(
            const Duration(days: 21),
          );
          final startWeek = earliestWeekStart.isBefore(minFourWeeks)
              ? earliestWeekStart
              : minFourWeeks;

          final Map<DateTime, double> weekTotals = {};
          for (
            var w = startWeek;
            !w.isAfter(currentWeekStart);
            w = w.add(const Duration(days: 7))
          ) {
            weekTotals[w] = 0.0;
          }

          for (final row in rows) {
            final day = DateTime(row.date.year, row.date.month, row.date.day);
            final weekStart = day.subtract(Duration(days: day.weekday - 1));
            if (weekTotals.containsKey(weekStart)) {
              weekTotals[weekStart] = weekTotals[weekStart]! + row.amount;
            }
          }

          return weekTotals.entries.map((entry) {
            return TrendBarData(
              _formatDayLabel(entry.key, isEthiopian: isEthiopian),
              entry.value,
              periodStart: entry.key,
              periodEnd: entry.key.add(const Duration(days: 7)),
            );
          }).toList();
        });
  }

  // 7. Full-history Monthly Trends (true calendar months from earliest expense to current month)
  Stream<List<TrendBarData>> watchFullMonthlyTrends({
    bool isEthiopian = false,
  }) {
    return (select(expenses)
          ..where((tbl) => tbl.isPendingAi.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .watch()
        .map((rows) {
          final now = DateTime.now();

          if (isEthiopian) {
            final etNow = _toEtNoon(now);
            final currentKey = etNow.year * 13 + (etNow.month - 1);
            int startKey = currentKey - 2;

            if (rows.isNotEmpty) {
              final etFirst = _toEtNoon(rows.first.date);
              final firstKey = etFirst.year * 13 + (etFirst.month - 1);
              if (firstKey < startKey) startKey = firstKey;
            }

            final Map<int, double> monthTotals = {};
            for (int k = startKey; k <= currentKey; k++) {
              monthTotals[k] = 0.0;
            }
            for (final row in rows) {
              final etRow = _toEtNoon(row.date);
              final k = etRow.year * 13 + (etRow.month - 1);
              if (monthTotals.containsKey(k)) {
                monthTotals[k] = monthTotals[k]! + row.amount;
              }
            }

            return monthTotals.entries.map((entry) {
              final year = entry.key ~/ 13;
              final month = (entry.key % 13) + 1;
              final pStart = _fromEtToMidnight(
                EtDatetime(year: year, month: month, day: 1),
              );
              final pEnd = month == 13
                  ? _fromEtToMidnight(
                      EtDatetime(year: year + 1, month: 1, day: 1),
                    )
                  : _fromEtToMidnight(
                      EtDatetime(year: year, month: month + 1, day: 1),
                    );
              final shortYr = (year % 100).toString().padLeft(2, '0');
              return TrendBarData(
                "${_etMonths[month - 1]} '$shortYr",
                entry.value,
                periodStart: pStart,
                periodEnd: pEnd,
              );
            }).toList();
          } else {
            final currentKey = now.year * 12 + (now.month - 1);
            int startKey = currentKey - 2;

            if (rows.isNotEmpty) {
              final first = rows.first.date;
              final firstKey = first.year * 12 + (first.month - 1);
              if (firstKey < startKey) startKey = firstKey;
            }

            final Map<int, double> monthTotals = {};
            for (int k = startKey; k <= currentKey; k++) {
              monthTotals[k] = 0.0;
            }
            for (final row in rows) {
              final k = row.date.year * 12 + (row.date.month - 1);
              if (monthTotals.containsKey(k)) {
                monthTotals[k] = monthTotals[k]! + row.amount;
              }
            }

            return monthTotals.entries.map((entry) {
              final year = entry.key ~/ 12;
              final month = (entry.key % 12) + 1;
              final pStart = DateTime(year, month, 1);
              final pEnd = DateTime(year, month + 1, 1);
              final shortYr = (year % 100).toString().padLeft(2, '0');
              return TrendBarData(
                "${_gregMonths[month - 1]} '$shortYr",
                entry.value,
                periodStart: pStart,
                periodEnd: pEnd,
              );
            }).toList();
          }
        });
  }

  // 7.5 Full-history Yearly Trends
  Stream<List<TrendBarData>> watchFullYearlyTrends({bool isEthiopian = false}) {
    return (select(expenses)
          ..where((tbl) => tbl.isPendingAi.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .watch()
        .map((rows) {
          final now = DateTime.now();
          final currentYear = isEthiopian ? _toEtNoon(now).year : now.year;
          int startYear = currentYear - 2;

          if (rows.isNotEmpty) {
            final firstYear = isEthiopian
                ? _toEtNoon(rows.first.date).year
                : rows.first.date.year;
            if (firstYear < startYear) startYear = firstYear;
          }

          final Map<int, double> yearTotals = {};
          for (int y = startYear; y <= currentYear; y++) {
            yearTotals[y] = 0.0;
          }

          for (final row in rows) {
            final y = isEthiopian ? _toEtNoon(row.date).year : row.date.year;
            if (yearTotals.containsKey(y)) {
              yearTotals[y] = yearTotals[y]! + row.amount;
            }
          }

          return yearTotals.entries.map((entry) {
            final y = entry.key;
            final pStart = isEthiopian
                ? _fromEtToMidnight(EtDatetime(year: y, month: 1, day: 1))
                : DateTime(y, 1, 1);
            final pEnd = isEthiopian
                ? _fromEtToMidnight(EtDatetime(year: y + 1, month: 1, day: 1))
                : DateTime(y + 1, 1, 1);
            return TrendBarData(
              y.toString(),
              entry.value,
              periodStart: pStart,
              periodEnd: pEnd,
            );
          }).toList();
        });
  }

  // Retained legacy aliases delegating to full-history methods
  Stream<List<TrendBarData>> watchWeeklyTrends({bool isEthiopian = false}) =>
      watchFullDailyTrends(isEthiopian: isEthiopian);

  Stream<List<TrendBarData>> watchMonthlyTrends({bool isEthiopian = false}) =>
      watchFullWeeklyTrends(isEthiopian: isEthiopian);

  Stream<List<TrendBarData>> watchQuarterlyTrends({bool isEthiopian = false}) =>
      watchFullMonthlyTrends(isEthiopian: isEthiopian);

  Stream<List<TrendBarData>> watchYearlyTrends({bool isEthiopian = false}) =>
      watchFullYearlyTrends(isEthiopian: isEthiopian);

  Future<List<CategorySum>> getCategoryTotals() async {
    final query = customSelect(
      'SELECT category, SUM(amount) as total FROM expenses WHERE is_pending_ai = 0 GROUP BY category',
      readsFrom: {expenses},
    );
    final rows = await query.get();
    return rows
        .map(
          (row) => CategorySum(
            row.read<String>('category'),
            row.read<double>('total'),
          ),
        )
        .toList();
  }

  Stream<List<Expense>> watchTodaysExpenses() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
    return (select(
      expenses,
    )..where((tbl) => tbl.date.isBetweenValues(start, end))).watch();
  }

  Stream<List<Expense>> watchExpensesForDate(DateTime selectedDate) {
    final start = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );
    final end = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      23,
      59,
      59,
    );
    return (select(
      expenses,
    )..where((tbl) => tbl.date.isBetweenValues(start, end))).watch();
  }

  Future<List<Expense>> getExpensesForLastQuarter() {
    final now = DateTime.now();
    final limitDate = DateTime(now.year, now.month - 2, 1);
    return (select(expenses)
          ..where(
            (tbl) =>
                tbl.isPendingAi.equals(false) &
                tbl.date.isBiggerOrEqualValue(limitDate),
          )
          ..orderBy([
            (t) => OrderingTerm(expression: t.date, mode: OrderingMode.asc),
          ]))
        .get();
  }
}
