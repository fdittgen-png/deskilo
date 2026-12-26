// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer's code of each unit in the delivery sheet: under a line that asks for them a field that reads one after the
// other, how many are there of how many, and each code with the way to take it out. The codes are any text of the customer's
// own, so they never go through the scan field of our pieces, which would look them up.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';

import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/delivery_unit_codes.dart';
import '../domain/goods_delivery_refusal.dart';

/// Why the server refused [refused], in words that name the code or its place in the list.
String unitCodeRefusalText(AppLocalizations l10n, RefusedUnitCode refused) => switch (refused.reason) {
  UnitCodeRefusal.notAsked => l10n.goodsDeliverUnitCodesNotAsked,
  UnitCodeRefusal.malformed => l10n.goodsDeliverUnitCodesUnread,
  UnitCodeRefusal.notWhole => l10n.goodsDeliverUnitCodesPart,
  UnitCodeRefusal.count => _countText(l10n, refused.named, refused.needed) ?? l10n.goodsDeliverUnitCodesUnread,
  UnitCodeRefusal.empty => l10n.goodsDeliverUnitCodeEmpty('${refused.place}'),
  UnitCodeRefusal.tooLong => l10n.goodsDeliverUnitCodeLong('${refused.place}', '$unitCodeMaxLength'),
  UnitCodeRefusal.twice => l10n.goodsDeliverUnitCodeTwice(refused.code),
};

/// How many codes are missing or too many; null when [named] are as many as [needed].
String? _countText(AppLocalizations l10n, int named, int needed) => switch (needed - named) {
  0 => null,
  final n when n > 0 => l10n.goodsDeliverUnitCodesMissing(n),
  final n => l10n.goodsDeliverUnitCodesTooMany(-n),
};

/// The field errors are reported under for the codes of the line [lineId].
String _unitCodesField(String lineId) => 'unit-codes-$lineId';

/// What a line's field knows of its sheet: the lines that leave on the same delivery, whether the line also names our own
/// pieces, so that each field needs a heading, and how the sheet is drawn again.
typedef UnitCodesAround = ({Iterable<String> together, bool headed, VoidCallback refresh});

/// The codes of one open sheet and the field of each line they are read in.
class DeliveryUnitCodeFields {
  final entries = UnitCodeEntries();
  final _typed = FormControllers();
  final _focus = <String, FocusNode>{};
  RefusedUnitCode? _refused;

  /// Lets go of the fields.
  void dispose() {
    _typed.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
  }

  /// Takes what still stands in the fields of [lines]: a person who sends has finished the last code.
  void takeTyped(Iterable<String> lines) => lines.forEach(_take);

  /// Takes what stands in the field of [lineId] and makes room for the next code.
  void _take(String lineId) {
    final field = _typed[lineId];
    if (field.text.trim().isEmpty) return;
    entries.take(lineId, field.text);
    field.clear();
    _refused = null;
  }

  /// Why the lines of one delivery cannot be sent, under the field that says it: [sent] is what each delivers, [asked] what
  /// its lines ask. A code may stand once in a delivery, so the lines are looked at together.
  Map<String, String> problems(AppLocalizations l10n, Map<String, ExactQuantity> sent, Map<String, UnitCodesAsked> asked) {
    final leaving = [for (final line in sent.keys) if (asked.containsKey(line)) line];
    final marked = entries.problems(leaving);
    final out = <String, String>{};
    for (final line in leaving) {
      final need = asked[line]!.neededFor(sent[line]!);
      if (need is UnitCodesOfPart) out[line] = l10n.goodsDeliverUnitCodesPart;
      final wrong = marked.keys.where((at) => at.lineId == line).firstOrNull;
      final why = wrong != null
          ? _problemText(l10n, wrong, marked[wrong]!)
          : need is UnitCodesCounted
          ? _countText(l10n, entries.of(line).length, need.count)
          : null;
      if (why != null) out[_unitCodesField(line)] = why;
    }
    return out;
  }

  /// What is wrong with the code [at].
  String _problemText(AppLocalizations l10n, ({String lineId, int index}) at, UnitCodeProblem problem) => switch (problem) {
    UnitCodeProblem.twice => l10n.goodsDeliverUnitCodeTwice(entries.of(at.lineId)[at.index]),
    UnitCodeProblem.tooLong => l10n.goodsDeliverUnitCodeLong('${at.index + 1}', '$unitCodeMaxLength'),
  };

