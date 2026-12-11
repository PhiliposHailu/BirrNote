import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/database/app_database.dart';
export '../../../core/database/app_database.dart'
    show WeeklyRoutineItem, RoutineOccurrence;
import '../../../core/database/daos/weekly_routine_dao.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/utils/app_translations.dart';
import '../../expense_entry/data/expense_providers.dart';

const String _kRoutinePausedKey = 'weekly_routine_paused';
const String _kRoutineReserveBudgetKey = 'weekly_routine_reserve_budget';
const String _kRoutineActiveSinceMsKey = 'weekly_routine_active_since_ms';
const String _kRoutineLastReconciledMsKey = 'weekly_routine_last_reconciled_ms';

class WeekdayMask {
  static int forWeekday(int weekday) => 1 << (weekday - 1);

  static bool matches(int daysMask, int weekday) =>
      (daysMask & forWeekday(weekday)) != 0;
}

class RoutineBoolNotifier extends StateNotifier<bool> {
  final String _prefsKey;
  final bool _defaultVal;

  RoutineBoolNotifier(this._prefsKey, this._defaultVal) : super(_defaultVal) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_prefsKey) ?? _defaultVal;
  }

  Future<void> setValue(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }
}

final routinePausedProvider = StateNotifierProvider<RoutineBoolNotifier, bool>(
  (ref) => RoutineBoolNotifier(_kRoutinePausedKey, false),
);

final routineReserveBudgetProvider =
    StateNotifierProvider<RoutineBoolNotifier, bool>(
      (ref) => RoutineBoolNotifier(_kRoutineReserveBudgetKey, true),
    );

final weeklyRoutineItemsStreamProvider =
    StreamProvider<List<WeeklyRoutineItem>>((ref) {
      final dao = ref.watch(weeklyRoutineDaoProvider);
      return dao.watchAllItems();
    });

final todaysRoutineOccurrencesStreamProvider =
    StreamProvider<List<RoutineOccurrence>>((ref) {
      final dao = ref.watch(weeklyRoutineDaoProvider);
      final today = ref.watch(todayProvider);
      return dao.watchOccurrencesForDate(today);
    });

class RoutineLogic {
  final Ref _ref;
  RoutineLogic(this._ref);

  WeeklyRoutineDao get _dao => _ref.read(weeklyRoutineDaoProvider);

  static bool isAtOrPastCheckInTime(
    DateTime now,
    int checkInHour,
    int checkInMinute,
  ) {
    if (now.hour > checkInHour) return true;
    if (now.hour == checkInHour && now.minute >= checkInMinute) return true;
    return false;
  }

  Future<void> addRoutineItem({
    required String title,
    required double amount,
    required String category,
    required int daysMask,
    DateTime? nowOverride,
  }) async {
    if (!amount.isFinite || amount <= 0 || daysMask == 0) return;
    final now = nowOverride ?? DateTime.now();
    final todayMidnight = WeeklyRoutineDao.normalizeMidnight(now);

    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(_kRoutineActiveSinceMsKey)) {
      await prefs.setInt(
        _kRoutineActiveSinceMsKey,
        todayMidnight.millisecondsSinceEpoch,
      );
    }

    await _dao.insertItem(
      WeeklyRoutineItemsCompanion.insert(
        title: title.trim().isEmpty ? category : title.trim(),
        amount: amount,
        category: Value(category),
        daysMask: Value(daysMask),
        isEnabled: const Value(true),
        createdAt: todayMidnight,
      ),
    );

