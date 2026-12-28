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
import '../../application/template_compare.dart';
import '../../domain/configuration_path.dart';
import '../../domain/template_capabilities.dart';
import '../../domain/workspace_template.dart';
import '../configuration_path_words.dart';
import '../template_words.dart';
import 'template_compare_screen.dart';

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
          final rows = <String, List<(String, ConfigurationPathWords, String)>>{};
          final titles = <String, String>{};
          for (final f in t.fields) {
            final path = ConfigurationPath.of(f.path);
            final words = configurationPathWords(l10n, path);
            final value = comparisonCellText(
              l10n,
              ComparisonCell(
                value: f.value,
                disposition: f.disposition,
                absent: f.absent,
              ),
            );
            // by its words, and by the technical name for who knows it
            final hay = '${words.part} ${words.row} ${words.field} ${f.path} $value'.toLowerCase();
            if (needle.isNotEmpty && !hay.contains(needle)) continue;
            final section = path.wording ? 'lexicon' : path.part.wire;
            titles[section] = words.part;
            (rows[section] ??= []).add((f.path, words, value));
          }
          final sections = rows.keys.toList()..sort((a, b) => titles[a]!.compareTo(titles[b]!));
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
                  title: titles[section]!,
                  children: [
                    for (final (path, words, value) in rows[section]!)
                      ListTile(
                        key: ValueKey('template-detail-row-$path'),
                        dense: true,
                        title: Text(words.field),
                        subtitle: words.row.isEmpty ? null : Text(words.row),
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
