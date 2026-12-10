import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

enum GeminiModelTier {
  fast,
  balanced,
  deep;

  static GeminiModelTier fromModelId(String id) {
    final lower = id.toLowerCase();
    if (lower.contains('lite')) return GeminiModelTier.fast;
    if (lower.contains('pro')) return GeminiModelTier.deep;
    return GeminiModelTier.balanced;
  }
}

class GeminiModelInfo {
  final String id;
  final String displayName;

  const GeminiModelInfo({required this.id, required this.displayName});

  GeminiModelTier get tier => GeminiModelTier.fromModelId(id);

  Map<String, dynamic> toJson() => {'id': id, 'displayName': displayName};

  factory GeminiModelInfo.fromJson(Map<String, dynamic> json) =>
      GeminiModelInfo(
        id: json['id'] as String,
        displayName: json['displayName'] as String? ?? json['id'] as String,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeminiModelInfo &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}

const List<GeminiModelInfo> kDefaultGeminiModels = [
  GeminiModelInfo(
    id: 'gemini-2.5-flash-lite',
    displayName: 'Gemini 2.5 Flash Lite',
  ),
  GeminiModelInfo(id: 'gemini-2.5-flash', displayName: 'Gemini 2.5 Flash'),
  GeminiModelInfo(id: 'gemini-2.5-pro', displayName: 'Gemini 2.5 Pro'),
];

const String kDefaultModelId = 'gemini-2.5-flash-lite';
const String _cachedModelsKey = 'cached_gemini_models';
const String _selectedModelKey = 'selected_gemini_model';

const Set<String> _retiredModelIds = {
  'gemini-3.8-flash',
  'gemini-1.5-flash',
  'gemini-1.5-pro',
  'gemini-1.0-pro',
  'gemini-pro',
  'gemini-3.1-flash-lite',
};

final RegExp _cleanGeminiModelRegex = RegExp(
  r'^gemini-(\d+)(?:\.(\d+))?-(flash-lite|flash|pro)$',
);

const List<String> _excludedModelTokens = [
  'tts',
  'image',
  'audio',
  'video',
  'robotics',
  'computer',
  'customtools',
  'embedding',
  'thinking',
  'live',
  'exp',
  'preview',
  'gemma',
  'learnlm',
];

extension AsyncValueExtension<T> on AsyncValue<T> {
  T? get valueOrNull {
    final self = this;
    return self is AsyncData<T> ? self.value : null;
  }
}

class AvailableModelsNotifier
    extends StateNotifier<AsyncValue<List<GeminiModelInfo>>> {
  AvailableModelsNotifier() : super(const AsyncValue.loading()) {
    _loadFromCacheAndSync();
  }

  /// Filters and curates raw `/v1beta/models` entries into at most 3 clean tiers
  /// ordered lightest/fastest first (`flash-lite` -> `flash` -> `pro`).
  static List<GeminiModelInfo> curateRawModels(List<dynamic> rawModels) {
    final candidates = <GeminiModelInfo>[];

    for (final entry in rawModels) {
      if (entry is! Map) continue;
      final methods = List<String>.from(
        entry['supportedGenerationMethods'] ?? const [],
      );
      if (!methods.contains('generateContent')) continue;

      final rawName = entry['name'] as String? ?? '';
      final cleanId = rawName.startsWith('models/')
          ? rawName.substring(7)
          : rawName;
      if (cleanId.isEmpty) continue;

      final lowerId = cleanId.toLowerCase();
      if (_excludedModelTokens.any(lowerId.contains)) continue;

      final match = _cleanGeminiModelRegex.firstMatch(lowerId);
      if (match == null) continue;

      final major = int.tryParse(match.group(1) ?? '0') ?? 0;
      if (major < 2) continue;

      final rawDisplay = (entry['displayName'] as String?)?.trim();
      candidates.add(
        GeminiModelInfo(
          id: cleanId,
          displayName: (rawDisplay != null && rawDisplay.isNotEmpty)
              ? rawDisplay
              : cleanId,
        ),
      );
    }

    return _pickBestPerTier(candidates);
  }

  /// Ensures cached or fallback lists remain clean, fast-first, and uncluttered.
  static List<GeminiModelInfo> _pickBestPerTier(
    List<GeminiModelInfo> candidates,
  ) {
    if (candidates.isEmpty) return List.of(kDefaultGeminiModels);

    final Map<GeminiModelTier, GeminiModelInfo> bestByTier = {};
    final Map<GeminiModelTier, int> bestVersionByTier = {};

    for (final model in candidates) {
      final match = _cleanGeminiModelRegex.firstMatch(model.id.toLowerCase());
      if (match == null) continue;
      final major = int.tryParse(match.group(1) ?? '0') ?? 0;
      final minor = int.tryParse(match.group(2) ?? '0') ?? 0;
      final versionScore = major * 100 + minor;
      final tier = model.tier;

      final currentScore = bestVersionByTier[tier] ?? -1;
      if (versionScore > currentScore) {
        bestVersionByTier[tier] = versionScore;
        bestByTier[tier] = model;
      }
    }

    final ordered = <GeminiModelInfo>[
      if (bestByTier.containsKey(GeminiModelTier.fast))
        bestByTier[GeminiModelTier.fast]!,
      if (bestByTier.containsKey(GeminiModelTier.balanced))
        bestByTier[GeminiModelTier.balanced]!,
      if (bestByTier.containsKey(GeminiModelTier.deep))
        bestByTier[GeminiModelTier.deep]!,
    ];

    return ordered.isNotEmpty ? ordered : List.of(kDefaultGeminiModels);
  }

  static bool isCuratedId(String id) {
    final lower = id.trim().toLowerCase();
    if (_retiredModelIds.contains(lower)) return false;
    if (_excludedModelTokens.any(lower.contains)) return false;
    final match = _cleanGeminiModelRegex.firstMatch(lower);
    if (match == null) return false;
    final major = int.tryParse(match.group(1) ?? '0') ?? 0;
    return major >= 2;
  }

  Future<void> _loadFromCacheAndSync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_cachedModelsKey);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(cachedJson);
        final rawCached = list
            .map(
              (item) => GeminiModelInfo.fromJson(item as Map<String, dynamic>),
            )
            .where((m) => isCuratedId(m.id))
            .toList();
        final curated = _pickBestPerTier(rawCached);
        if (rawCached.isNotEmpty) {
          state = AsyncValue.data(curated);
          return;
        }
      }
    } catch (_) {
      // In case of corrupted cache, fall back to defaults
    }
    state = const AsyncValue.data(kDefaultGeminiModels);
  }

  Future<void> refresh(String? apiKey) async {
    if (apiKey == null || apiKey.trim().isEmpty) {
      return;
    }

    state = const AsyncValue.loading();

    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?key=${apiKey.trim()}',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        final List<dynamic> rawModels = data['models'] ?? [];
        final curated = curateRawModels(rawModels);

        final prefs = await SharedPreferences.getInstance();
        final encoded = jsonEncode(curated.map((e) => e.toJson()).toList());
        await prefs.setString(_cachedModelsKey, encoded);

        state = AsyncValue.data(curated);
        return;
      }

      await _fallbackToCachedOrDefault();
    } catch (_) {
      await _fallbackToCachedOrDefault();
    }
  }

  Future<void> _fallbackToCachedOrDefault() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_cachedModelsKey);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(cachedJson);
        final rawCached = list
            .map(
              (item) => GeminiModelInfo.fromJson(item as Map<String, dynamic>),
            )
            .where((m) => isCuratedId(m.id))
            .toList();
        if (rawCached.isNotEmpty) {
          state = AsyncValue.data(_pickBestPerTier(rawCached));
          return;
        }
      }
    } catch (_) {
      // Ignore corrupted model cache; defaults apply below
    }
    state = const AsyncValue.data(kDefaultGeminiModels);
  }
}

