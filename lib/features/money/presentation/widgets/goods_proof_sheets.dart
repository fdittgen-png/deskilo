// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Records a paper that proves goods without VAT left the country, and takes one back with a reason. A refusal is said in the
// sheet, and what was typed stays.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/goods_proof.dart';
import '../../providers/goods_proof_providers.dart';
import 'goods_proof_words.dart';

/// Sends what the sheet asked for with [send] and has the pages read the proofs again; the words of a refusal, null when it was kept.
Future<String?> _send(
  WidgetRef ref,
  AppLocalizations l10n,
  Future<CommandOutcome<InvoiceGoodsProofs>> Function(WidgetRef ref) send,
) async {
  final saved = SavedTables(ref, const ['goods_proof_records']);
  switch (await send(ref)) {
    case CommandDone():
      await saved.readAgain();
      return null;
    case CommandRefused(refusal: Refusal(:final code, :final details)):
      return goodsProofProblemText(l10n, code, details);
    default:
      return causeUnknown(l10n, l10n.goodsProofProblemOther);
  }
}

/// What the form for a paper holds while it is open.
class _Draft {
  /// A form for goods that went the [ways]; a single one is chosen beforehand.
  _Draft(this.ways) : way = ways.length == 1 ? ways.single : null;

  final List<GoodsProofWay> ways;
  final issuer = TextEditingController(), reference = TextEditingController(), note = TextEditingController();
  GoodsProofWay? way;
  GoodsProofKind? kind;
  DateTime? day;

  /// Whether the paper is a letter of the customer, which has no number.
  bool get isLetter => kind?.fromCustomer ?? false;

  /// Chooses the country; a kind that does not prove goods sent there is asked again.
  void choose(GoodsProofWay? chosen) {
    way = chosen;
    if (!(chosen?.kinds.contains(kind) ?? false)) kind = null;
  }

  /// What a person still has to choose, in words; null when the paper can be sent.
  String? missing(AppLocalizations l10n) => way == null
      ? l10n.goodsProofProblemCountry
      : kind == null
      ? l10n.goodsProofProblemNoKind
      : day == null
      ? l10n.goodsProofProblemDay
      : null;

  /// The paper as it is sent. A number typed before the kind became a letter is left out, since its field is gone.
  GoodsProofEntry get entry => (
    to: way!.to,
    kind: kind!,
    issuer: issuer.text.trim(),
    reference: isLetter ? '' : reference.text.trim(),
    paperOn: day!,
    note: note.text.trim(),
  );

  /// Lets the text fields go with the sheet.
  void dispose() {
    issuer.dispose();
    reference.dispose();
    note.dispose();
  }
}

/// The country, where the goods went to several, and the kind of paper with what it means to choose it.
List<Widget> _choices(AppLocalizations l10n, _Draft draft, VoidCallback refresh) => [
  if (draft.ways.length > 1) ...[
    AppDropdownField<GoodsProofWay>(
      key: const ValueKey('goods-proof-country'),
      label: l10n.goodsProofCountry,
      value: draft.way,
      items: [for (final w in draft.ways) (w, localizedCountryName(l10n, w.to))],
      onChanged: (w) {
        draft.choose(w);
        refresh();
      },
    ),
    const FormGap(),
  ],
  if (draft.way case final way?) ...[
    AppDropdownField<GoodsProofKind>(
      key: const ValueKey('goods-proof-kind'),
      label: l10n.goodsProofKind,
      value: draft.kind,
      items: [for (final k in way.kinds) (k, goodsProofKindLabel(l10n, k))],
      onChanged: (k) {
        draft.kind = k;
        refresh();
      },
    ),
    const FormGap.small(),
    if (draft.kind == GoodsProofKind.otherAccepted)
      Text(l10n.goodsProofOther, key: const ValueKey('goods-proof-other'))
    else if (!way.isExport && !draft.isLetter)
      Text(l10n.goodsProofTwo, key: const ValueKey('goods-proof-two')),
    const FormGap(),
  ],
];

/// What the paper says: who issued it, its number, its day no later than [today], and a note.
List<Widget> _paperFields(AppLocalizations l10n, _Draft draft, DateTime today) => [
  AppTextField(
    key: const ValueKey('goods-proof-issuer'),
    controller: draft.issuer,
    label: l10n.goodsProofIssuer,
    helper: l10n.goodsProofCompanyHint,
    maxLength: GoodsProofLimits.issuer,
    counter: false,
  ),
  const FormGap(),
  if (!draft.isLetter) ...[
    AppTextField(
      key: const ValueKey('goods-proof-reference'),
      controller: draft.reference,
      label: l10n.goodsProofReference,
      maxLength: GoodsProofLimits.reference,
      counter: false,
    ),
    const FormGap(),
  ],
  AppDateField(
    key: const ValueKey('goods-proof-day'),
    label: l10n.goodsProofDay,
    value: draft.day,
    last: today,
    isRequired: true,
    onChanged: (read) => draft.day = read.date,
  ),
  const FormGap(),
  AppTextField(
    key: const ValueKey('goods-proof-note'),
    controller: draft.note,
    label: l10n.goodsProofNote,
    helper: l10n.goodsProofCompanyHint,
    maxLines: 3,
    maxLength: GoodsProofLimits.text,
  ),
];

/// Asks for a paper of the [invoice] whose goods went the [ways], and keeps it; [today] is the last day it can have.
Future<bool> showGoodsProofSheet(BuildContext context, InvoiceKey invoice, List<GoodsProofWay> ways, {required DateTime today}) {
  final l10n = context.l10n;
  final draft = _Draft(ways);
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.goodsProofAdd,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('goods-proof-save'),
      onDispose: draft.dispose,
      onSubmit: () async =>
          draft.missing(l10n) ??
          await _send(
            ref,
            l10n,
            (ref) => ref.read(goodsProofCommandsProvider).record(invoice.workspaceId, invoice.invoiceId, draft.entry),
          ),
      builder: (context, refresh) => [
        Text(l10n.goodsProofKeep, key: const ValueKey('goods-proof-keep')),
        const FormGap(),
        ..._choices(l10n, draft, refresh),
        ..._paperFields(l10n, draft, today),
      ],
    ),
  );
}

/// Asks once why the paper [proofId] of the business [workspaceId] does not count, and takes it back.
Future<bool> showGoodsProofWithdrawal(BuildContext context, String workspaceId, String proofId) {
  final l10n = context.l10n;
  final reason = TextEditingController();
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.goodsProofWithdrawTitle,
      submitLabel: l10n.goodsProofWithdraw,
      submitKey: const ValueKey('goods-proof-withdraw-save'),
      onDispose: reason.dispose,
      onSubmit: () => _send(
        ref,
        l10n,
        (ref) => ref.read(goodsProofCommandsProvider).withdraw(workspaceId, proofId, reason.text.trim()),
      ),
      builder: (context, refresh) => [
        Text(l10n.goodsProofWithdrawText),
        const FormGap(),
        AppTextField(
          key: const ValueKey('goods-proof-reason'),
          controller: reason,
          label: l10n.goodsProofReason,
          maxLines: 3,
          maxLength: GoodsProofLimits.text,
        ),
      ],
    ),
  );
}
