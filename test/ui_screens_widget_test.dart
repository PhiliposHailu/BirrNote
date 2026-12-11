import 'package:birr_note/core/database/app_database.dart';
import 'package:birr_note/core/database/daos/weekly_routine_dao.dart';
import 'package:birr_note/core/database/database_provider.dart';
import 'package:birr_note/core/network/api_key_provider.dart';
import 'package:birr_note/core/network/model_provider.dart';
import 'package:birr_note/features/dashboard/presentation/dashboard_screen.dart';
import 'package:birr_note/features/expense_entry/data/expense_providers.dart';
import 'package:birr_note/features/settings/presentation/widgets/gemini_key_sheet.dart';
import 'package:birr_note/features/weekly_routine/presentation/widgets/evening_review_sheet.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiKeyNotifier extends ApiKeyNotifier {
  _FakeApiKeyNotifier(String? initial) {
    state = initial;
  }
}

class _StaticModelsNotifier extends AvailableModelsNotifier {
  _StaticModelsNotifier(List<GeminiModelInfo> models) {
    state = AsyncValue.data(models);
  }
}

class _FixedTodayNotifier extends TodayNotifier {
  final DateTime fixed;
  _FixedTodayNotifier(this.fixed);

  @override
  DateTime get state => fixed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'GeminiKeySheet shows curated 3-model tiered selector when key is set',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiKeyProvider.overrideWith(
              (ref) => _FakeApiKeyNotifier('test-key'),
            ),
            availableModelsProvider.overrideWith(
              (ref) => _StaticModelsNotifier(kDefaultGeminiModels),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: GeminiKeySheet())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gemini 2.5 Flash Lite'), findsOneWidget);
      expect(find.text('Gemini 2.5 Flash'), findsOneWidget);
      expect(find.text('Gemini 2.5 Pro'), findsOneWidget);
      expect(find.text('Fastest • Default'), findsOneWidget);
      expect(find.text('Remove Key'), findsOneWidget);
      expect(find.text('Save API Key'), findsNothing);

      // Typing a replacement key reveals the Save API Key button
      await tester.enterText(find.byType(TextField), 'AIzaReplacementKey123');
      await tester.pump();
      expect(find.text('Save API Key'), findsOneWidget);
    },
  );

  testWidgets(
    'DashboardScreen displays Period stepper in Pie mode and scrollable Trends in Bar mode',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());

      final fixedToday = DateTime(2026, 12, 10);
      await db.expenseDao.insertExpense(
        ExpensesCompanion.insert(
          rawNote: 'Lunch',
          amount: const Value(200.0),
          category: const Value('Food & Drinks'),
          date: fixedToday,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            todayProvider.overrideWith(
              (ref) => _FixedTodayNotifier(fixedToday),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: DashboardScreen())),
        ),
      );
      await tester.pumpAndSettle();

      // Default Bar mode renders SingleChildScrollView & current month summary
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.text('200.00 ETB'), findsOneWidget);

      // Switch to Pie Chart via SegmentedButton -> shows < Dec 2026 > stepper
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedButton<String>),
          matching: find.text('Pie Chart'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dec 2026'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left), findsOneWidget);

      // Step back to Nov 2026 -> shows No data yet cleanly
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.text('Nov 2026'), findsOneWidget);
      expect(find.text('No data yet'), findsOneWidget);

      // Unmount and flush Drift StreamQueryStore teardown timers
      await tester.pumpWidget(const SizedBox());
      await tester.pump(Duration.zero);
      await db.close();
    },
  );

  testWidgets('EveningReviewSheet renders routine items and actions', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());

    final fixedToday = DateTime(2026, 12, 10); // Thursday
    await db.weeklyRoutineDao.insertItem(
      WeeklyRoutineItemsCompanion.insert(
        title: 'Daily Taxi',
        amount: 60.0,
        category: const Value('Transport'),
        daysMask: Value(WeeklyRoutineDao.maskForWeekday(DateTime.thursday)),
        createdAt: fixedToday,
      ),
    );
    await db.weeklyRoutineDao.materializeForDate(fixedToday);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          todayProvider.overrideWith((ref) => _FixedTodayNotifier(fixedToday)),
        ],
        child: const MaterialApp(home: Scaffold(body: EveningReviewSheet())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Evening Check-In'), findsOneWidget);
    expect(find.text('Daily Taxi'), findsOneWidget);
    expect(find.text('Add Extra'), findsOneWidget);
    expect(find.text('Confirm All'), findsOneWidget);

    // Unmount and flush Drift StreamQueryStore teardown timers
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
    await db.close();
  });
}
