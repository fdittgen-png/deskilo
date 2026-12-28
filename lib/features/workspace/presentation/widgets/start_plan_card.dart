// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/workspace_template.dart';
import '../template_words.dart';
import 'template_plan_picture.dart';

/// One plan a new business can start from, as a card of the creation wizard; without a [template] the empty plan, which
/// the person draws or leaves for later.
class StartPlanCard extends ConsumerWidget {
  const StartPlanCard({super.key, this.template, required this.selected, required this.onChosen, this.onDetails, this.autofocus = false, this.places = true});

  final WorkspaceTemplate? template;

  /// How many lines the description of a stored plan may take. Its author writes it, so it has no other limit.
  static const _descriptionLines = 3;

  /// Whether this is the plan the business starts from.
  final bool selected;

  final VoidCallback onChosen;

  /// Whether the card takes the focus when its screen opens.
  final bool autofocus;

  /// Whether the business books places: without a [template] the card then speaks of an empty plan, else of starting empty.
  final bool places;

  /// Opens what the template holds; the empty plan has nothing to open.
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The keyboard goes from a card to its own button, not along the row of cards first.
    return FocusTraversalGroup(child: _card(context, ref));
  }

  /// The surface: the choice, and under it the button that opens the plan.
  Widget _card(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final template = this.template;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: selected ? colors.secondaryContainer : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // One choice of a group, chosen or not: the colour and the tick alone say it to the eye only.
          // It fills the card, whose row gives it a height, so a tap anywhere on it chooses.
          Expanded(
            child: Semantics(
              container: true,
              inMutuallyExclusiveGroup: true,
              checked: selected,
              child: InkWell(
                key: ValueKey(template == null ? 'template-empty' : 'template-${template.key}'),
                autofocus: autofocus,
                onTap: onChosen,
                child: Padding(padding: AppSpacing.mdAll, child: _content(context, ref)),
              ),
            ),
          ),
          if (template != null && onDetails != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: ValueKey('template-details-${template.key}'),
                icon: const Icon(Icons.list_alt_outlined),
                label: Text(context.l10n.templateDetails),
                onPressed: onDetails,
              ),
            ),
        ],
      ),
    );
  }

  /// The picture, the name with its mark, what the plan holds and what it is for.
  Widget _content(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final template = this.template;
    final description = template == null ? (places ? l10n.onboardingStartEmptyDesc : l10n.onboardingStartBlankDesc) : templateDescription(l10n, template);
    final picture = template == null ? null : templatePlanPicture(context, ref, template);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (picture != null) ...[picture, const SizedBox(height: AppSpacing.sm)],
        // The picture's spoken label already holds the name and the numbers.
        ExcludeSemantics(
          excluding: picture != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      template == null ? (places ? l10n.onboardingStartEmpty : l10n.onboardingStartBlank) : templateName(l10n, template),
                      style: text.titleMedium,
                    ),
                  ),
                  if (selected) const Icon(Icons.check_circle),
                ],
              ),
              if (template != null) Text(templateCounts(l10n, template), style: text.bodyMedium),
            ],
          ),
        ),
        if (description.isNotEmpty)
          Text(
            description,
            style: text.bodySmall,
            maxLines: template == null ? null : _descriptionLines,
            overflow: template == null ? null : TextOverflow.ellipsis,
          ),
      ],
    );
  }
}
