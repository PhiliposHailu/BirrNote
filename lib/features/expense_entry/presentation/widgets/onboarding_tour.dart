import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';
import '../../../../core/utils/locale_provider.dart';

final GlobalKey budgetHeaderKey = GlobalKey();
final GlobalKey expenseListKey = GlobalKey();
final GlobalKey chatInputKey = GlobalKey();

class OnboardingTour {
  static List<TargetFocus> _createTargets(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    Widget buildContentCard(String title, String description) {
      return Card(
        elevation: 8,
        color: colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return [
      TargetFocus(
        identify: "TargetBudgetHeader",
        keyTarget: budgetHeaderKey,
        shape: ShapeLightFocus.RRect,
        radius: 16,
        contents: [
          TargetContent(
            align: ContentAlign.bottom,
            builder: (context, controller) {
              return buildContentCard(
                ref.watch(trProvider('budget_tour_title')),
                ref.watch(trProvider('budget_tour_desc')),
              );
            },
          ),
        ],
      ),
      TargetFocus(
        identify: "TargetExpenseList",
        keyTarget: expenseListKey,
        shape: ShapeLightFocus.RRect,
        radius: 16,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            builder: (context, controller) {
              return buildContentCard(
                ref.watch(trProvider('log_tour_title')),
                ref.watch(trProvider('log_tour_desc')),
              );
            },
          ),
        ],
      ),
      TargetFocus(
        identify: "TargetChatInput",
        keyTarget: chatInputKey,
        shape: ShapeLightFocus.RRect,
        radius: 24,
        contents: [
          TargetContent(
            align: ContentAlign.top,
            builder: (context, controller) {
              return buildContentCard(
                ref.watch(trProvider('chat_tour_title')),
                ref.watch(trProvider('chat_tour_desc')),
              );
            },
          ),
        ],
      ),
    ];
  }

  static void show(BuildContext context, WidgetRef ref) {
    TutorialCoachMark(
      targets: _createTargets(context, ref),
      colorShadow: Colors.black,
      opacityShadow: 0.8,
      textSkip: ref.watch(trProvider('skip')),
      textStyleSkip: const TextStyle(
        fontWeight: FontWeight.bold,
        color: Colors.amber,
        fontSize: 15,
      ),
      alignSkip: Alignment.topRight,
      paddingFocus: 4,
    ).show(context: context);
  }
}
