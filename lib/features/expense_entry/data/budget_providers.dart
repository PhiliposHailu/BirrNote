import 'package:abushakir/abushakir.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/utils/calendar_type_provider.dart';
import '../../weekly_routine/data/routine_providers.dart';
import 'expense_providers.dart';

final activeBudgetStreamProvider = StreamProvider<Budget?>((ref) {
  final budgetDao = ref.watch(budgetDaoProvider);
  return budgetDao.watchActiveBudget();
});

class BudgetController {
  final Ref _ref;
  BudgetController(this._ref);

  Future<void> setBudget(double limit, String period) {
    return _ref.read(budgetDaoProvider).setBudget(limit, period);
  }

  Future<void> deleteBudget() {
    return _ref.read(budgetDaoProvider).deleteBudget();
  }
}

final budgetControllerProvider = Provider<BudgetController>((ref) {
  return BudgetController(ref);
});

class SpendingPower {
  final double todaySpendingPower;
  final double dailyLimit;
  final bool hasBudget;
  final bool hasError;
  final double totalDailyAmortizedBurden;
  final int activeAmortizationsCount;
  final double pendingRoutineAmount;
  final int pendingRoutineCount;

  SpendingPower({
    required this.todaySpendingPower,
    required this.dailyLimit,
    required this.hasBudget,
    this.hasError = false,
    this.totalDailyAmortizedBurden = 0.0,
    this.activeAmortizationsCount = 0,
    this.pendingRoutineAmount = 0.0,
    this.pendingRoutineCount = 0,
  });
}

