import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/locale_provider.dart';
import '../data/advisor_providers.dart';

class AdvisorScreen extends ConsumerStatefulWidget {
  const AdvisorScreen({super.key});

  @override
  ConsumerState<AdvisorScreen> createState() => _AdvisorScreenState();
}

class _AdvisorScreenState extends ConsumerState<AdvisorScreen> {
  final _chatController = TextEditingController();

  void _handleSend([String? presetText]) {
    final text = presetText ?? _chatController.text;
    if (text.trim().isEmpty) return;

    if (presetText == null) {
      _chatController.clear();
      FocusScope.of(context).unfocus();
    }

    ref.read(advisorLogicProvider).sendMessage(text);
  }

  void _clearChat() {
    ref.read(advisorChatProvider.notifier).state = [
      {'role': 'ai', 'text': ref.read(trProvider('advisor_welcome'))},
    ];
  }

  @override
  void dispose() {
    _chatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatHistory = ref.watch(advisorChatProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.80;
    final showStarterPrompts = chatHistory.length <= 1;

    return Column(
      children: [
        if (chatHistory.length > 1)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 12, top: 4),
              child: TextButton.icon(
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(ref.watch(trProvider('clear_chat'))),
                onPressed: _clearChat,
              ),
            ),
          ),

        // 1. THE CHAT MESSAGES
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: chatHistory.length,
            itemBuilder: (context, index) {
              final message = chatHistory[index];
              final role = message['role'];

              final isUser = role == 'user';
              final isTyping = role == 'ai_typing';
              final isError = role == 'ai_error';

              Color bubbleColor = colorScheme.surfaceContainerHighest;
              if (isUser) {
                bubbleColor = colorScheme.primary;
              } else if (isError) {
                bubbleColor = colorScheme.errorContainer;
              }

              TextStyle textStyle = TextStyle(
                fontSize: 15,
                height: 1.4,
                color: isUser
                    ? colorScheme.onPrimary
                    : isError
                    ? colorScheme.onErrorContainer
                    : colorScheme.onSurface,
              );

              if (isTyping) {
                textStyle = textStyle.copyWith(
                  fontStyle: FontStyle.italic,
                  color: colorScheme.onSurfaceVariant,
                );
              } else if (isError) {
                textStyle = textStyle.copyWith(fontWeight: FontWeight.w600);
              }

              return Align(
                alignment: isUser
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: bubbleColor,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isUser ? 16 : 4),
                      bottomRight: Radius.circular(isUser ? 4 : 16),
                    ),
                  ),
                  child: Text(message['text'] ?? '', style: textStyle),
                ),
              );
            },
          ),
        ),

        // Starter Prompt Chips when idle
        if (showStarterPrompts)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                ActionChip(
                  label: Text(ref.watch(trProvider('prompt_week_summary'))),
                  onPressed: () =>
                      _handleSend(ref.read(trProvider('prompt_week_summary'))),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: Text(ref.watch(trProvider('prompt_top_spend'))),
                  onPressed: () =>
                      _handleSend(ref.read(trProvider('prompt_top_spend'))),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: Text(ref.watch(trProvider('prompt_cut_back'))),
                  onPressed: () =>
                      _handleSend(ref.read(trProvider('prompt_cut_back'))),
                ),
              ],
            ),
          ),

        // 2. THE CHAT INPUT BAR
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    decoration: InputDecoration(
                      hintText: ref.watch(trProvider('ask_about_budget')),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (_) => _handleSend(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send),
                  color: colorScheme.primary,
                  onPressed: () => _handleSend(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
