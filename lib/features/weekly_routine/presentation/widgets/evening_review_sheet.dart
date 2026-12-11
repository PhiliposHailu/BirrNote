import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../expense_entry/data/expense_providers.dart';
import '../../../expense_entry/presentation/widgets/manual_entry_sheet.dart';
import '../../../settings/data/category_providers.dart';
import '../../data/routine_providers.dart';
import '../weekly_routine_screen.dart';

class EveningReviewSheet extends ConsumerWidget {
  const EveningReviewSheet({super.key});

  String _statusLabel(WidgetRef ref, String status) {
    switch (status) {
      case 'accepted':
        return ref.watch(trProvider('status_accepted'));
      case 'edited':
        return ref.watch(trProvider('status_edited'));
      case 'skipped':
        return ref.watch(trProvider('status_skipped'));
      default:
        return ref.watch(trProvider('status_pending'));
    }
  }

  Future<void> _showEditOccurrenceDialog(
    BuildContext context,
    WidgetRef ref,
    RoutineOccurrence occ,
  ) async {
    final titleController = TextEditingController(text: occ.plannedTitle);
    final amountController = TextEditingController(
      text: formatEditableAmount(occ.plannedAmount),
    );
    String selectedCategory = occ.plannedCategory;
    String? errorText;

    final categories =
        ref.read(categoryNamesStreamProvider).value ??
        ['Food & Drinks', 'Transport', 'Shopping', 'Bills', 'Others'];
    if (!categories.contains(selectedCategory)) {
      selectedCategory = categories.isNotEmpty ? categories.first : 'Others';
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(ref.watch(trProvider('edit_expense'))),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: ref.watch(trProvider('routine_title')),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) {
                    if (errorText != null) {
                      setState(() => errorText = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: ref.watch(trProvider('amount_etb')),
                    prefixText: 'ETB ',
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedCategory,
                  decoration: InputDecoration(
                    labelText: ref.watch(trProvider('category_label')),
                  ),
                  items: categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => selectedCategory = val);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ref.watch(trProvider('cancel'))),
              ),
              FilledButton(
                onPressed: () async {
                  final amt = parsePositiveMoney(amountController.text);
                  if (amt == null) {
                    setState(() {
                      errorText = ref.read(trProvider('amount_required_error'));
                    });
                    return;
                  }
                  await ref
                      .read(routineLogicProvider)
                      .editTodayOccurrence(
                        occurrenceId: occ.id,
                        title: titleController.text,
                        amount: amt,
                        category: selectedCategory,
                      );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(ref.watch(trProvider('save'))),
              ),
            ],
          );
        },
      ),
    );

    titleController.dispose();
    amountController.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final occurrencesAsync = ref.watch(todaysRoutineOccurrencesStreamProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ref.watch(trProvider('evening_checkin_title')),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const WeeklyRoutineScreen(),
                      ),
                    );
                  },
                  child: Text(ref.watch(trProvider('manage_routine'))),
                ),
              ],
            ),
            Text(
              ref.watch(trProvider('evening_checkin_subtitle')),
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),

            occurrencesAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) =>
                  Text('${ref.watch(trProvider('error_prefix'))}$err'),
              data: (occurrences) {
                if (occurrences.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      ref.watch(trProvider('no_routines_yet')),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                  );
                }

                final hasPending = occurrences.any(
                  (o) => o.status == 'pending',
                );

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * 0.42,
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: occurrences.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final occ = occurrences[index];
                          final isSkipped = occ.status == 'skipped';

                          return Container(
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: isSkipped ? 0.2 : 0.45),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: ListTile(
                              onTap: isSkipped
                                  ? null
                                  : () => _showEditOccurrenceDialog(
                                      context,
                                      ref,
                                      occ,
                                    ),
                              title: Text(
                                occ.plannedTitle,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  decoration: isSkipped
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: isSkipped
                                      ? colorScheme.onSurfaceVariant
                                      : colorScheme.onSurface,
                                ),
                              ),
                              subtitle: Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${occ.plannedCategory} • ${occ.plannedAmount.toStringAsFixed(0)} ETB',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSkipped
                                          ? colorScheme.errorContainer
                                          : colorScheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _statusLabel(ref, occ.status),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: isSkipped
                                            ? colorScheme.onErrorContainer
                                            : colorScheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!isSkipped)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 20,
                                      ),
                                      onPressed: () =>
                                          _showEditOccurrenceDialog(
                                            context,
                                            ref,
                                            occ,
                                          ),
                                    ),
                                  IconButton(
                                    tooltip: isSkipped
                                        ? ref.watch(trProvider('include_today'))
                                        : ref.watch(trProvider('skip_today')),
                                    icon: Icon(
                                      isSkipped
                                          ? Icons.undo_rounded
                                          : Icons.close_rounded,
                                      color: isSkipped
                                          ? colorScheme.primary
                                          : colorScheme.error,
                                    ),
                                    onPressed: () {
                                      if (isSkipped) {
                                        ref
                                            .read(routineLogicProvider)
                                            .restoreSkippedOccurrence(occ.id);
                                      } else {
                                        ref
                                            .read(routineLogicProvider)
                                            .skipTodayOccurrence(occ.id);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.add),
                            label: Text(
                              ref.watch(trProvider('add_extra_expense')),
                            ),
                            onPressed: () {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                useSafeArea: true,
                                builder: (_) => const ManualEntrySheet(),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () async {
                              if (hasPending) {
                                await ref
                                    .read(routineLogicProvider)
                                    .confirmAllForToday();
                              }
                              if (context.mounted) Navigator.pop(context);
                            },
                            child: Text(
                              hasPending
                                  ? ref.watch(trProvider('confirm_all'))
                                  : ref.watch(trProvider('done')),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