final budgetEngineProvider = Provider<SpendingPower>((ref) {
  final activeBudgetAsync = ref.watch(activeBudgetStreamProvider);
  final expensesAsync = ref.watch(allExpensesStreamProvider);
  final amortizationsAsync = ref.watch(allAmortizationsStreamProvider);
  final todaysRoutinesAsync = ref.watch(todaysRoutineOccurrencesStreamProvider);
  final isRoutinePaused = ref.watch(routinePausedProvider);
  final reserveRoutineBudget = ref.watch(routineReserveBudgetProvider);
  final calendarType = ref.watch(calendarTypeProvider);
  final nowMidnight = ref.watch(todayProvider);

  if (activeBudgetAsync.hasError ||
      expensesAsync.hasError ||
      amortizationsAsync.hasError) {
    return SpendingPower(
      todaySpendingPower: 0,
      dailyLimit: 0,
      hasBudget: false,
      hasError: true,
    );
  }

  if (activeBudgetAsync.isLoading ||
      expensesAsync.isLoading ||
      amortizationsAsync.isLoading) {
    return SpendingPower(
      todaySpendingPower: 0,
      dailyLimit: 0,
      hasBudget: false,
    );
  }

  final budget = activeBudgetAsync.value;
  final expenses = expensesAsync.value ?? [];
  final amortizations = amortizationsAsync.value ?? [];

  if (budget == null) {
    return SpendingPower(
      todaySpendingPower: 0,
      dailyLimit: 0,
      hasBudget: false,
    );
  }

  final limitAmount = budget.limitAmount;
  final startDate = budget.startDate;
  final String period = budget.period;

  final startMidnight = DateTime(
    startDate.year,
    startDate.month,
    startDate.day,
  );

  DateTime currentCycleStart;
  DateTime nextCycleStart;

  if (period == 'Daily') {
    currentCycleStart = nowMidnight;
    nextCycleStart = nowMidnight.add(const Duration(days: 1));
  } else if (period == 'Weekly') {
    final diffDays = nowMidnight.difference(startMidnight).inDays;
    final completedWeeks = (diffDays >= 0 ? diffDays : 0) ~/ 7;
    currentCycleStart = startMidnight.add(Duration(days: completedWeeks * 7));
    nextCycleStart = currentCycleStart.add(const Duration(days: 7));
  } else if (period == 'Monthly') {
    if (calendarType == CalendarType.ethiopian) {
      final etNow = EtDatetime.fromMillisecondsSinceEpoch(
        nowMidnight.millisecondsSinceEpoch,
      );
      currentCycleStart = DateTime.fromMillisecondsSinceEpoch(
        EtDatetime(year: etNow.year, month: etNow.month, day: 1).moment,
      );
      nextCycleStart = etNow.month == 13
          ? DateTime.fromMillisecondsSinceEpoch(
              EtDatetime(year: etNow.year + 1, month: 1, day: 1).moment,
            )
          : DateTime.fromMillisecondsSinceEpoch(
              EtDatetime(
                year: etNow.year,
                month: etNow.month + 1,
                day: 1,
              ).moment,
            );
    } else {
      currentCycleStart = DateTime(nowMidnight.year, nowMidnight.month, 1);
      nextCycleStart = DateTime(nowMidnight.year, nowMidnight.month + 1, 1);
    }
  } else if (period == 'Quarterly') {
    if (calendarType == CalendarType.ethiopian) {
      final etNow = EtDatetime.fromMillisecondsSinceEpoch(
        nowMidnight.millisecondsSinceEpoch,
      );
      final quarterMonth = ((etNow.month - 1) ~/ 3) * 3 + 1;
      currentCycleStart = DateTime.fromMillisecondsSinceEpoch(
        EtDatetime(year: etNow.year, month: quarterMonth, day: 1).moment,
      );
      nextCycleStart = (quarterMonth + 3 > 13)
          ? DateTime.fromMillisecondsSinceEpoch(
              EtDatetime(year: etNow.year + 1, month: 1, day: 1).moment,
            )
          : DateTime.fromMillisecondsSinceEpoch(
              EtDatetime(
                year: etNow.year,
                month: quarterMonth + 3,
                day: 1,
              ).moment,
            );
    } else {
      final quarterMonth = ((nowMidnight.month - 1) ~/ 3) * 3 + 1;
      currentCycleStart = DateTime(nowMidnight.year, quarterMonth, 1);
      nextCycleStart = DateTime(nowMidnight.year, quarterMonth + 3, 1);
    }
  } else if (period == 'Yearly') {
    if (calendarType == CalendarType.ethiopian) {
      final etNow = EtDatetime.fromMillisecondsSinceEpoch(
        nowMidnight.millisecondsSinceEpoch,
      );
      currentCycleStart = DateTime.fromMillisecondsSinceEpoch(
        EtDatetime(year: etNow.year, month: 1, day: 1).moment,
      );
      nextCycleStart = DateTime.fromMillisecondsSinceEpoch(
        EtDatetime(year: etNow.year + 1, month: 1, day: 1).moment,
      );
    } else {
      currentCycleStart = DateTime(nowMidnight.year, 1, 1);
      nextCycleStart = DateTime(nowMidnight.year + 1, 1, 1);
    }
  } else {
    currentCycleStart = startMidnight;
    nextCycleStart = currentCycleStart.add(const Duration(days: 7));
  }

  final rawCycleDays = nextCycleStart.difference(currentCycleStart).inDays;
  final daysInCurrentCycle = rawCycleDays > 0 ? rawCycleDays : 1;
  final exactDailyLimit = limitAmount / daysInCurrentCycle;

  final elapsedDaysInCurrentCycle =
      (nowMidnight.difference(currentCycleStart).inDays + 1).clamp(
        1,
        daysInCurrentCycle,
      );

  final allowedBudgetUpToToday = elapsedDaysInCurrentCycle * exactDailyLimit;

  double totalDailyAmortizedBurden = 0.0;
  int activeAmortizationsCount = 0;
  final Set<int> amortizedExpenseIds = {};

  for (final a in amortizations) {
    amortizedExpenseIds.add(a.expenseId);
    if (!a.startDate.isAfter(nowMidnight) && a.endDate.isAfter(nowMidnight)) {
      totalDailyAmortizedBurden += a.dailyBurden;
      activeAmortizationsCount++;
    }
  }

  double regularSpentInCurrentCycle = 0.0;
  for (final expense in expenses) {
    if (!expense.isPendingAi &&
        !amortizedExpenseIds.contains(expense.id) &&
        !expense.date.isBefore(currentCycleStart) &&
        expense.date.isBefore(nextCycleStart)) {
      regularSpentInCurrentCycle += expense.amount;
    }
  }

  double totalAmortizedBurdenInCycle = 0.0;
  for (final a in amortizations) {
    final windowStart = a.startDate.isAfter(currentCycleStart)
        ? a.startDate
        : currentCycleStart;
    final windowEnd = a.endDate.isBefore(nextCycleStart)
        ? a.endDate
        : nextCycleStart;

    if (windowStart.isBefore(windowEnd) && !windowStart.isAfter(nowMidnight)) {
      final tomorrowMidnight = nowMidnight.add(const Duration(days: 1));
      final effectiveEnd = tomorrowMidnight.isBefore(windowEnd)
          ? tomorrowMidnight
          : windowEnd;
      final elapsedDays = effectiveEnd.difference(windowStart).inDays;
      if (elapsedDays > 0) {
        totalAmortizedBurdenInCycle += elapsedDays * a.dailyBurden;
      }
    }
  }

  // Reserve ONLY still-pending routine items (once committed to Expenses, they
  // leave 'pending' and live in regularSpentInCurrentCycle -> zero double-count!)
  double pendingRoutineAmount = 0.0;
  int pendingRoutineCount = 0;
  if (!isRoutinePaused && reserveRoutineBudget) {
    final occs = todaysRoutinesAsync.value ?? const [];
    for (final occ in occs) {
      if (occ.status == 'pending' && occ.loggedExpenseId == null) {
        pendingRoutineAmount += occ.plannedAmount;
        pendingRoutineCount++;
      }
    }
  }

  final todaySpendingPower =
      allowedBudgetUpToToday -
      regularSpentInCurrentCycle -
      totalAmortizedBurdenInCycle -
      pendingRoutineAmount;

  return SpendingPower(
    todaySpendingPower: todaySpendingPower,
    dailyLimit: exactDailyLimit,
    hasBudget: true,
    totalDailyAmortizedBurden: totalDailyAmortizedBurden,
    activeAmortizationsCount: activeAmortizationsCount,
    pendingRoutineAmount: pendingRoutineAmount,
    pendingRoutineCount: pendingRoutineCount,
  );
});
