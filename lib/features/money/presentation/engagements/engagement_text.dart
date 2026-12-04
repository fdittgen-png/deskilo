// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 (F4) -- the words of the engagement screens that more than one of them
// says: a state, what was ordered, where it came from, a refusal, an amount and a
// date. Pure over the localizations: the screens only place them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/service_fulfilment.dart';
import '../standalone/line_unit_text.dart';

/// The state a person reads.
String engagementStateLabel(AppLocalizations l10n, FulfilmentState state) =>
    switch (state) {
      FulfilmentState.ordered => l10n.engagementStateOrdered,
      FulfilmentState.started => l10n.engagementStateStarted,
      FulfilmentState.done => l10n.engagementStateDone,
      FulfilmentState.cancelled => l10n.engagementStateCancelled,
    };

/// The label of the step that takes an engagement to [to].
String engagementStepLabel(AppLocalizations l10n, FulfilmentState to) =>
    switch (to) {
      FulfilmentState.started => l10n.engagementStart,
      FulfilmentState.done => l10n.engagementFinish,
      FulfilmentState.cancelled => l10n.engagementCancel,
      FulfilmentState.ordered => l10n.engagementStateOrdered,
    };

/// The state on its tint: what waits is told apart from what is under way, done or given up.
StatusChip engagementStateChip(AppLocalizations l10n, FulfilmentState state, {Key? key}) => StatusChip(
  key: key,
  label: engagementStateLabel(l10n, state),
  tone: switch (state) {
    FulfilmentState.ordered => StatusTone.info,
    FulfilmentState.started => StatusTone.warn,
    FulfilmentState.done => StatusTone.ok,
    FulfilmentState.cancelled => StatusTone.neutral,
  },
);

/// How much was ordered, in the reader's number format and the unit by its name: "1,5 h" to a French reader.
String engagementQuantity(BuildContext context, FulfilmentScope scope) {
  final unit = scope.unit.isEmpty ? null : lineUnitName(context.l10n, code: scope.unit);
  final exact = ExactQuantity.tryParse(scope.quantity).value;
  // a quantity that is no plain decimal is shown as it was stored, never dropped
  if (exact == null) return [scope.quantity, ?unit].where((p) => p.isNotEmpty).join(' ');
  return appFormatOf(context).quantity(exact, unit: unit);
}

/// What was ordered: "3 session · Coaching".
String engagementScopeLine(BuildContext context, FulfilmentScope scope) => [
  engagementQuantity(context, scope),
  scope.description,
].where((p) => p.isNotEmpty).join(' · ');

/// Where the engagement came from.
String engagementSourceLine(AppLocalizations l10n, ServiceFulfilment e) {
  final quote = e.quote;
  if (e.source.origin == CommercialSourceKind.quote && quote != null) {
    return l10n.engagementFromQuote(quote.reference ?? '');
  }
  if (e.source.origin == CommercialSourceKind.invoice && e.invoices.isNotEmpty) {
    return l10n.engagementFromInvoice(e.invoices.first.number);
  }
  return l10n.engagementDirect;
}

/// What to say for a refusal of the server; nothing was written.
String engagementRefusalText(AppLocalizations l10n, FulfilmentRefusal refusal) =>
    switch (refusal.kind) {
      FulfilmentRefusalKind.stale => l10n.engagementRefusedStale,
      FulfilmentRefusalKind.state => l10n.engagementRefusedState,
      FulfilmentRefusalKind.requestReused => l10n.engagementRefusedReused,
      FulfilmentRefusalKind.incomplete => l10n.engagementRefusedIncomplete,
      FulfilmentRefusalKind.unknown => l10n.engagementRefusedUnknown,
      FulfilmentRefusalKind.featureOff => l10n.engagementRefusedOff,
      FulfilmentRefusalKind.notAllowed => l10n.engagementRefusedDenied,
    };

/// An amount in its own currency, in the reader's format.
String engagementAmount(BuildContext context, int cents, String currency) =>
    personalFormatOf(context).moneyNamed(currency).formatMinor(cents);

/// A day, in the reader's own locale and the business's clock.
String engagementDate(BuildContext context, DateTime d) => appFormatOf(context).date(d);
