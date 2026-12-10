import 'package:birr_note/core/utils/app_translations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'all 4 locales have identical non-empty translation keys without typos',
    () {
      final map = AppTranslations.debugLocalizedValues;
      expect(map.keys.toSet(), {'en', 'am', 'om', 'ti'});

      final baseKeys = map['en']!.keys.toSet();
      expect(baseKeys.isNotEmpty, isTrue);

      for (final locale in AppTranslations.supportedLocales) {
        final localeMap = map[locale]!;
        final localeKeys = localeMap.keys.toSet();

        expect(
          localeKeys.difference(baseKeys),
          isEmpty,
          reason: 'Extra keys in $locale',
        );
        expect(
          baseKeys.difference(localeKeys),
          isEmpty,
          reason: 'Missing keys in $locale',
        );

        for (final entry in localeMap.entries) {
          expect(
            entry.key.endsWith(':'),
            isFalse,
            reason: 'Stray colon in key "${entry.key}" ($locale)',
          );
          expect(
            entry.value.trim().isNotEmpty,
            isTrue,
            reason: 'Empty translation for "${entry.key}" ($locale)',
          );
        }
      }
    },
  );
}