  /// What stands under the line [lineId], which delivers [quantity]: the field, how many are read and each code.
  List<Widget> underLine(
    BuildContext context,
    AppLocalizations l10n,
    String lineId,
    UnitCodesAsked asked,
    ExactQuantity? quantity,
    UnitCodesAround around,
  ) {
    final (:together, :headed, :refresh) = around;
    final theme = Theme.of(context);
    final wrong = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error);
    final codes = entries.of(lineId);
    final marked = entries.problems(together);
    final refused = _refused?.lineId == lineId ? _refused : null;
    // a refusal of one code stands at that code, any other at the field
    final atCode = refused != null && const {UnitCodeRefusal.empty, UnitCodeRefusal.tooLong, UnitCodeRefusal.twice}.contains(refused.reason);
    final (count, off) = _countWords(l10n, codes.length, quantity == null ? null : asked.neededFor(quantity));
    void read() {
      _take(lineId);
      refresh();
      _focusOf(lineId).requestFocus();
    }

    return [
      if (headed) ...[
        Text(l10n.goodsDeliverUnitCodesHeading, key: ValueKey('goods-deliver-codes-heading-$lineId'), style: theme.textTheme.titleSmall),
        const FormGap.small(),
      ],
      AppTextField(
        key: ValueKey('goods-deliver-codes-$lineId'),
        controller: _typed[lineId],
        fieldKey: _unitCodesField(lineId),
        focusNode: _focusOf(lineId),
        label: l10n.goodsDeliverUnitCodes,
        helper: l10n.goodsDeliverUnitCodesHint,
        error: refused == null || atCode ? null : unitCodeRefusalText(l10n, refused),
        autocorrect: false,
        // several lines, or a pasted list would lose its line breaks and become one long code
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.done,
        minLines: 1,
        maxLines: 4,
        onChanged: (text) {
          if (text.contains(RegExp(r'[\r\n]'))) read();
        },
        onSubmitted: (_) => read(),
      ),
      Text(count, key: ValueKey('goods-deliver-codes-count-$lineId'), style: off ? wrong : null),
      for (final (i, code) in codes.indexed)
        Row(
          key: ValueKey('goods-deliver-code-$lineId-$i'),
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(code),
                  if (atCode && refused.place == i + 1)
                    Text(unitCodeRefusalText(l10n, refused), style: wrong)
                  else if (marked[(lineId: lineId, index: i)] case final problem?)
                    Text(_problemText(l10n, (lineId: lineId, index: i), problem), style: wrong),
                ],
              ),
            ),
            IconButton(
              key: ValueKey('goods-deliver-code-drop-$lineId-$i'),
              tooltip: l10n.goodsDeliverUnitCodeTakeOut(code),
              icon: const Icon(Icons.close),
              onPressed: () {
                entries.dropAt(lineId, i);
                _refused = null;
                refresh();
              },
            ),
          ],
        ),
      const FormGap(),
    ];
  }

  /// How many codes are [read] of those the quantity needs, and whether that is wrong already: too many, or a part of a unit.
  (String, bool) _countWords(AppLocalizations l10n, int read, UnitCodeNeed? need) => switch (need) {
    UnitCodesOfPart() => (l10n.goodsDeliverUnitCodesPart, true),
    UnitCodesCounted(:final count) when read > count => (
      '${l10n.goodsDeliverUnitCodesOf('$read', '$count')} · ${l10n.goodsDeliverUnitCodesTooMany(read - count)}',
      true,
    ),
    UnitCodesCounted(:final count) => (l10n.goodsDeliverUnitCodesOf('$read', '$count'), false),
    _ => (l10n.goodsUnitCodesCount(read), false),
  };

  /// The focus of the field of [lineId]: it stays there for the next code.
  FocusNode _focusOf(String lineId) => _focus.putIfAbsent(lineId, () => FocusNode(debugLabel: 'codes of $lineId'));

  /// Keeps a refusal of the server that is about these codes, so that it stands at its line, and answers it with the name of
  /// that line; null for any other refusal.
  String? refusal(AppLocalizations l10n, String? code, String? details, String Function(String lineId) labelOf) {
    if (GoodsDeliveryRefusal.fromCode(code) != GoodsDeliveryRefusal.pickRefused) return null;
    final refused = _refused = refusedUnitCode(details);
    return refused == null ? null : l10n.goodsDeliverPickAt(labelOf(refused.lineId), unitCodeRefusalText(l10n, refused));
  }
}
