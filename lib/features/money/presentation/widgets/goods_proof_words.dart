// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for the papers that prove goods without VAT left the country: kinds, gaps, days and refusals.
import 'package:flutter/widgets.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/goods_proof.dart';

/// The name of a kind of paper; one this version does not know says that a newer one does.
String goodsProofKindLabel(AppLocalizations l10n, GoodsProofKind? kind) => switch (kind) {
  GoodsProofKind.transport => l10n.goodsProofKindTransport,
  GoodsProofKind.carrierInvoice => l10n.goodsProofKindCarrierInvoice,
  GoodsProofKind.insurance => l10n.goodsProofKindInsurance,
  GoodsProofKind.payment => l10n.goodsProofKindPayment,
  GoodsProofKind.authority => l10n.goodsProofKindAuthority,
  GoodsProofKind.warehouse => l10n.goodsProofKindWarehouse,
  GoodsProofKind.customerStatement => l10n.goodsProofKindStatement,
  GoodsProofKind.arrivalConfirmation => l10n.goodsProofKindArrival,
  GoodsProofKind.exitCertificate => l10n.goodsProofKindExit,
  GoodsProofKind.otherAccepted => l10n.goodsProofKindOther,
  null => l10n.goodsProofKindUnknown,
};

/// What still lacks, as a sentence; a gap this version does not know says that a newer one shows it.
String goodsProofGapText(AppLocalizations l10n, GoodsProofGap? gap) => switch (gap) {
  GoodsProofGap.twoPapers => l10n.goodsProofGapTwo,
  GoodsProofGap.secondPaper => l10n.goodsProofGapSecond,
  GoodsProofGap.customerStatement => l10n.goodsProofGapStatement,
  GoodsProofGap.exitCertificate => l10n.goodsProofGapExit,
  null => l10n.goodsProofGapUnknown,
};

/// The [day] shown for papers that lack: the last one for them when it is [due], else the day of the delivery. Null without a day.
String? goodsProofDayText(BuildContext context, DateTime? day, {required bool due}) {
  if (day == null) return null;
  final said = appFormatOf(context).dates(DateShape.date).format(day);
  return due ? context.l10n.goodsProofBy(said) : context.l10n.goodsProofDelivered(said);
}

/// Why a paper was not recorded or not taken back, from the [code] and the [detail] the server names.
String goodsProofProblemText(AppLocalizations l10n, String? code, String? detail) => switch ((code, detail)) {
  (DkCode.dkq25, 'way') => l10n.goodsProofProblemWay,
  (DkCode.dkq25, 'kind') => l10n.goodsProofProblemKind,
  (DkCode.dkq25, 'issuer') => l10n.goodsProofProblemIssuer,
  (DkCode.dkq25, 'reference') => l10n.goodsProofProblemReference,
  (DkCode.dkq25, 'day') => l10n.goodsProofProblemDay,
  (DkCode.dkq25, 'note') => l10n.goodsProofProblemNote,
  (DkCode.dkq25, 'reason') => l10n.goodsProofProblemReason,
  (DkCode.dkq25, 'closed') => l10n.goodsProofProblemClosed,
  (DkCode.dkq25, 'unknown') => l10n.goodsProofProblemUnknown,
  (DkCode.dkq25, 'append_only') => l10n.goodsProofProblemKept,
  (DkCode.dkn01, _) => l10n.goodsProofProblemRight,
  _ => causeUnknown(l10n, l10n.goodsProofProblemOther),
};
