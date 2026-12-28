// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../domain/template_capabilities.dart';
import '../../domain/workspace_template.dart';
import '../template_words.dart';
import 'template_plan_picture.dart';
import 'template_why_match.dart';

/// A template of the library: its plan as a picture where the window has room, its words, and its actions.
class TemplateCard extends ConsumerWidget {
  const TemplateCard({
    super.key,
    required this.template,
    this.trailing,
    this.note,
    this.shortlisted,
    this.onShortlist,
    this.onDetails,
    this.evidence,
  });

  final WorkspaceTemplate template;

  /// #1660 — what this template says about each capability searched for;
  /// null or empty outside a capability search.
  final Map<String, CapabilityEvidence>? evidence;

  /// #1660 — whether it is on the compare shortlist; null hides the toggle.
  final bool? shortlisted;
  final VoidCallback? onShortlist;

  /// #1660 — opens what the template holds, read-only.
  final VoidCallback? onDetails;

  final Widget? trailing;

  /// What the card says beneath the description, with its own action.
  final Widget? note;

  /// The width of the picture beside the words.
  static const pictureWidth = 160.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gives = [
      templateCounts(l10n, template),
      if (template.carriesConfiguration)
        l10n.libraryCarriesSettings,
    ].join(' · ');
    final visibility = switch (template.visibility) {
      TemplateVisibility.builtin =>
        l10n.libraryVisibilityBuiltin,
      TemplateVisibility.private => l10n.libraryVisibilityPrivate,
      TemplateVisibility.shared =>
        l10n.libraryVisibilityShared,
      TemplateVisibility.public =>
        l10n.libraryVisibilityPublic,
      TemplateVisibility.unknown => '',
    };
    final description = templateDescription(l10n, template);
    // On a phone the words have the whole width and the action stands below them.
    final wide = WindowClass.of(context).atLeast(WindowClass.medium);
    final picture = wide ? templatePlanPicture(context, ref, template) : null;
    final lines = [
      gives,
      if (description.isNotEmpty) description,
      [
        if (template.tags.isNotEmpty) [for (final tag in template.tags) templateTagName(l10n, tag)].join(', '),
        if (visibility.isNotEmpty) visibility,
      ].join(' · '),
    ];
    final words = lines.where((l) => l.isNotEmpty).join('\n');
    final action = wide ? trailing : null;
    final tile = ListTile(
      key: const ValueKey('template-card-compare-remove'),
      leading: picture != null || !wide ? null : const Icon(Icons.grid_view_outlined),
      title: Text(templateName(l10n, template)),
      subtitle: wide ? Text(words) : null,
      isThreeLine: wide && lines.where((l) => l.isNotEmpty).length > 2,
      trailing: shortlisted == null
          ? action
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: ValueKey('template-shortlist-${template.key}'),
                  tooltip: shortlisted!
                      ? (l10n.compareRemove)
                      : (l10n.compareAdd),
                  isSelected: shortlisted,
                  icon: const Icon(Icons.add_chart_outlined),
                  selectedIcon: const Icon(Icons.bar_chart),
                  onPressed: onShortlist,
                ),
                ?action,
              ],
            ),
    );
    return Card(
      key: ValueKey('library-template-${template.key}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (picture != null)
            Row(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
                  child: SizedBox(width: pictureWidth, child: picture),
                ),
                Expanded(child: tile),
              ],
            )
          else
            tile,
          if (!wide) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(words, style: Theme.of(context).textTheme.bodyMedium),
            ),
            if (trailing case final below?)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(padding: const EdgeInsets.all(AppSpacing.sm), child: below),
              ),
          ],
          ?note,
          if (evidence case final e? when e.isNotEmpty)
            TemplateWhyMatch(templateKey: template.key, evidence: e),
          if (onDetails != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: ValueKey('template-details-${template.key}'),
                icon: const Icon(Icons.list_alt_outlined),
                label: Text(l10n.templateDetails),
                onPressed: onDetails,
              ),
            ),
        ],
      ),
    );
  }
}
