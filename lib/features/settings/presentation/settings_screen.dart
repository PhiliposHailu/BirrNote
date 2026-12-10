import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_key_provider.dart';
import '../../../core/network/model_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/calendar_type_provider.dart';
import '../../../core/utils/locale_provider.dart';
import '../../navigation/presentation/main_nav_screen.dart';
import '../../weekly_routine/presentation/weekly_routine_screen.dart';
import 'category_settings_screen.dart';
import 'widgets/battery_optimization_tile.dart';
import 'widgets/cloud_sync_tile.dart';
import 'widgets/daily_reminder_card.dart';
import 'widgets/gemini_key_sheet.dart';
import 'widgets/language_tile.dart';
import 'widgets/sms_tracking_tile.dart';
import 'widgets/weekly_budget_card.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Widget _buildSectionHeader(String title, BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 8, top: 18),
      child: Text(
        title,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
          fontSize: 13,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _buildIcon(IconData iconData, Color color) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(iconData, color: color, size: 22),
    );
  }

  Widget _buildGroupCard(BuildContext context, List<Widget> children) {
    return Card(
      elevation: 0,
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(children: children),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentKey = ref.watch(apiKeyProvider);
    final hasKey = currentKey != null && currentKey.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          ref.watch(trProvider('settings')),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        children: [
          _buildSectionHeader(
            ref.watch(trProvider('financial_goals')),
            context,
          ),
          _buildGroupCard(context, [
            const WeeklyBudgetCard(),
            const Divider(indent: 16, endIndent: 16, height: 1),
            ListTile(
              leading: _buildIcon(
                Icons.event_repeat_rounded,
                Colors.deepPurple,
              ),
              title: Text(
                ref.watch(trProvider('weekly_routine')),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(ref.watch(trProvider('weekly_routine_desc'))),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const WeeklyRoutineScreen(),
                  ),
                );
              },
            ),
          ]),

          _buildSectionHeader(
            ref.watch(trProvider('reminders_reliability')),
            context,
          ),
          _buildGroupCard(context, const [
            DailyReminderCard(),
            Divider(indent: 16, endIndent: 16, height: 1),
            BatteryOptimizationTile(),
          ]),

          _buildSectionHeader(
            ref.watch(trProvider('app_customization')),
            context,
          ),
          _buildGroupCard(context, [
            ListTile(
              leading: _buildIcon(Icons.category_rounded, Colors.orange),
              title: Text(
                ref.watch(trProvider('manage_categories')),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(ref.watch(trProvider('manage_categories_desc'))),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const CategorySettingsScreen(),
                  ),
                );
              },
            ),
            const Divider(indent: 16, endIndent: 16, height: 1),
            const LanguageTile(),
            const Divider(indent: 16, endIndent: 16, height: 1),
            SwitchListTile(
              secondary: _buildIcon(Icons.calendar_month_rounded, Colors.teal),
              title: Text(
                ref.watch(trProvider('ethiopian_calendar')),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(ref.watch(trProvider('use_ethiopian_dates'))),
              value: ref.watch(calendarTypeProvider) == CalendarType.ethiopian,
              onChanged: (val) =>
                  ref.read(calendarTypeProvider.notifier).toggle(),
            ),
            const Divider(indent: 16, endIndent: 16, height: 1),
            SwitchListTile(
              secondary: _buildIcon(Icons.dark_mode_rounded, Colors.indigo),
              title: Text(
                ref.watch(trProvider('dark_mode')),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(ref.watch(trProvider('toggle_dark_theme'))),
              value: ref.watch(themeModeProvider) == ThemeMode.dark,
              onChanged: (val) {
                final newTheme = val ? ThemeMode.dark : ThemeMode.light;
                ref.read(themeModeProvider.notifier).updateState(newTheme);
                saveThemeMode(newTheme);
              },
            ),
            const Divider(indent: 16, endIndent: 16, height: 1),
            ListTile(
              leading: _buildIcon(Icons.help_rounded, Colors.blue),
              title: Text(
                ref.watch(trProvider('app_tour')),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(ref.watch(trProvider('replay_tour'))),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                ref.read(navIndexProvider.notifier).updateState(0);
                ref.read(tourTriggerProvider.notifier).increment();
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
            ),
          ]),

          _buildSectionHeader(
            ref.watch(trProvider('security_and_cloud')),
            context,
          ),
          _buildGroupCard(context, [
            Builder(
              builder: (context) {
                final selectedModel = ref.watch(selectedModelProvider);
                final models =
                    ref.watch(availableModelsProvider).valueOrNull ??
                    kDefaultGeminiModels;
                final activeModelName = models
                    .firstWhere(
                      (m) => m.id == selectedModel,
                      orElse: () => GeminiModelInfo(
                        id: selectedModel,
                        displayName: selectedModel,
                      ),
                    )
                    .displayName;

                return ListTile(
                  leading: _buildIcon(Icons.vpn_key_rounded, Colors.purple),
                  title: Text(
                    ref.watch(trProvider('gemini_api_key')),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    hasKey
                        ? '${ref.watch(trProvider('key_active_secured'))} • $activeModelName'
                        : ref.watch(trProvider('add_key_for_ai')),
                  ),
                  trailing: hasKey
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : const Icon(Icons.chevron_right),
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (context) => const GeminiKeySheet(),
                    );
                  },
                );
              },
            ),
            const Divider(indent: 16, endIndent: 16, height: 1),
            SwitchListTile(
              secondary: _buildIcon(Icons.psychology_rounded, Colors.pink),
              title: Text(
                ref.watch(trProvider('use_ai_parsing')),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(ref.watch(trProvider('when_disabled_notes'))),
              value: ref.watch(aiEnabledProvider),
              onChanged: (val) =>
                  ref.read(aiEnabledProvider.notifier).toggle(val),
            ),
            const Divider(indent: 16, endIndent: 16, height: 1),
            const CloudSyncTile(),
            const Divider(indent: 16, endIndent: 16, height: 1),
            const SmsTrackingTile(),
          ]),

          const SizedBox(height: 24),
          Center(
            child: Text(
              ref.watch(trProvider('birr_note_footer')),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
