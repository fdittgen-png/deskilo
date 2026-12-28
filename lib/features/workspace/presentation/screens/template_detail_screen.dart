// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/template_compare.dart';
import '../../domain/configuration_brings.dart';
import '../../domain/configuration_path.dart';
import '../../domain/template_capabilities.dart';
import '../../domain/template_inspection.dart';
import '../../domain/workspace_template.dart';
import '../configuration_brings_words.dart';
import '../configuration_path_words.dart';
import '../template_words.dart';
import '../widgets/newer_version_notice.dart';
import 'template_compare_screen.dart';

/// What a configuration holds, read-only: first what it brings to a business, in words; beneath it, closed, every setting
/// the server's inspection found, grouped by section, each with its value or its state in words (not only what is on), and
/// a search that finds "refund" in the validation section as easily as a feature by its name. One that brings nothing a
/// person would name, a floor plan alone, shows the settings at once. Nothing here writes a setting or opens an editor.
class TemplateDetailScreen extends ConsumerStatefulWidget {
  const TemplateDetailScreen({super.key, required this.template});
  final WorkspaceTemplate template;

  @override
  ConsumerState<TemplateDetailScreen> createState() =>
      _TemplateDetailScreenState();
}

class _TemplateDetailScreenState extends ConsumerState<TemplateDetailScreen> {
  String _filter = '';

  /// Whether the list of all settings is open beneath what the configuration brings.
  bool _all = false;

  /// Opens or closes the list of all settings; closed, it forgets what was searched for.
  void _toggleAll() => setState(() {
    _all = !_all;
    _filter = '';
  });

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
        data: _page,
      ),
    );
  }

  /// The page of [t]: what it brings, and its settings, closed beneath that or at once where it brings nothing.
  Widget _page(TemplateInspection t) {
    final l10n = context.l10n;
    // The keys that tie the rows of a configuration together say nothing to a person.
    final fields = [for (final f in t.fields) if (!isRowReference(f.value)) f];
    final brings = configurationBringsWords(l10n, appFormatOf(context), ConfigurationBrings.of(t.fields));
    final open = _all || brings.isEmpty;
    final needle = _filter.trim().toLowerCase();
    final settings = open ? _settingsOf(l10n, fields, needle) : const <_SettingsPart>[];
    final search = [
      if (fields.isNotEmpty)
        AppSearchField(
          key: const ValueKey('template-detail-search'),
          hint: l10n.templateDetailSearch,
          onChanged: (v) => setState(() => _filter = v),
        ),
      if (settings.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Text(
            key: const ValueKey('template-detail-none'),
            needle.isEmpty ? l10n.templateDetailEmpty : l10n.templateDetailNone,
          ),
        ),
    ];
    // Each part of the configuration a section, its name beside its values at the desk.
    return KeyedSubtree(
      key: const ValueKey('template-detail'),
      child: SectionedPage(
        id: 'template-detail',
        header: [
          const NewerVersionsUnread(),
          NewerVersionNotice(template: widget.template),
          if (brings.isEmpty) ...search,
        ],
        sections: [
          for (final part in brings)
            PageSection(
              id: 'brings-${part.id}',
              title: part.title,
              children: [for (final line in part.lines) _BroughtTile(line: line)],
            ),
          if (brings.isNotEmpty)
            PageSection(
              id: 'all',
              title: l10n.compareAll,
              children: [
                _AllSettingsTile(
                  key: const ValueKey('template-detail-all-settings'),
                  count: fields.length,
                  open: open,
                  onTap: _toggleAll,
                ),
                if (open)
                  Padding(
                    padding: AppSpacing.gutterAll,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: search),
                  ),
              ],
            ),
          for (final part in settings)
            PageSection(
              id: part.id,
              title: part.title,
              children: [
                for (final (path, words, value) in part.rows) _TemplateFieldRow(path: path, words: words, value: value),
              ],
            ),
        ],
      ),
    );
  }
}

/// One part of the settings: the technical name of each value, where it stands in words, and the value.
typedef _SettingsPart = ({String id, String title, List<(String, ConfigurationPathWords, String)> rows});

/// The [fields] that say [needle] in their words, their value or their technical name, by part, sorted by its title.
List<_SettingsPart> _settingsOf(AppLocalizations l10n, List<TemplateFieldRecord> fields, String needle) {
  final parts = <String, _SettingsPart>{};
  for (final f in fields) {
    final path = ConfigurationPath.of(f.path);
    final words = configurationPathWords(l10n, path);
    final cell = ComparisonCell(value: f.value, disposition: f.disposition, absent: f.absent);
    final value = comparisonCellText(l10n, cell);
    // by its words, and by the technical name for who knows it
    final hay = '${words.part} ${words.row} ${words.field} ${f.path} $value'.toLowerCase();
    if (!hay.contains(needle)) continue;
    final id = path.wording ? 'lexicon' : path.part.wire;
    (parts[id] ??= (id: id, title: words.part, rows: [])).rows.add((f.path, words, value));
  }
  return parts.values.toList()..sort((a, b) => compareNames(a.title, b.title));
}

/// The line that opens and closes the list of all settings.
class _AllSettingsTile extends StatelessWidget {
  const _AllSettingsTile({super.key, required this.count, required this.open, required this.onTap});

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    expanded: open,
    child: ListTile(
      key: const ValueKey('template-detail-all'),
      title: Text(context.l10n.configurationBringsSettings(count)),
      trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
      onTap: onTap,
    ),
  );
}

/// One thing a configuration brings: its name, and beneath it what is stated about it.
class _BroughtTile extends StatelessWidget {
  const _BroughtTile({required this.line});

  final BroughtLine line;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(line.name),
    subtitle: line.detail.isEmpty ? null : Text(line.detail),
  );
}

/// One field a template holds, in words, with its value: beside it while that is short, else below it, where a phone has
/// the width for it.
class _TemplateFieldRow extends StatelessWidget {
  const _TemplateFieldRow({required this.path, required this.words, required this.value});

  /// The technical name, which keys the row.
  final String path;
  final ConfigurationPathWords words;
  final String value;

  /// How many letters of the usual size fit beside the name of a field on a phone.
  static const _besideLetters = 16;

  @override
  Widget build(BuildContext context) {
    final beside = MediaQuery.textScalerOf(context).scale(value.length.toDouble()) <= _besideLetters;
    final below = [if (words.row.isNotEmpty) words.row, if (!beside) value].join('\n');
    return ListTile(
      key: ValueKey('template-detail-row-$path'),
      dense: true,
      title: Text(words.field),
      subtitle: below.isEmpty ? null : Text(below),
      trailing: beside ? Text(value) : null,
    );
  }
}
