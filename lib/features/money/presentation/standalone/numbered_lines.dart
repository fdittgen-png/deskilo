// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4996 -- the line numbers of a quotation's or an order's lines while it is composed: the number field and the move up
// and down controls of each line, Renumber, and the note naming the lines an insert or a move renumbered. Every rule is
// the domain's (`line_numbering.dart`); this only applies its answers to the forms.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/line_numbering.dart';
import '../../domain/standalone_invoice.dart';
import 'document_composer.dart';
import 'line_asks.dart' show StandaloneLineFact;
import 'standalone_line_form.dart';

/// Why a typed number is refused, in words.
String _lineNumberProblemText(AppLocalizations l, LineNumberProblem problem) =>
    switch (problem) {
      LineNumberProblem.notDigits => l.lineNumberNotDigits,
      LineNumberProblem.outOfRange => l.lineNumberOutOfRange,
      LineNumberProblem.taken => l.lineNumberTaken,
    };

/// Gives [forms] the identities of the [saved] lines that carry the same number (by value); false, and nothing given,
/// unless every form finds its line.
bool takeLineIdsByNumber(
  List<StandaloneLineForm> forms,
  List<StandaloneLine> saved,
) {
  if (saved.length != forms.length) return false;
  final byValue = {for (final s in saved) lineNumberValue(s.lineNo): s.lineId};
  final ids = [for (final f in forms) byValue[lineNumberValue(f.lineNo.text)]];
  if (ids.contains(null) || byValue.containsKey(null)) return false;
  for (final (i, id) in ids.indexed) {
    forms[i].lineId = id;
  }
  return true;
}

/// What a quotation or an order does with its line numbers.
extension NumberedLines on CommercialDocumentDraft {
  List<String> get _numbers => [for (final l in lines) l.lineNo.text.trim()];

  int get _step => numberStep ?? 10;

  /// What is wrong with the number of line [index]; null when it may stand (or the lines carry none).
  LineNumberProblem? problemAt(int index) {
    if (numberStep == null) return null;
    final numbers = _numbers;
    return lineNumberProblem(numbers[index], [...numbers]..removeAt(index));
  }

  /// Whether a line's number is refused.
  bool get hasNumberProblem =>
      numberStep != null &&
      [for (var i = 0; i < lines.length; i++) problemAt(i)]
          .any((p) => p != null);

  /// Takes [step] and numbers the document: lines without numbers get the series (all of them) or the next numbers, and
  /// the lines stand in the order of their numbers.
  void startNumbering(int step) {
    numberStep = step;
    final numbers = _numbers;
    if (numbers.every((n) => n.isEmpty)) {
      final series = defaultLineNumbers(lines.length, step);
      for (final (i, l) in lines.indexed) {
        l.lineNo.text = series[i];
      }
    } else {
      for (final l in lines.where((l) => l.lineNo.text.trim().isEmpty)) {
        l.lineNo.text = _next();
      }
    }
    sortByNumber();
  }

  /// The number a line added at the end takes.
  String _next() {
    final valid = [for (final n in [..._numbers, ...charges.numbers]) ?lineNumberValue(n)]..sort();
    return insertLineNumber(
          [for (final v in valid) lineNumberText(v)],
          valid.length,
          step: _step,
        )?.numbers.last ??
        '';
  }

  /// The lines in the order of their numbers (a number that is none last).
  void sortByNumber() {
    final order = lineNumberOrder(_numbers);
    final sorted = [for (final i in order) lines[i]];
    lines
      ..clear()
      ..addAll(sorted);
  }

  /// A new line at the end, numbered when the document numbers its lines.
  void addLine() {
    final form = StandaloneLineForm();
    if (numberStep != null) form.lineNo.text = _next();
    lines.add(form);
    renumbered = const [];
  }