final availableModelsProvider =
    StateNotifierProvider<
      AvailableModelsNotifier,
      AsyncValue<List<GeminiModelInfo>>
    >((ref) {
      return AvailableModelsNotifier();
    });

class SelectedModelNotifier extends StateNotifier<String> {
  SelectedModelNotifier() : super(kDefaultModelId) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_selectedModelKey)?.trim();
    if (saved == null ||
        saved.isEmpty ||
        !AvailableModelsNotifier.isCuratedId(saved)) {
      await prefs.setString(_selectedModelKey, kDefaultModelId);
      state = kDefaultModelId;
      return;
    }
    state = saved;
  }

  Future<void> setModel(String modelId) async {
    final cleanId = modelId.trim();
    if (cleanId.isEmpty || cleanId == state) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedModelKey, cleanId);
    state = cleanId;
  }

  /// Ensures the active selection exists in [availableModels], snapping to the
  /// lightest/fastest available option (`availableModels.first`) when missing.
  Future<void> ensureValidSelection(
    List<GeminiModelInfo> availableModels,
  ) async {
    if (availableModels.isEmpty) return;
    if (availableModels.any((m) => m.id == state)) return;
    await setModel(availableModels.first.id);
  }
}

final selectedModelProvider =
    StateNotifierProvider<SelectedModelNotifier, String>((ref) {
      return SelectedModelNotifier();
    });
