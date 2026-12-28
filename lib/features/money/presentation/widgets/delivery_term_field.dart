// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery term of a quote or an order being edited: a code of the list, each with who carries the goods how far, and
// its place. Whoever takes the term away takes its place too, so a document never says one without the other.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/delivery_term.dart';
import '../../domain/document_handover.dart';
import '../standalone/commercial_document_draft.dart';

/// Who carries the goods how far by the term [code].
String deliveryTermMeaning(AppLocalizations l10n, DeliveryTermCode code) => switch (code) {
  DeliveryTermCode.exw => l10n.handoverTermExw,
  DeliveryTermCode.fca => l10n.handoverTermFca,
  DeliveryTermCode.cpt => l10n.handoverTermCpt,
  DeliveryTermCode.cip => l10n.handoverTermCip,
  DeliveryTermCode.dap => l10n.handoverTermDap,
  DeliveryTermCode.dpu => l10n.handoverTermDpu,
  DeliveryTermCode.ddp => l10n.handoverTermDdp,
  DeliveryTermCode.fas => l10n.handoverTermFas,
  DeliveryTermCode.fob => l10n.handoverTermFob,
  DeliveryTermCode.cfr => l10n.handoverTermCfr,
  DeliveryTermCode.cif => l10n.handoverTermCif,
};

/// What to do about the part [fact] of a term that cannot be saved, in the words of its field.
String deliveryTermProblemText(AppLocalizations l10n, String fact) =>
    fact == DeliveryTerm.placeFact ? l10n.handoverTermPlaceMissing : l10n.handoverTermCodeRefused;

/// What a document being written says of a delivery term that cannot be saved.
extension DeliveryTermStops on CommercialDocumentDraft {
  /// Why [handover] cannot be saved with its term, and marks the field; null when nothing stands in the way. A code this
  /// app does not know came from a later server, which decides about it.
  String? termStops(AppLocalizations l10n, DocumentHandover handover) {
    termRefused = handover.term?.refused == DeliveryTerm.placeFact ? DeliveryTerm.placeFact : null;
    return switch (termRefused) { final fact? => deliveryTermProblemText(l10n, fact), null => null };
  }

  /// Marks the field of the part of the term that the server names in [missing]. Its words when it names nothing else.
  String? takeTermRefusal(AppLocalizations l10n, List<String> missing) {
    final fact = missing.where(DeliveryTerm.facts.contains).firstOrNull;
    termRefused = fact;
    return fact == null || missing.length > 1 ? null : deliveryTermProblemText(l10n, fact);
  }
}

/// The choice of the term and, once one is chosen, its place.
class DeliveryTermField extends StatefulWidget {
  const DeliveryTermField({super.key, required this.handover, required this.refused, required this.onChanged});

  final DocumentHandover handover;

  /// The part that stopped the last save, by the server's name for it; null for none.
  final String? refused;

  /// Takes the document's handover with another term; null locks both fields.
  final ValueChanged<DocumentHandover>? onChanged;

  @override
  State<DeliveryTermField> createState() => _DeliveryTermFieldState();
}

class _DeliveryTermFieldState extends State<DeliveryTermField> {
  late final _place = TextEditingController(text: widget.handover.term?.place);

  @override
  void didUpdateWidget(DeliveryTermField old) {
    super.didUpdateWidget(old);
    // a term read again replaces what was typed; one typed here is there already
    final place = widget.handover.term?.place ?? '';
    if (place != _place.text) _place.text = place;
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  /// Hands on the term [code] with the place typed so far; an empty code takes the term away.
  void _take(String code) => widget.onChanged?.call(
    widget.handover.withTerm(code.isEmpty ? null : DeliveryTerm(code: code, place: _place.text)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final term = widget.handover.term;
    final known = DeliveryTermCode.of(term?.code ?? '');
    final locked = widget.onChanged == null;
    final problem = switch (widget.refused) { final fact? => deliveryTermProblemText(l10n, fact), null => null };
    final ofPlace = widget.refused == DeliveryTerm.placeFact;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDropdownField<String>(
          key: const ValueKey('document-delivery-term'),
          label: l10n.handoverTermField,
          value: term?.code ?? '',
          items: [
            ('', l10n.handoverTermNone),
            for (final code in DeliveryTermCode.values) (code.wire, code.wire),
            // a code this app does not know stays a choice while the document holds it, so it is not lost
            if (term != null && known == null) (term.code, term.code),
          ],
          details: (code) => switch (DeliveryTermCode.of(code)) {
            final known? => deliveryTermMeaning(l10n, known),
            null => null,
          },
          itemKey: (code) => ValueKey('document-delivery-term-${code.isEmpty ? 'none' : code}'),
          helper: term == null
              ? l10n.handoverTermHint
              : known == null
              ? null
              : deliveryTermMeaning(l10n, known),
          error: ofPlace ? null : problem,
          onChanged: locked ? null : (code) => _take(code ?? ''),
        ),
        if (term != null) ...[
          const FormGap(),
          AppTextField(
            key: const ValueKey('document-delivery-term-place'),
            controller: _place,
            label: l10n.handoverTermPlaceField,
            error: ofPlace ? problem : null,
            maxLength: DeliveryTerm.placeLimit,
            enabled: !locked,
            onChanged: (_) => _take(term.code),
          ),
        ],
      ],
    );
  }
}
