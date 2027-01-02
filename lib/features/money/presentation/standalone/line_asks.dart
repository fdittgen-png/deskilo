// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an unfinished quote or order still asks for: the parts the server named as missing, each said at its field, the
// first one named beside the actions, and the way to it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/country_field.dart' show CountryList, isKnownOrEmptyCountry;
import '../../../../l10n/app_localizations.dart';
import '../../domain/standalone_invoice.dart';
import '../../domain/standalone_missing.dart';
import 'document_composer.dart';
import 'standalone_line_form.dart';

export '../../domain/standalone_missing.dart' show StandaloneLineFact;

/// What one line's form keeps of the parts asked for: which they are, where the line stands on the page and the cursor
/// of the fields a person types in, so that a message can lead there.
class LineAsking {
  /// The parts the server named as missing; each is said at its field while it is empty.
  Set<StandaloneLineFact> parts = const {};
  final place = GlobalKey();
  final nodes = {
    for (final fact in const [StandaloneLineFact.description, StandaloneLineFact.quantity, StandaloneLineFact.unitPrice])
      fact: FocusNode(),
  };

  /// Lets go of the cursors with the line.
  void dispose() {
    for (final node in nodes.values) {
      node.dispose();
    }
  }
}

/// The parts of a line a draft may leave out, in the order their fields stand.
const _parts = [
  StandaloneLineFact.description,
  StandaloneLineFact.item,
  StandaloneLineFact.variant,
  StandaloneLineFact.quantity,
  StandaloneLineFact.unitPrice,
  StandaloneLineFact.unit,
  ...placeAsks,
];

/// What may be asked about the place of a building.
const placeAsks = [StandaloneLineFact.placeCountry, StandaloneLineFact.placeVat, StandaloneLineFact.placeVatBuyer];

/// The parts whose fields stand under the row of the line, where they show only while it is open.
const _inside = {
  StandaloneLineFact.item,
  StandaloneLineFact.variant,
  ...placeAsks,
};

/// What to do about a part of a line that was left out, in the words of its field; null for a fact that is never left
/// out.
String? _askWords(AppLocalizations l, StandaloneLineFact fact) => switch (fact) {
  StandaloneLineFact.description => l.lineAskText,
  StandaloneLineFact.item => l.lineAskItem,
  StandaloneLineFact.variant => l.lineAskVariant,
  StandaloneLineFact.quantity => l.lineAskQuantity,
  StandaloneLineFact.unitPrice => l.lineAskPrice,
  StandaloneLineFact.unit => l.lineAskUnit,
  StandaloneLineFact.placeCountry => l.buildingPlaceUnknown,
  StandaloneLineFact.placeVat => l.buildingPlaceAskOwes,
  StandaloneLineFact.placeVatBuyer => l.buildingPlaceAskBuyer,
  _ => null,
};

/// What one line still asks for.
extension LineAsks on StandaloneLineForm {
  /// Whether [fact] is still empty: a part filled in since is no longer asked for.
  bool _open(StandaloneLineFact fact) => switch (fact) {
    StandaloneLineFact.description => description.text.trim().isEmpty,
    StandaloneLineFact.item => itemId == null,
    StandaloneLineFact.variant => variantId == null,
    StandaloneLineFact.quantity => quantityField.text.trim().isEmpty,
    StandaloneLineFact.unitPrice => price.text.trim().isEmpty,
    StandaloneLineFact.unit => (goodsUnit?.code ?? unit).isEmpty,
    StandaloneLineFact.placeCountry => onProperty && placeCountry != null && !isKnownOrEmptyCountry(placeCountry!, list: CountryList.postal),
    StandaloneLineFact.placeVat => onProperty && placeCountry != null && !placeVatReviewed,
    // the customer is asked about, not the line: it stands until the place changes or the draft is checked again
    StandaloneLineFact.placeVatBuyer => onProperty && placeCountry != null && placeVatReviewed,
    _ => false,
  };

  /// Whether the quantity holds a text that is none.
  bool get _quantityUnread =>
      quantityField.text.trim().isNotEmpty && exactQuantityFromInput(quantityField.text, grouping: false).value == null;

  /// The words under the field of [fact] while the server named it missing and it is still empty, or while the quantity
  /// typed is none; null otherwise.
  String? ask(AppLocalizations l, StandaloneLineFact fact) => fact == StandaloneLineFact.quantity && _quantityUnread
      ? l.invoiceCreditNoteQuantityInvalid
      : asking.parts.contains(fact) && _open(fact)
      ? _askWords(l, fact)
      : null;

