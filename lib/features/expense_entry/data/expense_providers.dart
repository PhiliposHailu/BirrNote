import 'dart:async';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../core/database/app_database.dart';
export '../../../core/database/app_database.dart' show Expense;
import '../../../core/database/daos/amortization_dao.dart';
import '../../../core/database/daos/category_dao.dart';
import '../../../core/database/daos/expense_dao.dart';
import '../../../core/database/daos/weekly_routine_dao.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/network/ai_service.dart';

/// Parses user-entered monetary strings safely (handles comma grouping) and
/// guarantees a finite positive amount (`> 0`), returning `null` if invalid.
double? parsePositiveMoney(String raw) {
  final normalized = raw.trim().replaceAll(',', '').replaceAll(' ', '');
  if (normalized.isEmpty) return null;
  final parsed = double.tryParse(normalized);
  if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
  return parsed;
}

/// Formats an editable monetary value without losing fractional digits
/// (e.g., `60.0` -> `"60"`, `45.5` -> `"45.5"`).
String formatEditableAmount(double amount) {
  if (!amount.isFinite) return '';
  if (amount == amount.truncateToDouble()) {
    return amount.toStringAsFixed(0);
  }
  return amount
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

class DeletedExpenseSnapshot {
  final Expense expense;
  final Amortization? amortization;
  final RoutineOccurrence? routineOccurrence;

  const DeletedExpenseSnapshot({
    required this.expense,
    this.amortization,
    this.routineOccurrence,
  });
}

// StateProvider to track which pending notes have failed their network request
final failedAiNotesProvider = StateProvider<Set<int>>((ref) => {});

// Smart provider that automatically rolls over at midnight
class TodayNotifier extends StateNotifier<DateTime> {
  Timer? _timer;
  TodayNotifier()
    : super(
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day),
      ) {
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      final now = DateTime.now();
      final todayMidnight = DateTime(now.year, now.month, now.day);
      if (todayMidnight.isAfter(state)) {
        state = todayMidnight;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final todayProvider = StateNotifierProvider<TodayNotifier, DateTime>((ref) {
  return TodayNotifier();
});

// 1. WATCH TODAY'S EXPENSES (For Home Screen)
final expensesStreamProvider = StreamProvider<List<Expense>>((ref) {
  final expenseDao = ref.watch(expenseDaoProvider);
  final today = ref.watch(todayProvider);
  return expenseDao.watchExpensesForDate(today);
});

// 2. WATCH ALL EXPENSES (For Budget Engine)
final allExpensesStreamProvider = StreamProvider<List<Expense>>((ref) {
  final expenseDao = ref.watch(expenseDaoProvider);
  return expenseDao.watchExpenses();
});

// 3. HISTORY FILTER DATE (Normalized to 12:00:00 AM Midnight!)
final historyDateProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

// 4. WATCH EXPENSES FOR SELECTED HISTORY DATE (For History Screen)
final historyExpensesStreamProvider = StreamProvider<List<Expense>>((ref) {
  final expenseDao = ref.watch(expenseDaoProvider);
  final selectedDate = ref.watch(historyDateProvider);
  return expenseDao.watchExpensesForDate(selectedDate);
});

class ExpenseLogic {
  final Ref ref;
  ExpenseLogic(this.ref);

  ExpenseDao get expenseDao => ref.read(expenseDaoProvider);
  CategoryDao get categoryDao => ref.read(categoryDaoProvider);
  AiService get aiService => ref.read(aiServiceProvider);
  AmortizationDao get amortizationDao => ref.read(amortizationDaoProvider);
  WeeklyRoutineDao get weeklyRoutineDao => ref.read(weeklyRoutineDaoProvider);

  Future<AiService> _resolveAiService() async {
    var key = aiService.apiKey;
    if (key == null || key.isEmpty) {
      key = await const FlutterSecureStorage().read(key: 'gemini_api_key');
    }
    if ((aiService.apiKey == null || aiService.apiKey!.isEmpty) &&
        key != null &&
        key.isNotEmpty) {
      return AiService(key, modelName: aiService.modelName);
    }
    return aiService;
  }

  // 1. ADD RAW NOTE (AI Parsing)
  Future<void> addRawNote(String text) async {
    if (text.trim().isEmpty) return;

    final createdAt = DateTime.now();
    final pendingId = await expenseDao.insertExpense(
      ExpensesCompanion.insert(
        rawNote: text,
        date: createdAt,
        isPendingAi: const Value(true),
      ),
    );

    ref.read(failedAiNotesProvider.notifier).update((state) {
      final newState = Set<int>.from(state);
      newState.remove(pendingId);
      return newState;
    });

    try {
      final activeCategories = await categoryDao.getActiveCategories();
      final serviceToUse = await _resolveAiService();

      final parsedList = await serviceToUse.parseNoteToExpenses(
        text,
        activeCategories,
      );

      if (parsedList != null && parsedList.isNotEmpty) {
        await expenseDao.transaction(() async {
          await expenseDao.deleteExpense(pendingId);

          for (final item in parsedList) {
            await expenseDao.insertExpense(
              ExpensesCompanion.insert(
                rawNote: item['extractedNote'].toString(),
                amount: Value((item['amount'] as num).toDouble()),
                category: Value(item['category'].toString()),
                quantity: Value((item['quantity'] as num).toInt()),
                date: createdAt,
                isPendingAi: const Value(false),
              ),
            );
          }
        });
      } else {
        ref
            .read(failedAiNotesProvider.notifier)
            .update((state) => Set.from(state)..add(pendingId));
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error in addRawNote (${e.runtimeType})');
      }
      ref
          .read(failedAiNotesProvider.notifier)
          .update((state) => Set.from(state)..add(pendingId));
    }
  }

  // 2. OFFLINE QUEUE PROCESSOR
  Future<void> syncPendingNotes() async {
    final pendingNotes = await (expenseDao.select(
      expenseDao.expenses,
    )..where((tbl) => tbl.isPendingAi.equals(true))).get();

    if (pendingNotes.isEmpty) return;

    try {
      final activeCategories = await categoryDao.getActiveCategories();
      final serviceToUse = await _resolveAiService();

      for (final note in pendingNotes) {
        ref.read(failedAiNotesProvider.notifier).update((state) {
          final newState = Set<int>.from(state);
          newState.remove(note.id);
          return newState;
        });

        final parsedList = await serviceToUse.parseNoteToExpenses(
          note.rawNote,
          activeCategories,
        );

        if (parsedList != null && parsedList.isNotEmpty) {
          await expenseDao.transaction(() async {
            await expenseDao.deleteExpense(note.id);

            for (final item in parsedList) {
              await expenseDao.insertExpense(
                ExpensesCompanion.insert(
                  rawNote: item['extractedNote'].toString(),
                  amount: Value((item['amount'] as num).toDouble()),
                  category: Value(item['category'].toString()),
                  quantity: Value((item['quantity'] as num).toInt()),
                  date: note.date,
                  isPendingAi: const Value(false),
                ),
              );
            }
          });
        } else {
          ref
              .read(failedAiNotesProvider.notifier)
              .update((state) => Set.from(state)..add(note.id));
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error in syncPendingNotes (${e.runtimeType})');
      }
      for (final note in pendingNotes) {
        ref
            .read(failedAiNotesProvider.notifier)
            .update((state) => Set.from(state)..add(note.id));
      }
    }
  }

  // 3. MANUAL ENTRY
  Future<void> addManualExpense({
    required double amount,
    required String category,
    required int quantity,
    required String note,
    DateTime? date,
    int? amortizeDays,
    String source = 'manual',
    String? txnRef,
  }) async {
    if (!amount.isFinite || amount <= 0) return;
    final expenseDate = date ?? DateTime.now();

    await expenseDao.transaction(() async {
      final expenseId = await expenseDao.insertExpense(
        ExpensesCompanion.insert(
          rawNote: note.trim().isEmpty ? category : note.trim(),
          amount: Value(amount),
          category: Value(category),
          quantity: Value(quantity < 1 ? 1 : quantity),
          date: expenseDate,
          isPendingAi: const Value(false),
          source: Value(source),
          txnRef: Value(txnRef),
        ),
      );

      if (amortizeDays != null && amortizeDays > 1) {
        final startMidnight = DateTime(
          expenseDate.year,
          expenseDate.month,
          expenseDate.day,
        );
        final endMidnight = startMidnight.add(Duration(days: amortizeDays));
        final dailyBurden = amount / amortizeDays;

        await amortizationDao.insertAmortization(
          AmortizationsCompanion.insert(
            expenseId: expenseId,
            totalAmount: amount,
            durationDays: amortizeDays,
            dailyBurden: dailyBurden,
            startDate: startMidnight,
            endDate: endMidnight,
          ),
        );
      }
    });
  }

  // 3.5 SMS TRANSACTION ENTRY
  Future<void> addSmsExpense({
    required double amount,
    required String category,
    required String merchant,
    required String source,
    String? txnRef,
    DateTime? date,
    int? amortizeDays,
  }) async {
    return addManualExpense(
      amount: amount,
      category: category,
      quantity: 1,
      note: merchant,
      date: date,
      amortizeDays: amortizeDays,
      source: source,
      txnRef: txnRef,
    );
  }

  // 4. EDIT EXPENSE
  Future<void> editExpense({
    required int id,
    required double amount,
    required String category,
    required int quantity,
    required String note,
    required DateTime date,
    int? amortizeDays,
  }) async {
    if (!amount.isFinite || amount <= 0) return;

    await expenseDao.transaction(() async {
      await expenseDao.updateExpense(
        ExpensesCompanion(
          id: Value(id),
          rawNote: Value(note.trim().isEmpty ? category : note.trim()),
          amount: Value(amount),
          category: Value(category),
          quantity: Value(quantity < 1 ? 1 : quantity),
          date: Value(date),
          isPendingAi: const Value(false),
        ),
      );

      if (amortizeDays != null && amortizeDays > 1) {
        final startMidnight = DateTime(date.year, date.month, date.day);
        final endMidnight = startMidnight.add(Duration(days: amortizeDays));
        final dailyBurden = amount / amortizeDays;

        await amortizationDao.deleteAmortizationByExpenseId(id);
        await amortizationDao.insertAmortization(
          AmortizationsCompanion.insert(
            expenseId: id,
            totalAmount: amount,
            durationDays: amortizeDays,
            dailyBurden: dailyBurden,
            startDate: startMidnight,
            endDate: endMidnight,
          ),
        );
      } else {
        await amortizationDao.deleteAmortizationByExpenseId(id);
      }
    });
  }

  // 5. ATOMIC DELETE + UNDO SNAPSHOT (Preserves Amortization & Routine Link)
  Future<DeletedExpenseSnapshot?> deleteExpenseForUndo(int id) async {
    final expense = await expenseDao.getExpenseById(id);
    if (expense == null) return null;

    final amortization = await amortizationDao.getAmortizationForExpense(id);
    final routineOccurrence = await weeklyRoutineDao
        .getOccurrenceByLoggedExpenseId(id);
    await expenseDao.deleteExpense(id);
    return DeletedExpenseSnapshot(
      expense: expense,
      amortization: amortization,
      routineOccurrence: routineOccurrence,
    );
  }

  Future<void> restoreDeletedExpense(DeletedExpenseSnapshot snapshot) async {
    await expenseDao.transaction(() async {
      await expenseDao.insertExpense(snapshot.expense.toCompanion(true));
      if (snapshot.amortization != null) {
        await amortizationDao.insertAmortization(
          snapshot.amortization!.toCompanion(true),
        );
      }
      if (snapshot.routineOccurrence != null) {
        await weeklyRoutineDao.relinkOccurrenceExpense(
          occurrenceId: snapshot.routineOccurrence!.id,
          expenseId: snapshot.expense.id,
          status: snapshot.routineOccurrence!.status,
          resolvedAt: snapshot.routineOccurrence!.resolvedAt,
        );
      }
    });
  }

  Future<Amortization?> getAmortizationForExpense(int expenseId) {
    return amortizationDao.getAmortizationForExpense(expenseId);
  }
}

final expenseLogicProvider = Provider<ExpenseLogic>((ref) {
  return ExpenseLogic(ref);
});
