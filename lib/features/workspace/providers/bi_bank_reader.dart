// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5206 — the bank figures of the analytics page, read from
// `kpi_bank_movements`: one read per workspace and months, shared by the
// three cards, turned into the page's measure and its rows. An account is
// never added to another: the figure exists for one account, and several
// accounts are shown each on its own.
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/bi_query.dart';
import '../domain/bi_result.dart';
import '../domain/kpi_bank.dart';
import 'bi_fresh_read.dart';
import 'bi_providers.dart';
import 'kpi_providers.dart';

/// #5206 — one bank figure of [k]: the sum of its one currency, unknown with no
/// account, with several currencies, or with several accounts on a server
/// that does not add them (`several_accounts`).
BiMeasure bankMeasure(
  BankMovementsKpi k,
  String moduleId, {
  bool currencyCompatible = true,
}) {
  final figure = k.single?.figure(moduleId);
  final quality = {
    ...k.quality,
    if (figure == null || !currencyCompatible) KpiQuality.unavailable,
  };
  final unknown = quality.contains(KpiQuality.unavailable);
  return BiMeasure(
    numerator: figure ?? 0,
    quality: {...quality, if (!unknown && figure == 0) KpiQuality.knownZero},
    reasons: [
      ...k.reasons,
      if (k.accounts.length > 1 && k.sums.isEmpty) 'several_accounts',
      if (!currencyCompatible) 'currency_mix',
    ],
    detail: k,
  );
}

/// #5206 — one row per account when several share one currency; accounts
/// in different currencies are named in the card's lines instead, each
/// with its own currency. Where their sum leaves out the transfers between
/// them, so does each row: the rows add up to the total.
@visibleForTesting
List<BiRow> bankRows(BankMovementsKpi k, String moduleId) {
  final currencies = {for (final a in k.accounts) a.currency};
  if (k.accounts.length < 2 || currencies.length != 1) return const [];
  return [
    for (final a in k.accounts)
      BiRow(
        key: a.account,
        label: a.account,
        current: BiMeasure(
          numerator: a.figure(moduleId, added: k.single?.ownTransfersLeftOut ?? false),
          detail: k,
        ),
      ),
  ];
}

/// The bank module [moduleId] over [period], against [compared].
Future<BiResult> biBankResult(
  Ref ref,
  String workspaceId,
  String moduleId,
  BiPeriod period,
  BiPeriod? compared,
) async {
  Future<BankMovementsKpi> watch(BiPeriod p) {
    final m = biMonths(p);
    final read = bankMovementsProvider(workspaceId, m.from, m.to);
    return biFreshRead(ref, read, read.future);
  }

  // Both watched before the first await (provider_watch_before_await).
  final now = watch(period);
  final then = compared == null ? null : watch(compared);
  final current = await now;
  final before = then == null ? null : await then;
  final currencies = {
    for (final a in current.accounts) a.currency,
    for (final a in before?.accounts ?? const <BankAccountMovements>[])
      a.currency,
  };
  final compatible = currencies.length == 1;
  return BiResult(
    period: period,
    comparedPeriod: compared,
    total: BiRow(
      key: BiRow.totalKey,
      label: null,
      current: bankMeasure(current, moduleId, currencyCompatible: compatible),
      compared: before == null
          ? null
          : bankMeasure(before, moduleId, currencyCompatible: compatible),
    ),
    groups: bankRows(current, moduleId),
    computedAt: current.computedAt,
    currency: compatible ? currencies.single : null,
  );
}
