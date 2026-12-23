// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/template_capabilities.dart';
import '../../domain/workspace_template.dart';
import 'template_why_match.dart';

class TemplateCard extends StatelessWidget {
  const TemplateCard({
    super.key,
    required this.template,
    this.selected,
    this.onTap,
    this.trailing,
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

  /// Null outside selection mode.
  final bool? selected;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = template.counts;
    final gives = [
      l10n.libraryCounts(c.levels, c.desks, c.seats),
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
    final lines = [
      gives,
      if (template.description.isNotEmpty) template.description,
      [
        if (template.tags.isNotEmpty) template.tags.join(', '),
        if (visibility.isNotEmpty) visibility,
      ].join(' · '),
    ];
    final isSelected = selected ?? false;
    final tile = ListTile(
      key: const ValueKey('template-card-compare-remove'),
      leading: Icon(isSelected ? Icons.check : Icons.grid_view_outlined),
      title: Text(template.name),
      subtitle: Text(lines.where((l) => l.isNotEmpty).join('\n')),
      isThreeLine: lines.where((l) => l.isNotEmpty).length > 2,
      selected: isSelected,
      onTap: onTap,
      trailing: shortlisted == null
          ? trailing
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
                ?trailing,
              ],
            ),
    );
    return Card(
      // The selection keys stay the ones onboarding tests pin; the
      // library's row key stays the library's.
      key: ValueKey(
        selected == null
            ? 'library-template-${template.key}'
            : 'template-${template.key}',
      ),
      color: isSelected
          ? Theme.of(context).colorScheme.secondaryContainer
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Where one template is chosen, a screen reader hears one choice of a group, chosen or not; the colour and the
          // tick alone say it to the eye only. The buttons at the end stay stops of their own.
          if (selected case final chosen?)
            Semantics(container: true, inMutuallyExclusiveGroup: true, checked: chosen, child: tile)
          else
            tile,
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