  /// Whether a part is asked for whose field stands in the opened part of the line.
  bool get _asksInside => _inside.any((fact) => asking.parts.contains(fact) && _open(fact));

  /// The first part this line still asks for, in the order of its fields.
  StandaloneLineFact? get firstAsk => _parts.where((fact) => asking.parts.contains(fact) && _open(fact)).firstOrNull;
}

/// What a whole document still asks for.
extension DocumentAsks on CommercialDocumentDraft {
  /// Gives each line the parts the server named in [missing]. The places there follow the [stored] lines, which stand
  /// in the order of their numbers: a line is found by its identity, and by its place only while nothing was read.
  void takeMissing(List<String> missing, List<StandaloneLine> stored) {
    for (final line in lines) {
      line.asking.parts = const {};
    }
    for (final key in missing) {
      final part = standaloneLineMissing(key);
      final place = int.tryParse(part?.position ?? '');
      if (part == null || place == null || place < 1) continue;
      if (stored.elementAtOrNull(place - 1)?.charge case final charge?) {
        charges.rows.where((row) => row.charge.group == charge.group).firstOrNull?.asked = true;
        continue;
      }
      final line = place <= stored.length
          ? lines.where((l) => l.lineId != null && l.lineId == stored[place - 1].lineId).firstOrNull
          : lines.elementAtOrNull(place - 1);
      if (line != null) line.asking.parts = {...line.asking.parts, part.fact};
    }
    // a line somebody closed opens again when a part inside is asked for
    for (final line in lines.where((l) => l.more.value == false && l._asksInside)) {
      line.more.value = null;
    }
  }

  /// The first part still asked for: the place of its line on the page, from 0, and the part.
  ({int index, StandaloneLineFact fact})? get firstAsk {
    for (final (i, line) in lines.indexed) {
      if (line.firstAsk case final fact?) return (index: i, fact: fact);
    }
    return null;
  }

  /// The first part asked for as a sentence built by [words] from the line's place and what to do; null when there is
  /// none.
  String? askSaid(AppLocalizations l, String Function(String line, String what) words) => switch (firstAsk) {
    final first? => words('${first.index + 1}', _askWords(l, first.fact)!),
    null => null,
  };

  /// Brings the first part asked for into view, opening its line where the field stands inside, and puts the cursor in
  /// the field, where it is typed in; nothing when there is none.
  Future<void> leadToMissing() async {
    final first = firstAsk;
    if (first == null) return;
    final line = lines[first.index];
    if (_inside.contains(first.fact) && line.more.value != true) {
      line.more.value = true;
      await WidgetsBinding.instance.endOfFrame;
    }
    if (line.asking.place.currentContext case final place? when place.mounted) await Scrollable.ensureVisible(place);
    line.asking.nodes[first.fact]?.requestFocus();
  }

  /// Leads to the first part asked for once the page that is being built stands: how an editor opens at that field.
  void leadToMissingOnceBuilt() => WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(leadToMissing()));
}

/// The first part of a line that [missing], the server's names, asks for, as a sentence built by [words] from the
/// line's place and what to do: what a page says where the draft is only shown. Null when no line lacks a part that a
/// person fills in at its field.
String? missingSaid(AppLocalizations l, List<String> missing, String Function(String line, String what) words) {
  ({int line, int part})? first;
  for (final key in missing) {
    final named = standaloneLineMissing(key);
    final line = int.tryParse(named?.position ?? '');
    final part = named == null ? -1 : _parts.indexOf(named.fact);
    if (line == null || part < 0) continue;
    if (first == null || line < first.line || (line == first.line && part < first.part)) first = (line: line, part: part);
  }
  return first == null ? null : words('${first.line}', _askWords(l, _parts[first.part])!);
}

/// The button on a document's own page, under the sentence of what is missing, that opens the editor at that field.
class MissingWay extends StatelessWidget {
  const MissingWay({super.key, required this.address, required this.keyPrefix});

  /// The editor's address, with the wish to open at what is missing.
  final String address;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(
      key: ValueKey('$keyPrefix-show-missing'),
      onPressed: () => context.go(address),
      child: Text(context.l10n.draftShowMissing),
    ),
  );
}

/// The button beside a document's message that leads to the first part it still asks for; nothing when there is none.
class LeadToMissing extends StatelessWidget {
  const LeadToMissing({super.key, required this.draft, required this.keyPrefix});

  final CommercialDocumentDraft draft;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => draft.firstAsk == null
      ? const SizedBox.shrink()
      : Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: ValueKey('$keyPrefix-show-missing'),
            onPressed: draft.leadToMissing,
            child: Text(context.l10n.draftShowMissing),
          ),
        );
}
