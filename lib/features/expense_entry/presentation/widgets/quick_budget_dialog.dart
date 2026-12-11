import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../data/budget_providers.dart';
import '../../data/expense_providers.dart';

class QuickBudgetDialog extends ConsumerStatefulWidget {
  final double? initialAmount;
  final String? initialPeriod;
  final bool hasExistingBudget;

  const QuickBudgetDialog({
    super.key,
    this.initialAmount,
    this.initialPeriod,
    this.hasExistingBudget = false,
  });

  @override
  ConsumerState<QuickBudgetDialog> createState() => _QuickBudgetDialogState();
}

class _QuickBudgetDialogState extends ConsumerState<QuickBudgetDialog> {
  final _amountController = TextEditingController();
  late String _selectedPeriod;
  String? _amountError;

  final List<String> _periods = [
    'Daily',
    'Weekly',
    'Monthly',
    'Quarterly',
    'Yearly',
  ];

  @override
  void initState() {
    super.initState();
    _selectedPeriod = _periods.contains(widget.initialPeriod)
        ? widget.initialPeriod!
        : 'Weekly';
    if (widget.initialAmount != null && widget.initialAmount! > 0) {
      _amountController.text = formatEditableAmount(widget.initialAmount!);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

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
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        widget.hasExistingBudget
            ? ref.watch(trProvider('edit_budget'))
            : ref.watch(trProvider('set_budget')),
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            ref.watch(trProvider('tap_to_set_budget')),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<String>(
            initialValue: _selectedPeriod,
            decoration: InputDecoration(
              labelText: ref.watch(trProvider('cycle')),
            ),
            items: _periods
                .map(
                  (p) => DropdownMenuItem(
                    value: p,
                    child: Text(_localizedPeriod(ref, p)),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedPeriod = val);
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) {
              if (_amountError != null) {
                setState(() => _amountError = null);
              }
            },
            decoration: InputDecoration(
              labelText: ref.watch(trProvider('limit_amount')),
              prefixText: 'ETB ',
              errorText: _amountError,
            ),
          ),
          if (widget.hasExistingBudget) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              label: Text(
                ref.watch(trProvider('remove_budget')),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onPressed: () async {
                final controller = ref.read(budgetControllerProvider);
                await controller.deleteBudget();
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(ref.watch(trProvider('cancel'))),
        ),
        FilledButton(
          onPressed: () async {
            final limit = parsePositiveMoney(_amountController.text);
            if (limit == null) {
              setState(() {
                _amountError = ref.read(trProvider('amount_required_error'));
              });
              return;
            }
            final controller = ref.read(budgetControllerProvider);
            await controller.setBudget(limit, _selectedPeriod);
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(ref.watch(trProvider('save'))),
        ),
      ],
    );
  }
}
