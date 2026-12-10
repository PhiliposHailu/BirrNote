import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../expense_entry/data/budget_providers.dart';
import '../../../expense_entry/presentation/widgets/quick_budget_dialog.dart';

class WeeklyBudgetCard extends ConsumerWidget {
  const WeeklyBudgetCard({super.key});

  String _localizedPeriod(WidgetRef ref, String period) {
    switch (period) {
      case 'Daily':
        return ref.watch(trProvider('daily'));
      case 'Weekly':
        return ref.watch(trProvider('weekly'));
      case 'Monthly':
        return ref.watch(trProvider('monthly'));
      case 'Quarterly':
        return ref.watch(trProvider('quarterly'));
      case 'Yearly':
        return ref.watch(trProvider('yearly'));
      default:
        return period;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBudgetAsync = ref.watch(activeBudgetStreamProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return activeBudgetAsync.when(
      loading: () => const ListTile(
        leading: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      error: (error, stack) => ListTile(
        leading: Icon(Icons.error_outline, color: colorScheme.error),
        title: Text('${ref.watch(trProvider('database_error'))}$error'),
      ),
      data: (budget) {
        final hasBudget = budget != null;
        return ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.account_balance_wallet_outlined,
              color: colorScheme.primary,
              size: 22,
            ),
          ),
          title: Text(
            ref.watch(trProvider('budget_limit_settings')),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            hasBudget
                ? '${budget.limitAmount.toStringAsFixed(0)} ETB / ${_localizedPeriod(ref, budget.period)}'
                : ref.watch(trProvider('set_a_budget')),
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            showDialog(
              context: context,
              builder: (context) => QuickBudgetDialog(
                initialAmount: budget?.limitAmount,
                initialPeriod: budget?.period,
                hasExistingBudget: hasBudget,
              ),
            );
          },
        );
      },
    );
  }
}
