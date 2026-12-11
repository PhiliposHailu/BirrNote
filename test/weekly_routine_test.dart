import 'package:birr_note/core/database/app_database.dart';
import 'package:birr_note/core/database/daos/weekly_routine_dao.dart';
import 'package:birr_note/core/database/database_provider.dart';
import 'package:birr_note/features/weekly_routine/data/routine_providers.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Drift v4 -> v5 Migration', () {
    test(
      'upgrades v4 database to v5 preserving expenses and creating routine tables',
      () async {
        final db = AppDatabase.forTesting(
          NativeDatabase.memory(
            setup: (rawDb) {
              rawDb.execute('PRAGMA user_version = 4;');
              rawDb.execute('''
              CREATE TABLE expenses (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                raw_note TEXT NOT NULL,
                amount REAL NOT NULL DEFAULT 0.0,
                category TEXT NOT NULL DEFAULT 'Others',
                date INTEGER NOT NULL,
                quantity INTEGER NOT NULL DEFAULT 1,
                is_pending_ai INTEGER NOT NULL DEFAULT 0,
                source TEXT NOT NULL DEFAULT 'manual',
                txn_ref TEXT NULL
              );
            ''');
              rawDb.execute('''
              CREATE TABLE category_options (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL UNIQUE,
                order_index INTEGER NOT NULL DEFAULT 0
              );
            ''');
              rawDb.execute('''
              CREATE TABLE budgets (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                limit_amount REAL NOT NULL,
                period TEXT NOT NULL DEFAULT 'Weekly',
                start_date INTEGER NOT NULL
              );
            ''');
              rawDb.execute('''
              CREATE TABLE amortizations (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                expense_id INTEGER NOT NULL,
                total_amount REAL NOT NULL,
                duration_days INTEGER NOT NULL,
                daily_burden REAL NOT NULL,
                start_date INTEGER NOT NULL,
                end_date INTEGER NOT NULL
              );
            ''');
              rawDb.execute(
                "INSERT INTO expenses (raw_note, amount, category, date) VALUES ('Legacy Coffee', 45.0, 'Food & Drinks', 1765324800);",
              );
            },
          ),
        );
        addTearDown(db.close);

        final existingExpenses = await db.expenseDao.watchExpenses().first;
        expect(existingExpenses.length, 1);
        expect(existingExpenses.first.rawNote, 'Legacy Coffee');

        final id = await db.weeklyRoutineDao.insertItem(
          WeeklyRoutineItemsCompanion.insert(
            title: 'Bus',
            amount: 30.0,
            category: const Value('Transport'),
            daysMask: const Value(0x1F),
            createdAt: DateTime(2026, 12, 10),
          ),
        );
        expect(id, greaterThan(0));
      },
    );
  });

  group('Weekly Routine Lifecycle & 6 PM Auto-Accept', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() {
      SharedPreferences.setMockInitialValues({
        'reminder_hour': 18,
        'reminder_minute': 0,
      });
      db = AppDatabase.forTesting(NativeDatabase.memory());
      container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test(
      'materializes pending before 6 PM, auto-accepts at/after 6 PM idempotently, and supports edit/skip',
      () async {
        final logic = container.read(routineLogicProvider);
        final thursdayMorning = DateTime(2026, 12, 10, 9, 0);

        await logic.addRoutineItem(
          title: 'Morning Taxi',
          amount: 60.0,
          category: 'Transport',
          daysMask: WeeklyRoutineDao.maskForWeekday(DateTime.thursday),
          nowOverride: thursdayMorning,
        );

        // Before 6 PM: materialized as pending, zero expenses logged yet
        await logic.reconcileRoutines(
          nowOverride: DateTime(2026, 12, 10, 14, 0),
        );
        var occs = await db.weeklyRoutineDao.getOccurrencesForDate(
          thursdayMorning,
        );
        expect(occs.length, 1);
        expect(occs.first.status, 'pending');
        expect(await db.expenseDao.watchExpenses().first, isEmpty);

        // At 6:05 PM: auto-accepts into Expenses once
        final logged = await logic.reconcileRoutines(
          nowOverride: DateTime(2026, 12, 10, 18, 5),
        );
        expect(logged, 1);

        // Reconcile again -> idempotent (0 new inserts)
        final loggedAgain = await logic.reconcileRoutines(
          nowOverride: DateTime(2026, 12, 10, 20, 0),
        );
        expect(loggedAgain, 0);

        var expenses = await db.expenseDao.watchExpenses().first;
        expect(expenses.length, 1);
        expect(expenses.first.source, 'routine');
        expect(expenses.first.amount, 60.0);

        // User edits tonight's occurrence -> linked Expense updates atomically
        occs = await db.weeklyRoutineDao.getOccurrencesForDate(thursdayMorning);
        await logic.editTodayOccurrence(
          occurrenceId: occs.first.id,
          title: 'Evening Ride',
          amount: 120.0,
          category: 'Transport',
        );
        expenses = await db.expenseDao.watchExpenses().first;
        expect(expenses.length, 1);
        expect(expenses.first.amount, 120.0);
        expect(expenses.first.rawNote, 'Evening Ride');

        // User skips tonight's occurrence -> linked Expense removed
        await logic.skipTodayOccurrence(occs.first.id);
        expect(await db.expenseDao.watchExpenses().first, isEmpty);
        occs = await db.weeklyRoutineDao.getOccurrencesForDate(thursdayMorning);
        expect(occs.first.status, 'skipped');
      },
    );

    test(
      'backfills missed untouched days automatically on next open without duplicating',
      () async {
        final logic = container.read(routineLogicProvider);
        final mondayMorning = DateTime(2026, 12, 7, 8, 0);

        await logic.addRoutineItem(
          title: 'Lunch',
          amount: 150.0,
          category: 'Food & Drinks',
          daysMask: 0x1F, // Mon-Fri
          nowOverride: mondayMorning,
        );

        // User doesn't open app until Wednesday at 10 AM (before Wednesday 6 PM)
        final wednesdayMorning = DateTime(2026, 12, 9, 10, 0);
        final committed = await logic.reconcileRoutines(
          nowOverride: wednesdayMorning,
        );

        // Monday & Tuesday auto-logged (2 expenses); Wednesday stays pending until 6 PM
        expect(committed, 2);
        final expenses = await db.expenseDao.watchExpenses().first;
        expect(expenses.length, 2);

        final wedOccs = await db.weeklyRoutineDao.getOccurrencesForDate(
          wednesdayMorning,
        );
        expect(wedOccs.length, 1);
        expect(wedOccs.first.status, 'pending');
      },
    );

    test('pause switch prevents reconciliation when active', () async {
      final logic = container.read(routineLogicProvider);
      await logic.addRoutineItem(
        title: 'Coffee',
        amount: 50.0,
        category: 'Food & Drinks',
        daysMask: 0x7F,
        nowOverride: DateTime(2026, 12, 10, 8, 0),
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('weekly_routine_paused', true);

      final committed = await logic.reconcileRoutines(
        nowOverride: DateTime(2026, 12, 10, 19, 0),
      );
      expect(committed, 0);
      expect(await db.expenseDao.watchExpenses().first, isEmpty);
    });

    test(
      'settles older pending occurrences even if all templates are later disabled',
      () async {
        final logic = container.read(routineLogicProvider);
        final monday = DateTime(2026, 12, 7, 9, 0);

        await logic.addRoutineItem(
          title: 'Bus',
          amount: 30.0,
          category: 'Transport',
          daysMask: 0x7F,
          nowOverride: monday,
        );
        // Materialize Monday as pending (9 AM < 6 PM)
        await logic.reconcileRoutines(nowOverride: monday);

        // User disables the template before Tuesday
        final items = await db.weeklyRoutineDao.watchAllItems().first;
        await logic.toggleRoutineItem(items.single.id, false);

        // On Tuesday, Monday's pending occurrence still settles automatically
        final tuesday = DateTime(2026, 12, 8, 10, 0);
        final committed = await logic.reconcileRoutines(nowOverride: tuesday);
        expect(committed, 1);

        final expenses = await db.expenseDao.watchExpenses().first;
        expect(expenses.length, 1);
        expect(expenses.single.rawNote, 'Bus');
      },
    );
  });
}
