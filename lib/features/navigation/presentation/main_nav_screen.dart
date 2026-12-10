import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../expense_entry/presentation/expense_entry_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../dashboard/presentation/dashboard_screen.dart';
import '../../ai_advisor/presentation/advisor_screen.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/sms/sms_models.dart';
import '../../../core/sms/sms_providers.dart';
import '../../expense_entry/presentation/widgets/manual_entry_sheet.dart';
import '../../expense_entry/presentation/history_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../expense_entry/presentation/widgets/onboarding_tour.dart';
import '../../weekly_routine/presentation/widgets/evening_review_sheet.dart';
import '../../../core/utils/locale_provider.dart';

class NavIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void updateState(int index) => state = index;
}

class TourTriggerNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void increment() => state++;
}

final navIndexProvider = NotifierProvider<NavIndexNotifier, int>(
  NavIndexNotifier.new,
);
final tourTriggerProvider = NotifierProvider<TourTriggerNotifier, int>(
  TourTriggerNotifier.new,
);

class MainNavScreen extends ConsumerStatefulWidget {
  const MainNavScreen({super.key});

  @override
  ConsumerState<MainNavScreen> createState() => _MainNavScreenState();
}

class _MainNavScreenState extends ConsumerState<MainNavScreen> {
  StreamSubscription<String>? _notificationSub;

  @override
  void initState() {
    super.initState();

    // Silent startup setups
    Future.microtask(() => NotificationService().checkFirstTimePrompt());

    // NEW: Trigger the onboarding tour on very first launch!
    _checkFirstTimeTour();

    // Listen for notification taps (e.g. detected bank SMS)
    _setupNotificationListener();

    // Check if SMS tracking was previously enabled and resume listener
    _checkSmsTrackingOnBoot();
  }

  void _setupNotificationListener() {
    _notificationSub = NotificationService().onPayloadTapped.listen((payload) {
      if (!mounted) return;
      if (payload == NotificationService.eveningReviewPayload) {
        ref.read(navIndexProvider.notifier).updateState(0);
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (context) => const EveningReviewSheet(),
        );
        return;
      }

      try {
        final parsed = ParsedBankSms.fromJson(payload);
        ref.read(navIndexProvider.notifier).updateState(0);
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (context) => ManualEntrySheet(initialSms: parsed),
        );
      } catch (_) {
        // Ignore malformed notification payload
      }
    });
  }

  Future<void> _checkSmsTrackingOnBoot() async {
    await ref.read(smsControllerProvider).startIfEnabledAndPermitted();
  }

  @override
  void dispose() {
    _notificationSub?.cancel();
    super.dispose();
  }

  // NEW: Checks if it's first-time launch and triggers the tour
  Future<void> _checkFirstTimeTour() async {
    final prefs = await SharedPreferences.getInstance();
    final hasToured = prefs.getBool('has_toured_onboarding') ?? false;

    if (!hasToured) {
      // We wait 1.5 seconds to let the screen fully render on boot before showing
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) {
          OnboardingTour.show(context, ref);
        }
      });
      await prefs.setBool('has_toured_onboarding', true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(navIndexProvider);

    // Listen for external requests to launch the tour!
    ref.listen<int>(tourTriggerProvider, (previous, next) {
      if (next > (previous ?? 0)) {
        final tourContext = context;
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted && tourContext.mounted) {
            OnboardingTour.show(tourContext, ref);
          }
        });
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('BirrNote'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const HistoryScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: currentIndex,
        children: const [
          ExpenseEntryScreen(), // Tab 0
          DashboardScreen(),
          AdvisorScreen(), // Tab 2: Placeholder
        ],
      ),

      // Bottom Navigation Bar
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (int index) {
          ref.read(navIndexProvider.notifier).updateState(index);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.edit_note_outlined),
            selectedIcon: const Icon(Icons.edit_note),
            label: ref.watch(trProvider('notes')),
          ),
          NavigationDestination(
            icon: const Icon(Icons.pie_chart_outline),
            selectedIcon: const Icon(Icons.pie_chart),
            label: ref.watch(trProvider('dashboard')),
          ),
          NavigationDestination(
            icon: const Icon(Icons.smart_toy_outlined),
            selectedIcon: const Icon(Icons.smart_toy),
            label: ref.watch(trProvider('advisor')),
          ),
        ],
      ),
    );
  }
}
