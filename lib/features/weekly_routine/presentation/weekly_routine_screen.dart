import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/locale_provider.dart';
import '../data/routine_providers.dart';
import 'widgets/routine_item_sheet.dart';

class WeeklyRoutineScreen extends ConsumerWidget {
  const WeeklyRoutineScreen({super.key});

  String _formatDaysSummary(WidgetRef ref, int daysMask) {
    if (daysMask == 0x7F) return ref.watch(trProvider('every_day_preset'));
    if (daysMask == 0x1F) return ref.watch(trProvider('weekdays_preset'));
    if (daysMask == 0x60) return ref.watch(trProvider('weekend_preset'));

    final labels = [
      ref.watch(trProvider('mon_short')),
      ref.watch(trProvider('tue_short')),
      ref.watch(trProvider('wed_short')),
      ref.watch(trProvider('thu_short')),
      ref.watch(trProvider('fri_short')),
      ref.watch(trProvider('sat_short')),
      ref.watch(trProvider('sun_short')),
    ];
    final active = <String>[];
    for (int d = 1; d <= 7; d++) {
      if (WeekdayMask.matches(daysMask, d)) {
        active.add(labels[d - 1]);
      }
    }
    return active.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(weeklyRoutineItemsStreamProvider);
    final isPaused = ref.watch(routinePausedProvider);
    final reserveInBudget = ref.watch(routineReserveBudgetProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(ref.watch(trProvider('weekly_routine')))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (context) => const RoutineItemSheet(),
          );
        },
        icon: const Icon(Icons.add),
        label: Text(ref.watch(trProvider('add_routine'))),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(
                    ref.watch(trProvider('pause_routine')),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(ref.watch(trProvider('pause_routine_desc'))),
                  value: isPaused,
                  onChanged: (val) async {
                    await ref
                        .read(routinePausedProvider.notifier)
                        .setValue(val);
                    if (!val) {
                      await ref.read(routineLogicProvider).reconcileRoutines();
                    } else {
                      await ref
                          .read(routineLogicProvider)
                          .rescheduleUnifiedEveningCheckIn();
                    }
                  },
                ),
                const Divider(indent: 16, endIndent: 16, height: 1),
                SwitchListTile(
                  title: Text(
                    ref.watch(trProvider('reserve_in_budget')),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    ref.watch(trProvider('reserve_in_budget_desc')),
                  ),
                  value: reserveInBudget,
                  onChanged: (val) {
                    ref
                        .read(routineReserveBudgetProvider.notifier)
                        .setValue(val);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          itemsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text('${ref.watch(trProvider('error_prefix'))}$err'),
            ),
            data: (items) {
              if (items.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 48,
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.event_repeat_rounded,
                        size: 56,
                        color: colorScheme.primary.withValues(alpha: 0.65),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        ref.watch(trProvider('no_routines_yet')),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ref.watch(trProvider('no_routines_desc')),
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }

              return Column(
                children: items.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: item.isEnabled ? 0.45 : 0.22,
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (context) =>
                                RoutineItemSheet(existingItem: item),
                          );
                        },
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: item.isEnabled
                                      ? colorScheme.onSurface
                                      : colorScheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '${item.amount.toStringAsFixed(0)} ETB',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: item.isEnabled
                                    ? colorScheme.primary
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${item.category} • ${_formatDaysSummary(ref, item.daysMask)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: item.isEnabled,
                              onChanged: (val) {
                                ref
                                    .read(routineLogicProvider)
                                    .toggleRoutineItem(item.id, val);
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_outline,
                                color: colorScheme.error,
                              ),
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(
                                      ref.watch(trProvider('delete_routine_q')),
                                    ),
                                    content: Text(
                                      ref.watch(
                                        trProvider('delete_routine_warning'),
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: Text(
                                          ref.watch(trProvider('cancel')),
                                        ),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: colorScheme.error,
                                        ),
                                        child: Text(
                                          ref
                                              .watch(trProvider('delete'))
                                              .trim(),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await ref
                                      .read(routineLogicProvider)
                                      .deleteRoutineItem(item.id);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
