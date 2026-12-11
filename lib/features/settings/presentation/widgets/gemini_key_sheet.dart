import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/network/api_key_provider.dart';
import '../../../../core/network/model_provider.dart';
import '../../../../core/utils/locale_provider.dart';

class GeminiKeySheet extends ConsumerStatefulWidget {
  const GeminiKeySheet({super.key});

  @override
  ConsumerState<GeminiKeySheet> createState() => _GeminiKeySheetState();
}

class _GeminiKeySheetState extends ConsumerState<GeminiKeySheet> {
  final _keyController = TextEditingController();
  bool _hasDraftKey = false;

  @override
  void initState() {
    super.initState();
    _keyController.addListener(() {
      final hasDraft = _keyController.text.trim().isNotEmpty;
      if (hasDraft != _hasDraftKey && mounted) {
        setState(() => _hasDraftKey = hasDraft);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final models =
          ref.read(availableModelsProvider).valueOrNull ?? kDefaultGeminiModels;
      ref.read(selectedModelProvider.notifier).ensureValidSelection(models);
    });
  }

  void _saveKey() {
    final text = _keyController.text.trim();
    if (text.isNotEmpty) {
      ref.read(apiKeyProvider.notifier).saveKey(text);
      _keyController.clear();
      Navigator.of(context).pop();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ref.read(trProvider('key_saved_snack')))),
      );
    }
  }

  Future<void> _launchStudio() async {
    final url = Uri.parse('https://aistudio.google.com/');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  String _tierBadge(WidgetRef ref, GeminiModelTier tier) {
    switch (tier) {
      case GeminiModelTier.fast:
        return ref.watch(trProvider('model_tier_fast'));
      case GeminiModelTier.balanced:
        return ref.watch(trProvider('model_tier_balanced'));
      case GeminiModelTier.deep:
        return ref.watch(trProvider('model_tier_deep'));
    }
  }

  String _tierSubtitle(WidgetRef ref, GeminiModelTier tier) {
    switch (tier) {
      case GeminiModelTier.fast:
        return ref.watch(trProvider('model_tier_fast_desc'));
      case GeminiModelTier.balanced:
        return ref.watch(trProvider('model_tier_balanced_desc'));
      case GeminiModelTier.deep:
        return ref.watch(trProvider('model_tier_deep_desc'));
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<GeminiModelInfo>>>(availableModelsProvider, (
      _,
      next,
    ) {
      final list = next.valueOrNull;
      if (list != null && list.isNotEmpty) {
        ref.read(selectedModelProvider.notifier).ensureValidSelection(list);
      }
    });

    final currentKey = ref.watch(apiKeyProvider);
    final hasKey = currentKey != null && currentKey.isNotEmpty;
    final availableModelsAsync = ref.watch(availableModelsProvider);
    final selectedModel = ref.watch(selectedModelProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final colorScheme = Theme.of(context).colorScheme;

    final models = availableModelsAsync.valueOrNull ?? kDefaultGeminiModels;
    final hasActiveInList = models.any((m) => m.id == selectedModel);
    final activeModelId = hasActiveInList
        ? selectedModel
        : (models.isNotEmpty ? models.first.id : kDefaultModelId);

    return Padding(
      padding: EdgeInsets.only(
        bottom: bottomInset,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                hasKey ? Icons.check_circle : Icons.auto_awesome,
                size: 52,
                color: hasKey ? Colors.green : colorScheme.primary,
              ),
              const SizedBox(height: 14),
              Text(
                hasKey
                    ? ref.watch(trProvider('ai_advisor_active'))
                    : ref.watch(trProvider('activate_ai_advisor')),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                hasKey
                    ? ref.watch(trProvider('ai_active_desc'))
                    : ref.watch(trProvider('ai_setup_desc')),
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 14,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              if (!hasKey) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      _buildStep(
                        Icons.login,
                        ref.watch(trProvider('studio_step_1')),
                      ),
                      const SizedBox(height: 12),
                      _buildStep(
                        Icons.key,
                        ref.watch(trProvider('studio_step_2')),
                      ),
                      const SizedBox(height: 12),
                      _buildStep(
                        Icons.content_copy,
                        ref.watch(trProvider('studio_step_3')),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _launchStudio,
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: Text(ref.watch(trProvider('open_ai_studio'))),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // CLEAN TIERED MODEL SELECTOR (Only when key exists)
              if (hasKey) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 20,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          ref.watch(trProvider('ai_model')),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    availableModelsAsync.isLoading
                        ? const Padding(
                            padding: EdgeInsets.all(12.0),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            icon: const Icon(Icons.refresh_rounded, size: 20),
                            tooltip: ref.watch(trProvider('refresh_models')),
                            onPressed: () async {
                              await ref
                                  .read(availableModelsProvider.notifier)
                                  .refresh(currentKey);
                              final updated = ref
                                  .read(availableModelsProvider)
                                  .valueOrNull;
                              if (updated != null) {
                                await ref
                                    .read(selectedModelProvider.notifier)
                                    .ensureValidSelection(updated);
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ref.read(trProvider('models_refreshed')),
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                          ),
                  ],
                ),
                const SizedBox(height: 8),
                ...models.map((model) {
                  final isSelected = model.id == activeModelId;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: isSelected
                          ? colorScheme.primaryContainer.withValues(alpha: 0.65)
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.4,
                            ),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          ref
                              .read(selectedModelProvider.notifier)
                              .setModel(model.id);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? colorScheme.primary
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            model.displayName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? colorScheme.primary
                                                : colorScheme.outlineVariant
                                                      .withValues(alpha: 0.4),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            _tierBadge(ref, model.tier),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: isSelected
                                                  ? colorScheme.onPrimary
                                                  : colorScheme
                                                        .onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _tierSubtitle(ref, model.tier),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: isSelected
                                    ? colorScheme.primary
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
              ],

              TextField(
                controller: _keyController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: ref.watch(trProvider('your_api_key')),
                  hintText: hasKey ? '••••••••••••••••••••••••' : 'AIzaSy...',
                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                ),
              ),
              const SizedBox(height: 16),

              if (!hasKey || _hasDraftKey)
                FilledButton(
                  onPressed: _saveKey,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    ref.watch(trProvider('save_api_key')),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

              if (hasKey && _hasDraftKey) const SizedBox(height: 10),

              if (hasKey)
                OutlinedButton(
                  onPressed: () {
                    ref.read(apiKeyProvider.notifier).deleteKey();
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ref.read(trProvider('key_removed_snack')),
                        ),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorScheme.error,
                    side: BorderSide(color: colorScheme.error),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    ref.watch(trProvider('remove_key')),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}