  /// A new line at the end with the cursor in its first field, once the page shows it.
  void addLineAndGoOn() {
    addLine();
    final added = lines.last;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // taken off again before the page showed it
      if (!lines.contains(added)) return;
      added.asking.nodes[StandaloneLineFact.description]?.requestFocus();
    });
  }

  /// Moves line [index] up ([delta] -1) or down (1): it takes a number between its new neighbours; false when it cannot move.
  bool moveLine(int index, int delta) {
    if (hasNumberProblem) return false;
    sortByNumber();
    final to = index + delta;
    if (to < 0 || to >= lines.length) return false;
    final moved = moveLineNumber(_numbers, index, to, step: _step);
    if (moved == null) return false;
    final form = lines.removeAt(index);
    lines.insert(to, form);
    for (final (i, l) in lines.indexed) {
      l.lineNo.text = moved.numbers[i];
    }
    renumbered = moved.renumbered;
    return true;
  }

  /// Renumber: every line back to the series, in the order shown.
  void renumber() {
    if (!hasNumberProblem) sortByNumber();
    final series = renumberLines(lines.length, _step);
    for (final (i, l) in lines.indexed) {
      l.lineNo.text = series[i];
    }
    renumbered = const [];
  }
}

/// The number of line [index], which the person may type over: at the start of its row, or beside its arrows.
class LineNumberField extends StatelessWidget {
  const LineNumberField({
    super.key,
    required this.keyPrefix,
    required this.draft,
    required this.index,
    required this.enabled,
    required this.onChanged,
    required this.width,
    this.onEnter,
  });

  final String keyPrefix;
  final CommercialDocumentDraft draft;
  final int index;
  final bool enabled;
  final VoidCallback onChanged;

  /// How wide the field of the number is.
  final double width;

  /// What Enter in the number does; null: it only ends the typing.
  final VoidCallback? onEnter;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final problem = draft.problemAt(index);
    return SizedBox(
      width: width,
      child: AppTextField(
        key: ValueKey('$keyPrefix-line-$index-no'),
        controller: draft.lines[index].lineNo,
        label: l.lineNumberLabel,
        error: problem == null ? null : _lineNumberProblemText(l, problem),
        keyboardType: TextInputType.number,
        inputFormatters: [
          LengthLimitingTextInputFormatter(lineNumberWidth + 1),
        ],
        counter: false,
        enabled: enabled,
        onChanged: (_) => onChanged(),
        onSubmitted: switch (onEnter) {
          final enter? => (_) => enter(),
          null => null,
        },
      ),
    );
  }
}

/// The two arrows that move line [index] up and down among the lines.
class LineMoveArrows extends StatelessWidget {
  const LineMoveArrows({
    super.key,
    required this.keyPrefix,
    required this.draft,
    required this.index,
    required this.enabled,
    required this.onChanged,
  });

  final String keyPrefix;
  final CommercialDocumentDraft draft;
  final int index;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final number = draft.lines[index].lineNo.text.trim();
    void move(int delta) {
      if (draft.moveLine(index, delta)) onChanged();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: ValueKey('$keyPrefix-line-$index-up'),
          tooltip: l.lineNumberMoveUp(number),
          onPressed: enabled && index > 0 ? () => move(-1) : null,
          icon: const Icon(Icons.arrow_upward),
        ),
        IconButton(
          key: ValueKey('$keyPrefix-line-$index-down'),
          tooltip: l.lineNumberMoveDown(number),
          onPressed: enabled && index < draft.lines.length - 1
              ? () => move(1)
              : null,
          icon: const Icon(Icons.arrow_downward),
        ),
      ],
    );
  }
}

/// Renumber, and the note naming the lines the last insert or move renumbered.
class NumberedLinesFooter extends StatelessWidget {
  const NumberedLinesFooter({
    super.key,
    required this.keyPrefix,
    required this.draft,
    required this.enabled,
    required this.onChanged,
  });

  final String keyPrefix;
  final CommercialDocumentDraft draft;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final moved = draft.renumbered;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (moved.isNotEmpty) ...[
          const FormGap.small(),
          Text(
            l.lineNumberRenumbered(
              [for (final m in moved) '${m.from} → ${m.to}'].join(', '),
            ),
            key: ValueKey('$keyPrefix-renumbered'),
          ),
        ],
        const FormGap.small(),
        TextButton.icon(
          key: ValueKey('$keyPrefix-renumber'),
          onPressed: enabled && draft.lines.length > 1
              ? () {
                  draft.renumber();
                  onChanged();
                }
              : null,
          icon: const Icon(Icons.format_list_numbered),
          label: Text(l.lineNumberRenumber),
        ),
      ],
    );
  }
}
