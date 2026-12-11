import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/expenses_table.dart';
import '../tables/routine_occurrences_table.dart';
import '../tables/weekly_routine_items_table.dart';

part 'weekly_routine_dao.g.dart';

@DriftAccessor(tables: [WeeklyRoutineItems, RoutineOccurrences, Expenses])
class WeeklyRoutineDao extends DatabaseAccessor<AppDatabase>
    with _$WeeklyRoutineDaoMixin {
  WeeklyRoutineDao(super.db);

  static int maskForWeekday(int weekday) => 1 << (weekday - 1);

  static bool matchesWeekday(int daysMask, int weekday) =>
      (daysMask & maskForWeekday(weekday)) != 0;

  static DateTime normalizeMidnight(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day);

  // ---------------------------------------------------------------------------
  // TEMPLATE CRUD
  // ---------------------------------------------------------------------------

  Stream<List<WeeklyRoutineItem>> watchAllItems() {
    return (select(
      weeklyRoutineItems,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).watch();
  }

  Future<List<WeeklyRoutineItem>> getEnabledItems() {
    return (select(weeklyRoutineItems)
          ..where((t) => t.isEnabled.equals(true))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  Future<int> insertItem(WeeklyRoutineItemsCompanion companion) {
    return into(weeklyRoutineItems).insert(companion);
  }

  Future<void> updateItem({
    required int id,
    required String title,
    required double amount,
    required String category,
    required int daysMask,
    required bool isEnabled,
    DateTime? syncPendingDate,
  }) async {
    if (!amount.isFinite || amount <= 0 || daysMask == 0) return;

    await transaction(() async {
      await (update(weeklyRoutineItems)..where((t) => t.id.equals(id))).write(
        WeeklyRoutineItemsCompanion(
          title: Value(title.trim()),
          amount: Value(amount),
          category: Value(category),
          daysMask: Value(daysMask),
          isEnabled: Value(isEnabled),
        ),
      );

      if (syncPendingDate != null) {
        final targetMidnight = normalizeMidnight(syncPendingDate);
        final matchesToday =
            isEnabled && matchesWeekday(daysMask, targetMidnight.weekday);

        if (!matchesToday) {
          await (delete(routineOccurrences)..where(
                (t) =>
                    t.routineItemId.equals(id) &
                    t.occurrenceDate.equals(targetMidnight) &
                    t.status.equals('pending'),
              ))
              .go();
        } else {
          await (update(routineOccurrences)..where(
                (t) =>
                    t.routineItemId.equals(id) &
                    t.occurrenceDate.equals(targetMidnight) &
                    t.status.equals('pending'),
              ))
              .write(
                RoutineOccurrencesCompanion(
                  plannedTitle: Value(title.trim()),
                  plannedAmount: Value(amount),
                  plannedCategory: Value(category),
                ),
              );
        }
      }
    });
  }

  Future<void> toggleItemEnabled(
    int id,
    bool isEnabled, {
    DateTime? syncPendingDate,
  }) async {
    await transaction(() async {
      await (update(weeklyRoutineItems)..where((t) => t.id.equals(id))).write(
        WeeklyRoutineItemsCompanion(isEnabled: Value(isEnabled)),
      );

      if (!isEnabled && syncPendingDate != null) {
        final targetMidnight = normalizeMidnight(syncPendingDate);
        await (delete(routineOccurrences)..where(
              (t) =>
                  t.routineItemId.equals(id) &
                  t.occurrenceDate.equals(targetMidnight) &
                  t.status.equals('pending'),
            ))
            .go();
      }
    });
  }

  Future<void> deleteItem(int id, {DateTime? currentDate}) async {
    await transaction(() async {
      if (currentDate != null) {
        final todayMidnight = normalizeMidnight(currentDate);
        await (delete(routineOccurrences)..where(
              (t) =>
                  t.routineItemId.equals(id) &
                  t.occurrenceDate.isBiggerOrEqualValue(todayMidnight) &
                  t.status.equals('pending'),
            ))
            .go();
      }
      await (delete(weeklyRoutineItems)..where((t) => t.id.equals(id))).go();
    });
  }

  // ---------------------------------------------------------------------------
  // OCCURRENCES QUERIES & ATOMIC RECONCILIATION
  // ---------------------------------------------------------------------------

  Stream<List<RoutineOccurrence>> watchOccurrencesForDate(DateTime date) {
    final dayMidnight = normalizeMidnight(date);
    return (select(routineOccurrences)
          ..where((t) => t.occurrenceDate.equals(dayMidnight))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Future<List<RoutineOccurrence>> getOccurrencesForDate(DateTime date) {
    final dayMidnight = normalizeMidnight(date);
    return (select(routineOccurrences)
          ..where((t) => t.occurrenceDate.equals(dayMidnight))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  Future<List<RoutineOccurrence>> getPendingOccurrencesBefore(
    DateTime dateMidnight,
  ) {
    final normalized = normalizeMidnight(dateMidnight);
    return (select(routineOccurrences)
          ..where(
            (t) =>
                t.occurrenceDate.isSmallerThanValue(normalized) &
                t.status.equals('pending'),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.occurrenceDate)]))
        .get();
  }

  /// Idempotently creates `'pending'` occurrences for [dateMidnight] for any
  /// enabled template whose `createdAt` is on or before [dateMidnight] and
  /// whose weekday bit matches.
  Future<void> materializeForDate(DateTime dateMidnight) async {
    final targetDay = normalizeMidnight(dateMidnight);
    final endOfTargetDay = DateTime(
      targetDay.year,
      targetDay.month,
      targetDay.day,
      23,
      59,
      59,
    );

    await transaction(() async {
      final items = await getEnabledItems();
      final existing = await getOccurrencesForDate(targetDay);
      final existingTemplateIds = existing
          .map((o) => o.routineItemId)
          .whereType<int>()
          .toSet();

      for (final item in items) {
        if (!matchesWeekday(item.daysMask, targetDay.weekday)) continue;
        if (item.createdAt.isAfter(endOfTargetDay)) continue;
        if (existingTemplateIds.contains(item.id)) continue;

        await into(routineOccurrences).insert(
          RoutineOccurrencesCompanion.insert(
            routineItemId: Value(item.id),
            occurrenceDate: targetDay,
            plannedTitle: item.title,
            plannedAmount: item.amount,
            plannedCategory: Value(item.category),
            status: const Value('pending'),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  /// Atomically commits all `'pending'` occurrences on [dateMidnight] as
  /// `'accepted'` expenses (`source = 'routine'`).
  Future<int> acceptPendingForDate(
    DateTime dateMidnight, {
    DateTime? logTimestamp,
  }) async {
    final targetDay = normalizeMidnight(dateMidnight);
    final effectiveTimestamp =
        logTimestamp ??
        DateTime(targetDay.year, targetDay.month, targetDay.day, 18, 0);
    int committed = 0;

    await transaction(() async {
      final pending =
          await (select(routineOccurrences)..where(
                (t) =>
                    t.occurrenceDate.equals(targetDay) &
                    t.status.equals('pending'),
              ))
              .get();

      for (final occ in pending) {
        final expenseId = await into(expenses).insert(
          ExpensesCompanion.insert(
            rawNote: occ.plannedTitle,
            amount: Value(occ.plannedAmount),
            category: Value(occ.plannedCategory),
            quantity: const Value(1),
            date: effectiveTimestamp,
            isPendingAi: const Value(false),
            source: const Value('routine'),
          ),
        );

        await (update(
          routineOccurrences,
        )..where((t) => t.id.equals(occ.id))).write(
          RoutineOccurrencesCompanion(
            status: const Value('accepted'),
            loggedExpenseId: Value(expenseId),
            resolvedAt: Value(DateTime.now()),
          ),
        );
        committed++;
      }
    });

    return committed;
  }

  /// Edits a single day's occurrence (whether still pending or already logged)
  /// without mutating the underlying weekly template.
  Future<void> editOccurrence({
    required int occurrenceId,
    required String title,
    required double amount,
    required String category,
    DateTime? logTimestamp,
  }) async {
    if (!amount.isFinite || amount <= 0) return;
    final cleanTitle = title.trim().isEmpty ? category : title.trim();

    await transaction(() async {
      final occ = await (select(
        routineOccurrences,
      )..where((t) => t.id.equals(occurrenceId))).getSingleOrNull();
      if (occ == null) return;

      int? expenseId = occ.loggedExpenseId;
      if (expenseId != null) {
        final targetExpenseId = expenseId;
        await (update(
          expenses,
        )..where((t) => t.id.equals(targetExpenseId))).write(
          ExpensesCompanion(
            rawNote: Value(cleanTitle),
            amount: Value(amount),
            category: Value(category),
          ),
        );
      } else {
        final effectiveTimestamp =
            logTimestamp ??
            DateTime(
              occ.occurrenceDate.year,
              occ.occurrenceDate.month,
              occ.occurrenceDate.day,
              18,
              0,
            );
        expenseId = await into(expenses).insert(
          ExpensesCompanion.insert(
            rawNote: cleanTitle,
            amount: Value(amount),
            category: Value(category),
            quantity: const Value(1),
            date: effectiveTimestamp,
            isPendingAi: const Value(false),
            source: const Value('routine'),
          ),
        );
      }

      await (update(
        routineOccurrences,
      )..where((t) => t.id.equals(occurrenceId))).write(
        RoutineOccurrencesCompanion(
          plannedTitle: Value(cleanTitle),
          plannedAmount: Value(amount),
          plannedCategory: Value(category),
          status: const Value('edited'),
          loggedExpenseId: Value(expenseId),
          resolvedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Skips an occurrence for that specific day, removing any auto-logged
  /// expense if one had already been created.
  Future<void> skipOccurrence(int occurrenceId) async {
    await transaction(() async {
      final occ = await (select(
        routineOccurrences,
      )..where((t) => t.id.equals(occurrenceId))).getSingleOrNull();
      if (occ == null) return;

      if (occ.loggedExpenseId != null) {
        await (delete(
          expenses,
        )..where((t) => t.id.equals(occ.loggedExpenseId!))).go();
      }

      await (update(
        routineOccurrences,
      )..where((t) => t.id.equals(occurrenceId))).write(
        RoutineOccurrencesCompanion(
          status: const Value('skipped'),
          loggedExpenseId: const Value(null),
          resolvedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<RoutineOccurrence?> getOccurrenceByLoggedExpenseId(int expenseId) {
    return (select(
      routineOccurrences,
    )..where((t) => t.loggedExpenseId.equals(expenseId))).getSingleOrNull();
  }

  Future<void> relinkOccurrenceExpense({
    required int occurrenceId,
    required int expenseId,
    required String status,
    DateTime? resolvedAt,
  }) async {
    await (update(
      routineOccurrences,
    )..where((t) => t.id.equals(occurrenceId))).write(
      RoutineOccurrencesCompanion(
        status: Value(status),
        loggedExpenseId: Value(expenseId),
        resolvedAt: Value(resolvedAt),
      ),
    );
  }

  /// Re-enables a skipped occurrence (either accepting immediately if [commitNow]
  /// or returning it to pending).
  Future<void> restoreSkippedOccurrence(
    int occurrenceId, {
    bool commitNow = false,
    DateTime? logTimestamp,
  }) async {
    await transaction(() async {
      final occ = await (select(
        routineOccurrences,
      )..where((t) => t.id.equals(occurrenceId))).getSingleOrNull();
      if (occ == null || occ.status != 'skipped') return;

      if (commitNow) {
        final effectiveTimestamp =
            logTimestamp ??
            DateTime(
              occ.occurrenceDate.year,
              occ.occurrenceDate.month,
              occ.occurrenceDate.day,
              18,
              0,
            );
        final expenseId = await into(expenses).insert(
          ExpensesCompanion.insert(
            rawNote: occ.plannedTitle,
            amount: Value(occ.plannedAmount),
            category: Value(occ.plannedCategory),
            quantity: const Value(1),
            date: effectiveTimestamp,
            isPendingAi: const Value(false),
            source: const Value('routine'),
          ),
        );
        await (update(
          routineOccurrences,
        )..where((t) => t.id.equals(occurrenceId))).write(
          RoutineOccurrencesCompanion(
            status: const Value('accepted'),
            loggedExpenseId: Value(expenseId),
            resolvedAt: Value(DateTime.now()),
          ),
        );
      } else {
        await (update(
          routineOccurrences,
        )..where((t) => t.id.equals(occurrenceId))).write(
          const RoutineOccurrencesCompanion(
            status: Value('pending'),
            loggedExpenseId: Value(null),
            resolvedAt: Value(null),
          ),
        );
      }
    });
  }
}