    final isPaused = prefs.getBool(_kRoutinePausedKey) ?? false;
    if (!isPaused) {
      await _dao.materializeForDate(todayMidnight);
      final checkInHour = prefs.getInt('reminder_hour') ?? 18;
      final checkInMinute = prefs.getInt('reminder_minute') ?? 0;
      if (isAtOrPastCheckInTime(now, checkInHour, checkInMinute)) {
        await _dao.acceptPendingForDate(todayMidnight, logTimestamp: now);
      }
      await rescheduleUnifiedEveningCheckIn(nowOverride: now);
    }
  }

  Future<void> updateRoutineItem({
    required int id,
    required String title,
    required double amount,
    required String category,
    required int daysMask,
    required bool isEnabled,
  }) async {
    final now = DateTime.now();
    await _dao.updateItem(
      id: id,
      title: title.trim().isEmpty ? category : title.trim(),
      amount: amount,
      category: category,
      daysMask: daysMask,
      isEnabled: isEnabled,
      syncPendingDate: now,
    );
    await _dao.materializeForDate(WeeklyRoutineDao.normalizeMidnight(now));
    await rescheduleUnifiedEveningCheckIn(nowOverride: now);
  }

  Future<void> toggleRoutineItem(int id, bool isEnabled) async {
    final now = DateTime.now();
    await _dao.toggleItemEnabled(id, isEnabled, syncPendingDate: now);
    if (isEnabled) {
      await _dao.materializeForDate(WeeklyRoutineDao.normalizeMidnight(now));
    }
    await rescheduleUnifiedEveningCheckIn(nowOverride: now);
  }

  Future<void> deleteRoutineItem(int id) async {
    final now = DateTime.now();
    await _dao.deleteItem(id, currentDate: now);
    await rescheduleUnifiedEveningCheckIn(nowOverride: now);
  }

  Future<void> confirmAllForToday({DateTime? nowOverride}) async {
    final now = nowOverride ?? DateTime.now();
    final todayMidnight = WeeklyRoutineDao.normalizeMidnight(now);
    await _dao.acceptPendingForDate(todayMidnight, logTimestamp: now);
  }

  Future<void> editTodayOccurrence({
    required int occurrenceId,
    required String title,
    required double amount,
    required String category,
    DateTime? nowOverride,
  }) async {
    final now = nowOverride ?? DateTime.now();
    await _dao.editOccurrence(
      occurrenceId: occurrenceId,
      title: title,
      amount: amount,
      category: category,
      logTimestamp: now,
    );
  }

  Future<void> skipTodayOccurrence(int occurrenceId) {
    return _dao.skipOccurrence(occurrenceId);
  }

  Future<void> restoreSkippedOccurrence(
    int occurrenceId, {
    DateTime? nowOverride,
  }) async {
    final now = nowOverride ?? DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final checkInHour = prefs.getInt('reminder_hour') ?? 18;
    final checkInMinute = prefs.getInt('reminder_minute') ?? 0;
    final pastCheckIn = isAtOrPastCheckInTime(now, checkInHour, checkInMinute);
    await _dao.restoreSkippedOccurrence(
      occurrenceId,
      commitNow: pastCheckIn,
      logTimestamp: now,
    );
  }

  /// Idempotently materializes today's occurrences and auto-accepts:
  /// 1) Any untouched `'pending'` occurrences from past days (since activation, max 14 days back)
  /// 2) Today's `'pending'` occurrences once the configured evening check-in time (default 18:00) has passed.
  Future<int> reconcileRoutines({DateTime? nowOverride}) async {
    final prefs = await SharedPreferences.getInstance();
    final isPaused = prefs.getBool(_kRoutinePausedKey) ?? false;
    if (isPaused) return 0;

    final enabledItems = await _dao.getEnabledItems();
    final now = nowOverride ?? DateTime.now();
    final todayMidnight = WeeklyRoutineDao.normalizeMidnight(now);
    final checkInHour = prefs.getInt('reminder_hour') ?? 18;
    final checkInMinute = prefs.getInt('reminder_minute') ?? 0;

    int autoLoggedCount = 0;

    if (enabledItems.isNotEmpty) {
      // 1. Determine safe backfill start window (never before feature activation, max 14 days back)
      final activeSinceMs = prefs.getInt(_kRoutineActiveSinceMsKey);
      final lastReconciledMs = prefs.getInt(_kRoutineLastReconciledMsKey);
      final earliestLimit = todayMidnight.subtract(const Duration(days: 14));

      DateTime backfillStart = todayMidnight;
      if (lastReconciledMs != null) {
        backfillStart = WeeklyRoutineDao.normalizeMidnight(
          DateTime.fromMillisecondsSinceEpoch(lastReconciledMs),
        );
      } else if (activeSinceMs != null) {
        backfillStart = WeeklyRoutineDao.normalizeMidnight(
          DateTime.fromMillisecondsSinceEpoch(activeSinceMs),
        );
      }
      if (backfillStart.isBefore(earliestLimit)) {
        backfillStart = earliestLimit;
      }

      // 2. Materialize & auto-accept untouched past days up to yesterday
      for (
        var d = backfillStart;
        d.isBefore(todayMidnight);
        d = d.add(const Duration(days: 1))
      ) {
        await _dao.materializeForDate(d);
        autoLoggedCount += await _dao.acceptPendingForDate(
          d,
          logTimestamp: DateTime(
            d.year,
            d.month,
            d.day,
            checkInHour,
            checkInMinute,
          ),
        );
      }
    }

    // Also resolve any lingering pending rows older than today (even if items were disabled)
    final olderPending = await _dao.getPendingOccurrencesBefore(todayMidnight);
    final olderDates = olderPending
        .map((o) => WeeklyRoutineDao.normalizeMidnight(o.occurrenceDate))
        .toSet();
    for (final d in olderDates) {
      autoLoggedCount += await _dao.acceptPendingForDate(
        d,
        logTimestamp: DateTime(
          d.year,
          d.month,
          d.day,
          checkInHour,
          checkInMinute,
        ),
      );
    }

    // 3. Materialize today and auto-commit if at or past evening check-in time
    if (enabledItems.isNotEmpty) {
      await _dao.materializeForDate(todayMidnight);
    }
    if (isAtOrPastCheckInTime(now, checkInHour, checkInMinute)) {
      autoLoggedCount += await _dao.acceptPendingForDate(
        todayMidnight,
        logTimestamp: now,
      );
    }

    await prefs.setInt(
      _kRoutineLastReconciledMsKey,
      todayMidnight.millisecondsSinceEpoch,
    );

    await rescheduleUnifiedEveningCheckIn(nowOverride: now);
    return autoLoggedCount;
  }

  /// Keeps the single unified evening check-in notification synced with today's
  /// active routine summary when reminders are enabled.
  Future<void> rescheduleUnifiedEveningCheckIn({DateTime? nowOverride}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isReminderEnabled = prefs.getBool('is_reminder_enabled') ?? false;
      if (!isReminderEnabled) return;

      final isPaused = prefs.getBool(_kRoutinePausedKey) ?? false;
      final hour = prefs.getInt('reminder_hour') ?? 18;
      final minute = prefs.getInt('reminder_minute') ?? 0;
      final today = WeeklyRoutineDao.normalizeMidnight(
        nowOverride ?? DateTime.now(),
      );

      final lang = prefs.getString('language_code') ?? 'en';
      String title = AppTranslations.getText(
        lang,
        'evening_checkin_default_title',
      );
      String body = AppTranslations.getText(
        lang,
        'evening_checkin_default_body',
      );
      if (!isPaused) {
        final occs = await _dao.getOccurrencesForDate(today);
        final active = occs.where((o) => o.status != 'skipped').toList();
        if (active.isNotEmpty) {
          final total = active.fold<double>(
            0.0,
            (sum, o) => sum + o.plannedAmount,
          );
          title = AppTranslations.getText(
            lang,
            'evening_checkin_notif_title',
          ).replaceAll('{amount}', formatEditableAmount(total));
          body = AppTranslations.getText(
            lang,
            'evening_checkin_notif_body',
          ).replaceAll('{count}', active.length.toString());
        }
      }

      await NotificationService().scheduleDailyReminder(
        hour,
        minute,
        customTitle: title,
        customBody: body,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Unified check-in reschedule skipped (${e.runtimeType})');
      }
    }
  }
}

final routineLogicProvider = Provider<RoutineLogic>((ref) {
  return RoutineLogic(ref);
});
