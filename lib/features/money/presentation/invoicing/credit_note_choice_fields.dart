// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reason of a credit note and where its goods go, as fields of the sheet's
// first step. A place is chosen from the active places of the business's stock;
// places that could not be read are said, with a way to read them again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/credit_note_choices.dart';
import '../../domain/credit_note_check.dart';
import 'credit_goods_places_seam.dart';
import 'credit_note_words.dart';

/// The keys the choices' problems stand under.
const creditReasonField = 'credit-reason';
const creditNoteField = 'credit-note';
const creditPlaceField = 'credit-place';

/// The reason, chosen from the list or written in the person's own words in
/// [note]; [onChanged] rebuilds the form after a choice.
class CreditReasonFields extends StatelessWidget {
  const CreditReasonFields({
    super.key,
    required this.choices,
    required this.note,
    required this.onChanged,
    this.goods = true,
    this.services = true,
  });

  final CreditNoteChoices choices;

  /// Whether the invoice sells goods, and whether it sells anything else: the reasons offered fit what was sold.
  final bool goods;
  final bool services;
  final TextEditingController note;
  final VoidCallback onChanged;

  /// The value of the choice "other", which is no code of the server's.
  static const _other = 'other';

  /// Takes the chosen [value] into [choices].
  void _choose(String? value) {
    choices
      ..otherReason = value == _other
      ..reason = value == null ? null : CreditNoteReason.fromWire(value);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDropdownField<String>(
          key: const ValueKey('invoice-credit-reason'),
          fieldKey: creditReasonField,
          label: l.creditReasonLabel,
          hint: l.creditReasonHint,
          helper: l.creditReasonHelper,
          value: choices.otherReason ? _other : choices.reason?.wire,
          itemKey: (v) => ValueKey('invoice-credit-reason-$v'),
          items: [
            for (final r in CreditNoteReason.values)
              // what was chosen before stays in sight, whatever the lines are
              if (r.fits(goods: goods, services: services) || r == choices.reason) (r.wire, creditNoteReasonName(l, r)),
            (_other, l.creditReasonOther),
          ],
          onChanged: _choose,
        ),
        if (choices.otherReason) ...[
          const FormGap(),
          AppTextField(
            key: const ValueKey('invoice-credit-reason-note'),
            controller: note,
            fieldKey: creditNoteField,
            label: l.creditReasonNote,
            maxLength: creditNoteReasonMax,
            maxLines: 3,
          ),
        ],
      ],
    );
  }
}

/// Where the goods go: back, to another place of [workspaceId]'s stock, or
/// nowhere, because the customer keeps them.
class CreditGoodsFields extends StatelessWidget {
  const CreditGoodsFields({
    super.key,
    required this.workspaceId,
    required this.choices,
    required this.onChanged,
  });

  final String workspaceId;
  final CreditNoteChoices choices;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.creditGoodsLabel, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        AppChoiceChips<CreditGoodsTo>(
          selected: choices.goodsTo,
          // recorder-key-exempt: each choice below carries its key
          onSelected: (to) {
            choices.chosenGoods = to;
            onChanged();
          },
          choices: [
            for (final (to, label) in [
              (CreditGoodsTo.origin, l.creditGoodsOrigin),
              (CreditGoodsTo.place, l.creditGoodsPlace),
              (CreditGoodsTo.customer, l.creditGoodsCustomer),
            ])
              AppChoice(
                value: to,
                label: label,
                key: ValueKey('invoice-credit-goods-${to.name}'),
              ),
          ],
        ),
        if (choices.goodsTo == CreditGoodsTo.place) ...[
          const FormGap(),
          _PlaceField(
            workspaceId: workspaceId,
            chosen: choices.placeId,
            onChosen: (id, name) {
              choices
                ..placeId = id
                ..placeName = name;
              onChanged();
            },
          ),
        ],
      ],
    );
  }
}

/// The places goods can be put at, once they are read.
class _PlaceField extends ConsumerWidget {
  const _PlaceField({
    required this.workspaceId,
    required this.chosen,
    required this.onChosen,
  });

  final String workspaceId;
  final String? chosen;

  /// Takes the chosen place and its name as the list shows it.
  final void Function(String id, String name) onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.watch(creditGoodsPlacesProvider);
    return switch (places?.watch(ref, workspaceId)) {
      null => const SizedBox.shrink(),
      AsyncError(:final error) => ReadFailureBanner(
        key: const ValueKey('invoice-credit-places-failed'),
        error: error,
        retryKey: const ValueKey('invoice-credit-places-retry'),
        onRetry: () => places?.readAgain(ref, workspaceId),
      ),
      AsyncData(:final value) => _field(context, {
        for (final p in value) p.id: p.name,
      }),
      _ => const LinearProgressIndicator(),
    };
  }

  /// The choice among [places], each by its id and name.
  Widget _field(BuildContext context, Map<String, String> places) => AppDropdownField<String>(
    key: const ValueKey('invoice-credit-place'),
    fieldKey: creditPlaceField,
    label: context.l10n.stockPlaceEditTitle,
    hint: context.l10n.stockRequiredPlace,
    value: chosen,
    itemKey: (id) => ValueKey('invoice-credit-place-$id'),
    items: [for (final MapEntry(:key, :value) in places.entries) (key, value)],
    onChanged: (id) {
      if (id != null) onChosen(id, places[id]!);
    },
  );
}
