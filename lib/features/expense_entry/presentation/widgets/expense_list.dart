import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../data/expense_providers.dart';
import 'manual_entry_sheet.dart';

class ExpenseList extends ConsumerWidget {
  const ExpenseList({super.key});

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String? _sourceLabel(String source) {
    switch (source) {
      case 'sms_telebirr':
        return 'Telebirr';
      case 'sms_cbe':
        return 'CBE';
      case 'routine':
        return 'Routine';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesStream = ref.watch(expensesStreamProvider);
    final failedAiNotes = ref.watch(failedAiNotesProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return expensesStream.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) =>
          Center(child: Text('${ref.watch(trProvider('error_prefix'))}$error')),
      data: (expenses) {
        if (expenses.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                ref.watch(trProvider('no_spending_logged_today_start')),
                textAlign: TextAlign.center,
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
            ),
          );
        }

        return ListView.builder(
          reverse: true,
          itemCount: expenses.length,
          itemBuilder: (context, index) {
            final expense = expenses.reversed.toList()[index];
            final sourceTag = _sourceLabel(expense.source);

            return Dismissible(
              key: ValueKey(expense.id),
              direction: DismissDirection.endToStart,
              background: Container(
                color: colorScheme.errorContainer,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                child: Icon(
                  Icons.delete_outline,
                  color: colorScheme.onErrorContainer,
                ),
              ),
              onDismissed: (direction) async {
                final logic = ref.read(expenseLogicProvider);
                final snapshot = await logic.deleteExpenseForUndo(expense.id);
                if (snapshot == null) return;

                if (context.mounted) {
                  final messenger = ScaffoldMessenger.of(context);
                  messenger.clearSnackBars();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        '${ref.read(trProvider('deleted'))}"${expense.rawNote}"',
                      ),
                      action: SnackBarAction(
                        label: ref.read(trProvider('undo')),
                        onPressed: () async {
                          await logic.restoreDeletedExpense(snapshot);
                        },
                      ),
                    ),
                  );
                }
              },
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                onTap: () {
                  if (!expense.isPendingAi) {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (context) =>
                          ManualEntrySheet(existingExpense: expense),
                    );
                  }
                },
                title: expense.isPendingAi
                    ? Text(
                        expense.rawNote,
                        style: const TextStyle(fontStyle: FontStyle.italic),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(
                              expense.rawNote,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${expense.amount.toStringAsFixed(2)} ETB',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                subtitle: expense.isPendingAi
                    ? Text(
                        '${ref.watch(trProvider('waiting_for_ai'))}${_formatTime(expense.date)}',
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      )
                    : Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            expense.quantity > 1
                                ? '${expense.category} × ${expense.quantity}'
                                : expense.category,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (sourceTag != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                sourceTag,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                        ],
                      ),
                trailing: expense.isPendingAi
                    ? (failedAiNotes.contains(expense.id)
                          ? IconButton(
                              icon: Icon(
                                Icons.sync_problem,
                                color: colorScheme.error,
                              ),
                              tooltip: ref.watch(
                                trProvider('retrying_ai_sync'),
                              ),
                              onPressed: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ref.read(trProvider('retrying_ai_sync')),
                                    ),
                                  ),
                                );
                                ref
                                    .read(expenseLogicProvider)
                                    .syncPendingNotes();
                              },
                            )
                          : const Padding(
                              padding: EdgeInsets.all(12.0),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ))
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}
