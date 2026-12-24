// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/template_compare.dart';
import '../../domain/template_capabilities.dart';
import '../../domain/template_inspection.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_template.dart';
import '../feature_names.dart';
import '../template_words.dart';
import 'template_compare_screen.dart';

/// The section a concrete path belongs to: `workspace.feature_flags`,
/// `workspace.booking_rules`, `tables.plans`, `floor_plan`, ...
String _templateDetailSection(String path) {
  final table = RegExp(r'^tables\.([a-z_]+)').firstMatch(path);
  if (table != null) return 'tables.${table.group(1)}';
  final parts = path.split('.');
  if (parts.first == _workspaceRoot && parts.length > 1) {
    return 'workspace.${parts[1].split('[').first}';
  }
  return parts.first.split('[').first;
}

/// #1660 — what a template holds, read-only: every setting the server's
/// inspection found, grouped by section, each with its value or its state
/// in words (not only what is on), and a search that finds "refund" in
/// the validation section as easily as a feature by its name. Nothing
/// here writes a setting or opens an editor.
class TemplateDetailScreen extends ConsumerStatefulWidget {
  const TemplateDetailScreen({super.key, required this.template});
  final WorkspaceTemplate template;

  @override
  ConsumerState<TemplateDetailScreen> createState() =>
      _TemplateDetailScreenState();
}

class _TemplateDetailScreenState extends ConsumerState<TemplateDetailScreen> {
  String _filter = '';

  String _label(AppLocalizations l10n, TemplateFieldRecord f) {
    const flag = 'workspace.feature_flags.';
    if (f.path.startsWith(flag)) {
      final key = f.path.substring(flag.length);
      final feature = WorkspaceFeature.values
          .where((w) => w.dbKey == key)
          .firstOrNull;
      if (feature != null) return featureName(l10n, feature);
    }
    return f.path
        .substring(_templateDetailSection(f.path).length)
        .replaceFirst(RegExp(r'^\.'), '');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inspection = ref.watch(
      templateInspectionProvider(widget.template.id),
    );
    return Scaffold(
      appBar: pageBar(context, title: templateName(l10n, widget.template)),
      body: inspection.when(
        loading: () => const LoadingView(),
        error: (e, _) => Padding(
          padding: AppSpacing.gutterAll,
          child: ReadFailureBanner(
            key: const ValueKey('template-detail-unavailable'),
            error: e,
            onRetry: () => ref.invalidate(
              templateInspectionProvider(widget.template.id),
            ),
          ),
        ),
        data: (t) {
          final needle = _filter.trim().toLowerCase();
          final rows = <String, List<(String, String, String)>>{};
          for (final f in t.fields) {
            final label = _label(l10n, f);
            final value = comparisonCellText(
              l10n,
              ComparisonCell(
                value: f.value,
                disposition: f.disposition,
                absent: f.absent,
              ),
            );
            final hay = '$label ${f.path} $value'.toLowerCase();
            if (needle.isNotEmpty && !hay.contains(needle)) continue;
            (rows[_templateDetailSection(f.path)] ??= []).add((
              f.path,
              label,
              value,
            ));
          }
          final sections = rows.keys.toList()..sort();
          // #4795 -- each part of the template a section, its name beside its values at the desk.
          return KeyedSubtree(
            key: const ValueKey('template-detail'),
            child: SectionedPage(
            id: 'template-detail',
            header: [
              AppSearchField(
                key: const ValueKey('template-detail-search'),
                hint: l10n.templateDetailSearch,
                onChanged: (v) => setState(() => _filter = v),
              ),
              if (sections.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: Text(
                    key: const ValueKey('template-detail-none'),
                    l10n.templateDetailNone,
                  ),
                ),
            ],
            sections: [
              for (final section in sections)
                PageSection(
                  id: section,
                  title: section,
                  children: [
                    for (final (path, label, value) in rows[section]!)
                      ListTile(
                        key: ValueKey('template-detail-row-$path'),
                        dense: true,
                        title: Text(label),
                        trailing: Text(value),
                      ),
                  ],
                ),
            ],
            ),
          );
        },
      ),
    );
  }
}

/// The root of a template path that names a workspace field.
const _workspaceRoot = 'workspace';
