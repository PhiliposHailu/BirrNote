import 'package:abushakir/abushakir.dart';
import 'package:birr_note/core/database/app_database.dart';
import 'package:birr_note/core/database/database_provider.dart';
import 'package:birr_note/core/utils/calendar_type_provider.dart';
import 'package:birr_note/features/expense_entry/data/budget_providers.dart';
import 'package:birr_note/features/expense_entry/data/expense_providers.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedTodayNotifier extends TodayNotifier {
  final DateTime fixed;
  _FixedTodayNotifier(this.fixed);

  @override
  DateTime get state => fixed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test(
    'budgetEngineProvider reserves pending routines without double-counting once committed',
    () async {
      final fixedToday = DateTime(2026, 12, 10); // Thursday
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          todayProvider.overrideWith((ref) => _FixedTodayNotifier(fixedToday)),
        ],
      );

      // Keep budgetEngineProvider & upstream streams actively subscribed
      final sub = container.listen(budgetEngineProvider, (_, _) {});

      await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              limitAmount: 500.0,
              period: const Value('Daily'),
              startDate: fixedToday,
            ),
          );

      final itemId = await db.weeklyRoutineDao.insertItem(
        WeeklyRoutineItemsCompanion.insert(
          title: 'Taxi',
          amount: 120.0,
          category: const Value('Transport'),
          daysMask: const Value(1 << 3),
          createdAt: fixedToday,
        ),
      );
      expect(itemId, greaterThan(0));

      await db.weeklyRoutineDao.materializeForDate(fixedToday);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final powerPending = container.read(budgetEngineProvider);
      expect(powerPending.hasBudget, isTrue);
      expect(powerPending.pendingRoutineCount, 1);
      expect(powerPending.pendingRoutineAmount, 120.0);
      expect(powerPending.todaySpendingPower, closeTo(380.0, 0.01));

      await db.weeklyRoutineDao.acceptPendingForDate(
        fixedToday,
        logTimestamp: DateTime(2026, 12, 10, 18, 0),
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final powerCommitted = container.read(budgetEngineProvider);
      expect(powerCommitted.pendingRoutineCount, 0);
      expect(powerCommitted.pendingRoutineAmount, 0.0);
      // Still 380.0 ETB — zero double-counting!
      expect(powerCommitted.todaySpendingPower, closeTo(380.0, 0.01));

      sub.close();
    },
  );

  test(
    'budgetEngineProvider uses noon-safe Ethiopian calendar boundaries for Monthly budgets',
    () async {
      // Tahsas 1, 2019 EC -> Dec 10, 2026 (30-day Ethiopian month)
      final etDay1Noon = DateTime.fromMillisecondsSinceEpoch(
        EtDatetime(year: 2019, month: 4, day: 1).moment + 43200000,
      );
      final fixedToday = DateTime(
        etDay1Noon.year,
        etDay1Noon.month,
        etDay1Noon.day,
      );

      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          todayProvider.overrideWith((ref) => _FixedTodayNotifier(fixedToday)),
          calendarTypeProvider.overrideWith(
            (ref) => CalendarTypeNotifier(initial: CalendarType.ethiopian),
          ),
        ],
      );

      final sub = container.listen(budgetEngineProvider, (_, _) {});

      await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              limitAmount: 3000.0, // 100 ETB/day across 30-day Ethiopian month
              period: const Value('Monthly'),
              startDate: fixedToday,
            ),
          );

      // Early morning expense (00:30 local) on Tahsas 1 must count in Tahsas
      await db.expenseDao.insertExpense(
        ExpensesCompanion.insert(
          rawNote: 'Early Breakfast',
          amount: const Value(40.0),
          category: const Value('Food & Drinks'),
          date: fixedToday.add(const Duration(minutes: 30)),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final power = container.read(budgetEngineProvider);
      expect(power.hasBudget, isTrue);
      expect(power.dailyLimit, closeTo(100.0, 0.01));
      // Day 1 allowance (100) - 40 spent = 60.0 ETB
      expect(power.todaySpendingPower, closeTo(60.0, 0.01));

      sub.close();
    },
  );
}
