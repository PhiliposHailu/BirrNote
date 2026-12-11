import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:birr_note/core/database/app_database.dart';
import 'package:birr_note/core/database/daos/weekly_routine_dao.dart';
import 'package:birr_note/core/database/database_provider.dart';
import 'package:birr_note/core/network/ai_service.dart';
import 'package:birr_note/features/expense_entry/data/expense_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  group('parsePositiveMoney & AiService sanitization', () {
    test(
      'parses comma-grouped positive amounts and rejects invalid values',
      () {
        expect(parsePositiveMoney('1,250.50'), 1250.5);
        expect(parsePositiveMoney(' 45 '), 45.0);
        expect(parsePositiveMoney('0'), isNull);
        expect(parsePositiveMoney('-25'), isNull);
        expect(parsePositiveMoney('abc'), isNull);
        expect(parsePositiveMoney('NaN'), isNull);
        expect(formatEditableAmount(60.0), '60');
        expect(formatEditableAmount(45.5), '45.5');
        expect(formatEditableAmount(45.25), '45.25');
      },
    );

    test(
      'sanitizes AI JSON items and clamps invalid quantities/categories',
      () {
        final sanitized = AiService.sanitizeParsedItems(
          [
            {
              'extractedNote': 'Macchiato',
              'amount': 45,
              'category': 'food & drinks',
              'quantity': 2.0,
            },
            {
              'extractedNote': 'Bad zero',
              'amount': 0,
              'category': 'Transport',
              'quantity': 1,
            },
            {
              'extractedNote': 'Unknown cat',
              'amount': '120.50',
              'category': 'MadeUpCategory',
              'quantity': 0,
            },
          ],
          ['Food & Drinks', 'Transport', 'Others'],
        );

        expect(sanitized.length, 2);
        expect(sanitized[0]['category'], 'Food & Drinks');
        expect(sanitized[0]['quantity'], 2);
        expect(sanitized[1]['amount'], 120.5);
        expect(sanitized[1]['category'], 'Others');
        expect(sanitized[1]['quantity'], 1);
      },
    );
  });

  group('ExpenseLogic regression checks', () {
    test(
      'editExpense deletes existing amortization when spread cost is turned off',
      () async {
        final logic = container.read(expenseLogicProvider);
        final date = DateTime(2026, 12, 10, 12);

        await logic.addManualExpense(
          amount: 700,
          category: 'Bills',
          quantity: 1,
          note: 'Internet bundle',
          date: date,
          amortizeDays: 7,
        );

        final expenses = await db.expenseDao.watchExpenses().first;
        expect(expenses.length, 1);
        final expense = expenses.first;
        expect(
          await db.amortizationDao.getAmortizationForExpense(expense.id),
          isNotNull,
        );

        await logic.editExpense(
          id: expense.id,
          amount: 700,
          category: 'Bills',
          quantity: 1,
          note: 'Internet bundle',
          date: date,
          amortizeDays: null,
        );

        expect(
          await db.amortizationDao.getAmortizationForExpense(expense.id),
          isNull,
        );
      },
    );

    test(
      'deleteExpenseForUndo and restoreDeletedExpense restore expense and amortization',
      () async {
        final logic = container.read(expenseLogicProvider);
        final date = DateTime(2026, 12, 10, 9);

        await logic.addManualExpense(
          amount: 1400,
          category: 'Shopping',
          quantity: 1,
          note: 'Shoes',
          date: date,
          amortizeDays: 14,
        );

        final expenses = await db.expenseDao.watchExpenses().first;
        final id = expenses.first.id;

        final snapshot = await logic.deleteExpenseForUndo(id);
        expect(snapshot, isNotNull);
        expect(snapshot!.amortization, isNotNull);
        expect(await db.expenseDao.watchExpenses().first, isEmpty);
        expect(await db.amortizationDao.getAmortizationForExpense(id), isNull);

        await logic.restoreDeletedExpense(snapshot);
        final restoredExpenses = await db.expenseDao.watchExpenses().first;
        expect(restoredExpenses.length, 1);
        expect(restoredExpenses.first.id, id);
        final restoredAmort = await db.amortizationDao
            .getAmortizationForExpense(id);
        expect(restoredAmort, isNotNull);
        expect(restoredAmort!.durationDays, 14);
      },
    );

    test(
      'editExpense preserves SMS source and txnRef columns instead of resetting to manual',
      () async {
        final logic = container.read(expenseLogicProvider);
        final date = DateTime(2026, 12, 10, 11);

        await logic.addSmsExpense(
          amount: 250.0,
          category: 'Food & Drinks',
          merchant: 'Tomoca Coffee',
          source: 'sms_telebirr',
          txnRef: 'FT998877',
          date: date,
        );

        final inserted = (await db.expenseDao.watchExpenses().first).single;
        expect(inserted.source, 'sms_telebirr');
        expect(inserted.txnRef, 'FT998877');

        await logic.editExpense(
          id: inserted.id,
          amount: 275.0,
          category: 'Food & Drinks',
          quantity: 1,
          note: 'Tomoca Coffee + Tip',
          date: date,
        );

        final updated = await db.expenseDao.getExpenseById(inserted.id);
        expect(updated, isNotNull);
        expect(updated!.amount, 275.0);
        expect(updated.source, 'sms_telebirr');
        expect(updated.txnRef, 'FT998877');
      },
    );

    test(
      'deleteExpenseForUndo marks linked RoutineOccurrence skipped and restoreDeletedExpense relinks it',
      () async {
        final logic = container.read(expenseLogicProvider);
        final day = DateTime(2026, 12, 10);

        await db.weeklyRoutineDao.insertItem(
          WeeklyRoutineItemsCompanion.insert(
            title: 'Lunch',
            amount: 150.0,
            category: const Value('Food & Drinks'),
            daysMask: Value(WeeklyRoutineDao.maskForWeekday(day.weekday)),
            createdAt: day,
          ),
        );
        await db.weeklyRoutineDao.materializeForDate(day);
        await db.weeklyRoutineDao.acceptPendingForDate(day);

        final loggedExpense =
            (await db.expenseDao.watchExpenses().first).single;
        final snapshot = await logic.deleteExpenseForUndo(loggedExpense.id);
        expect(snapshot, isNotNull);
        expect(snapshot!.routineOccurrence, isNotNull);

        var occ = (await db.weeklyRoutineDao.getOccurrencesForDate(day)).single;
        expect(occ.status, 'skipped');
        expect(occ.loggedExpenseId, isNull);

        await logic.restoreDeletedExpense(snapshot);
        occ = (await db.weeklyRoutineDao.getOccurrencesForDate(day)).single;
        expect(occ.status, 'accepted');
        expect(occ.loggedExpenseId, loggedExpense.id);
      },
    );
  });
}
