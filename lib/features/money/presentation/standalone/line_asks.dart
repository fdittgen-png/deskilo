// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an unfinished quote or order still asks for: the parts the server named as missing, each said at its field, the
// first one named beside the actions, and the way to it.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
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
];

/// What to do about a part of a line that was left out, in the words of its field; null for a fact that is never left
/// out.
String? _askWords(AppLocalizations l, StandaloneLineFact fact) => switch (fact) {
  StandaloneLineFact.description => l.lineAskText,
  StandaloneLineFact.item => l.lineAskItem,
  StandaloneLineFact.variant => l.lineAskVariant,
  StandaloneLineFact.quantity => l.lineAskQuantity,
  StandaloneLineFact.unitPrice => l.lineAskPrice,
  StandaloneLineFact.unit => l.lineAskUnit,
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
    _ => false,
  };

  /// The words under the field of [fact] while the server named it missing and it is still empty; null otherwise.
  String? ask(AppLocalizations l, StandaloneLineFact fact) =>
      asking.parts.contains(fact) && _open(fact) ? _askWords(l, fact) : null;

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
      final line = place <= stored.length
          ? lines.where((l) => l.lineId != null && l.lineId == stored[place - 1].lineId).firstOrNull
          : lines.elementAtOrNull(place - 1);
      if (line != null) line.asking.parts = {...line.asking.parts, part.fact};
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
}

/// The button beside a document's message that leads to the first part it still asks for; nothing when there is none.
class LeadToMissing extends StatelessWidget {
  const LeadToMissing({super.key, required this.draft, required this.keyPrefix});

  final CommercialDocumentDraft draft;
  final String keyPrefix;

  /// Brings the line into view and puts the cursor in its field, where the field is typed in.
  Future<void> _lead() async {
    final first = draft.firstAsk;
    if (first == null) return;
    final line = draft.lines[first.index];
    if (line.asking.place.currentContext case final place?) await Scrollable.ensureVisible(place);
    line.asking.nodes[first.fact]?.requestFocus();
  }

  @override
  Widget build(BuildContext context) => draft.firstAsk == null
      ? const SizedBox.shrink()
      : Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: ValueKey('$keyPrefix-show-missing'),
            onPressed: _lead,
            child: Text(context.l10n.draftShowMissing),
          ),
        );
}
