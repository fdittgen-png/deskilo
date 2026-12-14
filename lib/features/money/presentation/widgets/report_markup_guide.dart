// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import 'report_field_picker.dart';

/// #966 — the markup mode's guide, in place of a flat run of every
/// placeholder the engine knows. Collapsed by default behind one
/// expander; inside: how a band works in two sentences, a button that
/// opens the grouped field picker (name + meaning, searchable), the
/// line markup one sign per row, and three ready-made Liquid pieces.
/// Everything inserts at the caret of the band last edited through
/// [onInsert]; the syntax itself is language and stays identical in
/// every locale (HARD RULE #1).
class ReportMarkupGuide extends StatelessWidget {
  const ReportMarkupGuide({
    super.key,
    required this.onInsert,
    this.textKeys = const [],
  });

  /// Receives the markup to put at the caret.
  final ValueChanged<String> onInsert;

  /// #880 — the owner's text keys, offered by the picker as `text.<key>`.
  final List<String> textKeys;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
      color: theme.colorScheme.primary,
    );
    return ExpansionTile(
      key: const ValueKey('report-markup-guide'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
      title: Text(
        l10n.reportGuideTitle,
        style: theme.textTheme.titleSmall,
      ),
      children: [
        Text(
          l10n.reportGuideIntro,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            key: const ValueKey('report-guide-insert-field'),
            icon: const Icon(Icons.data_object),
            label: Text(l10n.reportGuideInsertField),
            onPressed: () async {
              final markup =
                  await showReportFieldPicker(context, textKeys: textKeys);
              if (markup != null) onInsert(markup);
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.reportGuideMarkupTitle,
            style: theme.textTheme.labelLarge),
        const SizedBox(height: AppSpacing.xs),
        for (final row in _reportMarkupRows(l10n))
          InkWell(
            key: ValueKey('report-markup-${row.id}'),
            onTap: () => onInsert(row.example),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 150,
                    child: Text(row.example, style: mono),
                  ),
                  Expanded(
                    child: Text(row.meaning, style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.reportGuideSnippetsTitle,
            style: theme.textTheme.labelLarge),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final snippet in _reportLiquidSnippets(l10n))
              ActionChip(
                key: ValueKey('report-snippet-${snippet.id}'),
                label: Text(snippet.label),
                onPressed: () => onInsert(snippet.markup),
              ),
          ],
        ),
      ],
    );
  }
}

/// One line-markup rule: the sign as an example line, and what it does.
typedef _ReportMarkupRow = ({String id, String example, String meaning});

/// The line markup the renderer accepts, one row each, in reading order.
/// The examples are syntax (identical everywhere); the meanings are
/// translated.
List<_ReportMarkupRow> _reportMarkupRows(AppLocalizations l10n) => [
      (
        id: 'heading',
        example: '# Title',
        meaning: l10n.reportMarkupHeading,
      ),
      (
        id: 'section',
        example: '## Section',
        meaning: l10n.reportMarkupSection,
      ),
      (
        id: 'small',
        example: '> small text',
        meaning: l10n.reportMarkupSmall,
      ),
      (
        id: 'rule',
        example: '---',
        meaning: l10n.reportMarkupRule,
      ),
      (
        id: 'table',
        example: 'a | b | c',
        meaning: l10n.reportMarkupTable,
      ),
      (
        id: 'bold-row',
        example: '= a | b',
        meaning: l10n.reportMarkupBoldRow,
      ),
      (
        id: 'columns',
        example: ':::\nleft\n|||\nright\n:::',
        meaning: l10n.reportMarkupColumns,
      ),
      (
        id: 'image',
        example: '![logo|m|left]',
        meaning: l10n.reportMarkupImage,
      ),
    ];

/// One ready-made Liquid piece: what it is for, and the markup.
typedef _ReportLiquidSnippet = ({String id, String label, String markup});

/// The three Liquid patterns a band actually needs; anything else is
/// the same three combined.
List<_ReportLiquidSnippet> _reportLiquidSnippets(AppLocalizations l10n) => [
      (
        id: 'if',
        label: l10n.reportGuideSnippetIf,
        markup: '{% if due_date != "" %}{{ due_date }}{% endif %}',
      ),
      (
        id: 'loop',
        label: l10n.reportGuideSnippetLoop,
        markup:
            '{% for line in lines %}{{ line.label }} | {{ line.amount }}\n'
            '{% endfor %}',
      ),
      (
        id: 'title',
        label: l10n.reportGuideSnippetTitle,
        markup: '{% if credit_note %}CREDIT NOTE{% elsif proforma %}PROFORMA'
            '{% else %}INVOICE{% endif %} {{ number }}',
      ),
    ];

/// Puts [markup] at the caret of [value] (replacing a selection), the
/// caret landing after it; without a valid selection it appends. Pure,
/// so the sheet's undo history sees one change.
TextEditingValue insertMarkupAt(TextEditingValue value, String markup) {
  final selection = value.selection;
  final start = selection.isValid ? selection.start : value.text.length;
  final end = selection.isValid ? selection.end : start;
  return value.copyWith(
    text: value.text.replaceRange(start, end, markup),
    selection: TextSelection.collapsed(offset: start + markup.length),
    composing: TextRange.empty,
  );
}
