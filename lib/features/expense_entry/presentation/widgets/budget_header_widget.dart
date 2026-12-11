import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../data/budget_providers.dart';
import 'quick_budget_dialog.dart';

class BudgetHeaderWidget extends ConsumerWidget {
  const BudgetHeaderWidget({super.key});

  void _showQuickBudgetDialog(
    BuildContext context, {
    double? initialAmount,
    String? initialPeriod,
    bool hasBudget = false,
  }) {
    showDialog(
      context: context,
      builder: (context) => QuickBudgetDialog(
        initialAmount: initialAmount,
        initialPeriod: initialPeriod,
        hasExistingBudget: hasBudget,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgetState = ref.watch(budgetEngineProvider);
    final activeBudget = ref.watch(activeBudgetStreamProvider).value;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 1. ONBOARDING CTA CARD (No budget set)
    if (!budgetState.hasBudget) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Card(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.3)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _showQuickBudgetDialog(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Icon(
                    Icons.add_card_outlined,
                    color: colorScheme.primary,
                    size: 28,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ref.watch(trProvider('track_spending_power')),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ref.watch(trProvider('tap_to_set_budget')),
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: colorScheme.primary),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 2. ACTIVE SPENDING POWER CARD (Adaptive Light & Dark Mode + Tappable!)
    final balance = budgetState.todaySpendingPower;
    final isPositive = balance >= 0;

    final Color accentColor = isPositive
        ? (isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32))
        : (isDark ? const Color(0xFFE57373) : const Color(0xFFC62828));
    final Color bgColor = isPositive
        ? (isDark
              ? const Color(0xFF1B3A24).withValues(alpha: 0.55)
              : Colors.green.shade50)
        : (isDark
              ? const Color(0xFF3E1C1C).withValues(alpha: 0.55)
              : Colors.red.shade50);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showQuickBudgetDialog(
            context,
            initialAmount: activeBudget?.limitAmount,
            initialPeriod: activeBudget?.period,
            hasBudget: true,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accentColor.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ref.watch(trProvider('today_spending_power')),
                        style: TextStyle(
                          fontSize: 14,
                          color: accentColor.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: accentColor.withValues(alpha: 0.8),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${balance.toStringAsFixed(2)} ETB',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${ref.watch(trProvider('daily_allowance'))}: ${budgetState.dailyLimit.toStringAsFixed(0)} ETB/day',
                      style: TextStyle(
                        fontSize: 12,
                        color: accentColor.withValues(alpha: 0.8),
                      ),
                    ),
                    if (budgetState.activeAmortizationsCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${budgetState.activeAmortizationsCount} ${ref.watch(trProvider('active_installments'))} (${budgetState.totalDailyAmortizedBurden.toStringAsFixed(0)} ETB/d)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: accentColor,
                          ),
                        ),
                      ),
                    if (budgetState.pendingRoutineCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${ref.watch(trProvider('planned_reserved'))}: ${budgetState.pendingRoutineAmount.toStringAsFixed(0)} ETB',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: accentColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
