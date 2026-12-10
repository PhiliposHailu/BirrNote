import 'package:birr_note/core/database/app_database.dart';
import 'package:birr_note/core/utils/calendar_type_provider.dart';
import 'package:birr_note/features/dashboard/data/dashboard_providers.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('resolvePeriodWindow', () {
    test('Gregorian This Month starts on 1st of month and steps cleanly', () {
      final now = DateTime(2026, 12, 10);

      final current = resolvePeriodWindow(
        'This Month',
        0,
        CalendarType.gregorian,
        now,
      );
      expect(current.start, DateTime(2026, 12, 1));
      expect(current.end, DateTime(2027, 1, 1));
      expect(current.label, 'Dec 2026');

      final previous = resolvePeriodWindow(
        'This Month',
        -1,
        CalendarType.gregorian,
        now,
      );
      expect(previous.start, DateTime(2026, 11, 1));
      expect(previous.end, DateTime(2026, 12, 1));
      expect(previous.label, 'Nov 2026');
    });

    test('Ethiopian This Month starts on 1st of Ethiopian month and steps', () {
      final now = DateTime(2026, 12, 10);
      final current = resolvePeriodWindow(
        'This Month',
        0,
        CalendarType.ethiopian,
        now,
      );
      final prev = resolvePeriodWindow(
        'This Month',
        -1,
        CalendarType.ethiopian,
        now,
      );

      expect(current.start, isNotNull);
      expect(current.end, isNotNull);
      expect(prev.end, current.start);
    });
  });

  group('Full-History ExpenseDao Queries', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'watchFullMonthlyTrends returns all months from earliest expense (beyond 3 months)',
      () async {
        final now = DateTime.now();
        final sixMonthsAgo = DateTime(now.year, now.month - 6, 10);
        final lastMonth = DateTime(now.year, now.month - 1, 12);

        await db.expenseDao.insertExpense(
          ExpensesCompanion.insert(
            rawNote: 'Old Expense',
            amount: const Value(500.0),
            category: const Value('Bills'),
            date: sixMonthsAgo,
          ),
        );
        await db.expenseDao.insertExpense(
          ExpensesCompanion.insert(
            rawNote: 'Last Month Expense',
            amount: const Value(300.0),
            category: const Value('Food & Drinks'),
            date: lastMonth,
          ),
        );

        final trends = await db.expenseDao.watchFullMonthlyTrends().first;
        // At least 7 months (6 months ago through current month inclusive)
        expect(trends.length, greaterThanOrEqualTo(7));
        expect(trends.first.total, 500.0);
        expect(trends[trends.length - 2].total, 300.0);
      },
    );

    test(
      'watchTotalSpentByCategory respects exclusive endDate for historical month slicing',
      () async {
        await db.expenseDao.insertExpense(
          ExpensesCompanion.insert(
            rawNote: 'Nov Coffee',
            amount: const Value(100.0),
            category: const Value('Food & Drinks'),
            date: DateTime(2026, 11, 15),
          ),
        );
        await db.expenseDao.insertExpense(
          ExpensesCompanion.insert(
            rawNote: 'Dec Coffee',
            amount: const Value(250.0),
            category: const Value('Food & Drinks'),
            date: DateTime(2026, 12, 2),
          ),
        );

        final novTotals = await db.expenseDao
            .watchTotalSpentByCategory(
              startDate: DateTime(2026, 11, 1),
              endDate: DateTime(2026, 12, 1),
            )
            .first;

        expect(novTotals.length, 1);
        expect(novTotals.first.total, 100.0);
      },
    );
  });
}
