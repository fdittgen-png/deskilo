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

/// Asks for a paper of the [invoice] whose goods went the [ways], and keeps it; [today] is the last day it can have. The
/// country is asked only when the goods went to several.
Future<bool> showGoodsProofSheet(BuildContext context, InvoiceKey invoice, List<GoodsProofWay> ways, {required DateTime today}) {
  final l10n = context.l10n;
  final issuer = TextEditingController(), reference = TextEditingController(), note = TextEditingController();
  var way = ways.length == 1 ? ways.single : null;
  GoodsProofKind? kind;
  DateTime? day;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.goodsProofAdd,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('goods-proof-save'),
      onDispose: () {
        for (final c in [issuer, reference, note]) {
          c.dispose();
        }
      },
      onSubmit: () async {
        final (to, chosen, on) = (way?.to, kind, day);
        if (to == null) return l10n.goodsProofProblemCountry;
        if (chosen == null) return l10n.goodsProofProblemNoKind;
        if (on == null) return l10n.goodsProofProblemDay;
        return _send(ref, l10n, (ref) => ref.read(goodsProofCommandsProvider).record(invoice.workspaceId, invoice.invoiceId, (
          to: to,
          kind: chosen,
          issuer: issuer.text.trim(),
          // the field is gone for a letter of the customer; a number typed before the kind was changed is not sent
          reference: chosen.fromCustomer ? '' : reference.text.trim(),
          paperOn: on,
          note: note.text.trim(),
        )));
      },
      builder: (context, refresh) => [
        Text(l10n.goodsProofKeep, key: const ValueKey('goods-proof-keep')),
        const FormGap(),
        if (ways.length > 1) ...[
          AppDropdownField<GoodsProofWay>(
            key: const ValueKey('goods-proof-country'),
            label: l10n.goodsProofCountry,
            value: way,
            items: [for (final w in ways) (w, localizedCountryName(l10n, w.to))],
            onChanged: (w) {
              way = w;
              // the goods of another country may be proved by other papers
              if (!(w?.kinds.contains(kind) ?? false)) kind = null;
              refresh();
            },
          ),
          const FormGap(),
        ],
        if (way case final chosen?) ...[
          AppDropdownField<GoodsProofKind>(
            key: const ValueKey('goods-proof-kind'),
            label: l10n.goodsProofKind,
            value: kind,
            items: [for (final k in chosen.kinds) (k, goodsProofKindLabel(l10n, k))],
            onChanged: (k) {
              kind = k;
              refresh();
            },
          ),
          const FormGap.small(),
          if (kind == GoodsProofKind.otherAccepted)
            Text(l10n.goodsProofOther, key: const ValueKey('goods-proof-other'))
          else if (chosen.kind != 'export' && !(kind?.fromCustomer ?? false))
            Text(l10n.goodsProofTwo, key: const ValueKey('goods-proof-two')),
          const FormGap(),
        ],
        AppTextField(
          key: const ValueKey('goods-proof-issuer'),
          controller: issuer,
          label: l10n.goodsProofIssuer,
          helper: l10n.goodsProofCompanyHint,
          maxLength: 200,
          counter: false,
        ),
        const FormGap(),
        if (!(kind?.fromCustomer ?? false)) ...[
          AppTextField(
            key: const ValueKey('goods-proof-reference'),
            controller: reference,
            label: l10n.goodsProofReference,
            maxLength: 100,
            counter: false,
          ),
          const FormGap(),
        ],
        AppDateField(
          key: const ValueKey('goods-proof-day'),
          label: l10n.goodsProofDay,
          value: day,
          last: today,
          isRequired: true,
          onChanged: (read) => day = read.date,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('goods-proof-note'),
          controller: note,
          label: l10n.goodsProofNote,
          helper: l10n.goodsProofCompanyHint,
          maxLines: 3,
          maxLength: 500,
        ),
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
          maxLength: 500,
        ),
      ],
    ),
  );
}
