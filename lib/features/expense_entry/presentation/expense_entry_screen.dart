import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/locale_provider.dart';
import '../../weekly_routine/data/routine_providers.dart';
import '../../weekly_routine/presentation/widgets/evening_review_sheet.dart';
import '../data/expense_providers.dart';
import 'widgets/budget_header_widget.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/expense_list.dart';
import 'widgets/onboarding_tour.dart';

class ExpenseEntryScreen extends ConsumerStatefulWidget {
  const ExpenseEntryScreen({super.key});

  @override
  ConsumerState<ExpenseEntryScreen> createState() => _ExpenseEntryScreenState();
}

class _ExpenseEntryScreenState extends ConsumerState<ExpenseEntryScreen>
    with WidgetsBindingObserver {
  late final StreamSubscription<List<ConnectivityResult>>
  _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    Future.microtask(() {
      if (!mounted) return;
      ref.read(expenseLogicProvider).syncPendingNotes();
      ref.read(routineLogicProvider).reconcileRoutines();
    });

    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      if (results.contains(ConnectivityResult.mobile) ||
          results.contains(ConnectivityResult.wifi)) {
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            ref.read(expenseLogicProvider).syncPendingNotes();
          }
        });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(routineLogicProvider).reconcileRoutines();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DateTime>(todayProvider, (previous, next) {
      if (previous != next) {
        ref.read(routineLogicProvider).reconcileRoutines();
      }
    });

    final todaysRoutines =
        ref.watch(todaysRoutineOccurrencesStreamProvider).value ?? const [];
    final isRoutinePaused = ref.watch(routinePausedProvider);
    final activeRoutines = todaysRoutines
        .where((o) => o.status != 'skipped')
        .toList();
    final showRoutineStrip = !isRoutinePaused && todaysRoutines.isNotEmpty;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        BudgetHeaderWidget(key: budgetHeaderKey),
        if (showRoutineStrip)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Material(
              color: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => const EveningReviewSheet(),
                  );
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_repeat_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${ref.watch(trProvider('routine_today'))} • ${activeRoutines.fold<double>(0.0, (s, o) => s + o.plannedAmount).toStringAsFixed(0)} ETB',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        ref.watch(trProvider('evening_checkin_title')),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Expanded(child: ExpenseList(key: expenseListKey)),
        ChatInputBar(key: chatInputKey),
      ],
    );
  }
}
