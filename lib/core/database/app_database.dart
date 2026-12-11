import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'daos/amortization_dao.dart';
import 'daos/budget_dao.dart';
import 'daos/category_dao.dart';
import 'daos/expense_dao.dart';
import 'daos/weekly_routine_dao.dart';
import 'tables/amortizations_table.dart';
import 'tables/budgets_table.dart';
import 'tables/category_options_table.dart';
import 'tables/expenses_table.dart';
import 'tables/routine_occurrences_table.dart';
import 'tables/weekly_routine_items_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Expenses,
    CategoryOptions,
    Budgets,
    Amortizations,
    WeeklyRoutineItems,
    RoutineOccurrences,
  ],
  daos: [ExpenseDao, CategoryDao, BudgetDao, AmortizationDao, WeeklyRoutineDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.forTesting(super.e);

  /// Flushes any WAL frames into the main SQLite file prior to Cloud backup.
  Future<void> checkpointWal() async {
    await customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
  }

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
      onCreate: (m) async {
        await m.createAll();

        final defaultCategories = [
          'Food & Drinks',
          'Transport',
          'Shopping',
          'Bills',
          'Others',
        ];

        for (int i = 0; i < defaultCategories.length; i++) {
          await into(categoryOptions).insert(
            CategoryOptionsCompanion.insert(
              name: defaultCategories[i],
              orderIndex: Value(i),
            ),
          );
        }
      },
      onUpgrade: (m, from, to) async {
        if (from < 2) {
          await m.createTable(budgets);
        }

        if (from < 3) {
          await m.addColumn(categoryOptions, categoryOptions.orderIndex);
          await m.addColumn(budgets, budgets.limitAmount);
          await m.addColumn(budgets, budgets.period);
          await customStatement(
            'UPDATE budgets SET limit_amount = weekly_limit WHERE limit_amount IS NULL',
          );
        }

        if (from < 4) {
          await m.createTable(amortizations);
          await m.addColumn(expenses, expenses.source);
          await m.addColumn(expenses, expenses.txnRef);
        }

        if (from < 5) {
          await m.createTable(weeklyRoutineItems);
          await m.createTable(routineOccurrences);
        }
      },
    );
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'birr_note_db.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
