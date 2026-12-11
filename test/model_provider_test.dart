import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:birr_note/core/network/model_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GeminiModelInfo & Curation', () {
    test('serializes to and from JSON correctly', () {
      const model = GeminiModelInfo(
        id: 'gemini-2.5-flash-lite',
        displayName: 'Gemini 2.5 Flash Lite',
      );

      final json = model.toJson();
      expect(json['id'], 'gemini-2.5-flash-lite');
      expect(json['displayName'], 'Gemini 2.5 Flash Lite');

      final reconstructed = GeminiModelInfo.fromJson(json);
      expect(reconstructed.id, model.id);
      expect(reconstructed.displayName, model.displayName);
      expect(reconstructed.tier, GeminiModelTier.fast);
      expect(reconstructed, equals(model));
    });

    test('default models list starts with gemini-2.5-flash-lite', () {
      expect(kDefaultGeminiModels.length, 3);
      expect(kDefaultGeminiModels.first.id, 'gemini-2.5-flash-lite');
      expect(kDefaultModelId, 'gemini-2.5-flash-lite');
    });

    test(
      'curateRawModels keeps only latest clean fast/balanced/deep models',
      () {
        final raw = [
          {
            'name': 'models/gemma-3-27b-it',
            'displayName': 'Gemma 3',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash-preview-tts',
            'displayName': 'Gemini 2.5 Flash TTS',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-pro',
            'displayName': 'Gemini 2.5 Pro',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.0-flash-lite',
            'displayName': 'Gemini 2.0 Flash Lite',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash-lite',
            'displayName': 'Gemini 2.5 Flash Lite',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash',
            'displayName': 'Gemini 2.5 Flash',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-1.5-flash',
            'displayName': 'Gemini 1.5 Flash',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash-image',
            'displayName': 'Gemini 2.5 Flash Image',
            'supportedGenerationMethods': ['generateContent'],
          },
        ];

        final curated = AvailableModelsNotifier.curateRawModels(raw);
        expect(curated.map((m) => m.id).toList(), [
          'gemini-2.5-flash-lite',
          'gemini-2.5-flash',
          'gemini-2.5-pro',
        ]);
      },
    );

    test(
      'curateRawModels keeps only latest clean fast/balanced/deep models',
      () {
        final raw = [
          {
            'name': 'models/gemma-3-27b-it',
            'displayName': 'Gemma 3',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash-preview-tts',
            'displayName': 'Gemini 2.5 Flash TTS',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-pro',
            'displayName': 'Gemini 2.5 Pro',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.0-flash-lite',
            'displayName': 'Gemini 2.0 Flash Lite',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash-lite',
            'displayName': 'Gemini 2.5 Flash Lite',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash',
            'displayName': 'Gemini 2.5 Flash',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-1.5-flash',
            'displayName': 'Gemini 1.5 Flash',
            'supportedGenerationMethods': ['generateContent'],
          },
          {
            'name': 'models/gemini-2.5-flash-image',
            'displayName': 'Gemini 2.5 Flash Image',
            'supportedGenerationMethods': ['generateContent'],
          },
        ];

        final curated = AvailableModelsNotifier.curateRawModels(raw);
        expect(curated.map((m) => m.id).toList(), [
          'gemini-2.5-flash-lite',
          'gemini-2.5-flash',
          'gemini-2.5-pro',
        ]);
      },
    );
  });

  group('SelectedModelNotifier', () {
    test('defaults to gemini-2.5-flash-lite and updates state', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier = SelectedModelNotifier();

      expect(notifier.state, 'gemini-2.5-flash-lite');

      await notifier.setModel('gemini-2.5-flash');
      expect(notifier.state, 'gemini-2.5-flash');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('selected_gemini_model'), 'gemini-2.5-flash');
    });

    test('migrates retired model IDs to gemini-2.5-flash-lite', () async {
      SharedPreferences.setMockInitialValues({
        'selected_gemini_model': 'gemini-3.8-flash',
      });

      final notifier = SelectedModelNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(notifier.state, 'gemini-2.5-flash-lite');
    });

    test('loads valid saved model from SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'selected_gemini_model': 'gemini-2.5-pro',
      });

      final notifier = SelectedModelNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(notifier.state, 'gemini-2.5-pro');
    });

    test(
      'ensureValidSelection snaps unknown active selection to fastest available',
      () async {
        SharedPreferences.setMockInitialValues({
          'selected_gemini_model': 'gemini-2.0-flash',
        });
        final notifier = SelectedModelNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        await notifier.ensureValidSelection(kDefaultGeminiModels);
        expect(notifier.state, 'gemini-2.5-flash-lite');
      },
    );

    test('loads valid saved model from SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'selected_gemini_model': 'gemini-2.5-pro',
      });

      final notifier = SelectedModelNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(notifier.state, 'gemini-2.5-pro');
    });

    test(
      'ensureValidSelection snaps unknown active selection to fastest available',
      () async {
        SharedPreferences.setMockInitialValues({
          'selected_gemini_model': 'gemini-2.0-flash',
        });
        final notifier = SelectedModelNotifier();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        await notifier.ensureValidSelection(kDefaultGeminiModels);
        expect(notifier.state, 'gemini-2.5-flash-lite');
      },
    );
  });

  group('AvailableModelsNotifier', () {
    test('falls back to default models when no cache exists', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier = AvailableModelsNotifier();

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(notifier.state.valueOrNull, equals(kDefaultGeminiModels));
    });

    test('filters polluted cache down to clean curated models', () async {
      SharedPreferences.setMockInitialValues({
        'cached_gemini_models':
            '[{"id":"gemini-2.5-flash-tts","displayName":"TTS"},{"id":"gemini-2.5-flash-lite","displayName":"Gemini 2.5 Flash Lite"},{"id":"gemini-2.5-flash","displayName":"Gemini 2.5 Flash"}]',
      });

      final notifier = AvailableModelsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final models = notifier.state.valueOrNull!;
      expect(models.map((m) => m.id).toList(), [
        'gemini-2.5-flash-lite',
        'gemini-2.5-flash',
      ]);
    });
  });
}
