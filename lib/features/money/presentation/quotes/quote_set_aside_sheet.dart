// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that sets an accepted quote aside: its reason, what stands in the way with the page that leads there, and the
// question before an unfinished invoice goes with it.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_quote.dart';
import '../../providers/customer_quote_providers.dart';
import '../screens/money_view_data.dart';
import 'quote_text.dart';

/// The one field of the form.
const _reason = 'reason';

/// Asks why the accepted quote [quoteId] is set aside and sets it aside. When something made from it stands in the way, the
/// form says so and its button leads there; deliveries stand on the quote's own page, where [showDeliveries] goes to them.
Future<void> showQuoteSetAside(
  BuildContext context, {
  required String workspaceId,
  required String quoteId,
  required VoidCallback showDeliveries,
}) async {
  final l10n = context.l10n;
  final router = GoRouter.of(context);
  final reason = FormControllers();
  QuoteRefusal? refused;
  VoidCallback? leave;
  await showScopedFormSheet(context, (ref) {
    /// Sends the reason; [dropDrafts] once the person said that the unfinished invoice goes too.
    Future<String?> send({bool dropDrafts = false}) async {
      final outcome = await ref
          .read(customerQuoteCommandProvider)
          .setAside(workspaceId, quoteId, reason: reason.values[_reason]!, dropDrafts: dropDrafts);
      // also after a refusal: what stands in the way may be new to the page
      ref
        ..invalidate(customerQuotesProvider(workspaceId))
        ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: quoteId)));
      refused = switch (outcome) {
        CommandRefused(refusal: Refusal(cause: final QuoteRefusal refusal)) => refusal,
        _ => null,
      };
      if (!dropDrafts && refused?.kept == QuoteKeptBy.draft && ref.context.mounted) {
        if (await askAboutUnfinishedInvoice(ref.context)) return send(dropDrafts: true);
      }
      return switch (outcome) {
        CommandDone() => null,
        _ => switch (refused) {
          final refusal? => quoteRefusalText(l10n, refusal),
          null => l10n.quoteUnreached,
        },
      };
    }

    return AppFormSheet(
      title: l10n.quoteSetAsideAction,
      submitLabel: l10n.quoteSetAsideAction,
      submitKey: const ValueKey('quote-set-aside-submit'),
      onDispose: reason.dispose,
      validate: () => _reasonErrors(l10n, reason.values[_reason]!),
      refusedFields: () => refused?.missing.contains(_reason) ?? false
          ? {_reason: l10n.quoteSetAsideReasonNeeded}
          : const {},
      onSubmit: send,
      remedy: () {
        final way = _wayTo(l10n, refused, servicesOn: MoneyViewData.gates(ref).serviceFulfilmentOn);
        if (way == null) return null;
        return (
          label: way.label,
          key: const ValueKey('quote-set-aside-way'),
          run: () async {
            final address = way.address;
            leave = address == null ? showDeliveries : () => router.go(address);
            Navigator.of(ref.context).pop(false);
            return null;
          },
        );
      },
      builder: (context, refresh) => [
        Text(l10n.quoteSetAsideIntro, key: const ValueKey('quote-set-aside-intro')),
        const FormGap(),
        AppTextField(
          key: const ValueKey('quote-set-aside-reason'),
          controller: reason[_reason],
          fieldKey: _reason,
          label: l10n.quoteSetAsideReason,
          maxLength: TextLimits.quoteSetAsideReason,
        ),
      ],
    );
  });
  if (context.mounted) leave?.call();
}

/// What is wrong with the reason, checked as the server does: 1 to 500 characters.
FieldErrors _reasonErrors(AppLocalizations l10n, String reason) =>
    reason.isEmpty || reason.runes.length > TextLimits.quoteSetAsideReason
    ? {_reason: l10n.quoteSetAsideReasonNeeded}
    : const {};

/// Where to look at what [refused] names: the words of its button and the address of the page, null for the quote's own.
/// None where there is no page to open: the order of the linked business is that business's, and an unfinished invoice goes
/// with the quote.
({String label, String? address})? _wayTo(AppLocalizations l10n, QuoteRefusal? refused, {required bool servicesOn}) =>
    switch ((refused?.kept, refused?.keptId)) {
      (QuoteKeptBy.order, final id?) => (label: l10n.quoteOpenOrder, address: Routes.moneyOrder(id)),
      (QuoteKeptBy.invoice, final id?) => (label: l10n.quoteConvertOpenInvoice, address: Routes.invoice(id)),
      (QuoteKeptBy.deposit, final id?) => (label: l10n.quoteKeptOpenDeposit, address: Routes.invoice(id)),
      (QuoteKeptBy.service, final id?) when servicesOn => (
        label: l10n.quoteKeptOpenService,
        address: Routes.moneyEngagement(id),
      ),
      (QuoteKeptBy.delivery, _) => (label: l10n.quoteKeptShowDeliveries, address: null),
      _ => null,
    };

/// Whether the unfinished invoice of the quote goes with it; no when the question is closed without an answer.
Future<bool> askAboutUnfinishedInvoice(BuildContext context) async {
  final l10n = context.l10n;
  final agreed = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(l10n.quoteSetAsideDraftTitle),
      content: Text(l10n.quoteSetAsideDraftBody, key: const ValueKey('quote-set-aside-draft')),
      actions: [
        TextButton(
          key: const ValueKey('quote-set-aside-draft-no'),
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(l10n.quoteSetAsideDraftKeep),
        ),
        FilledButton(
          key: const ValueKey('quote-set-aside-draft-yes'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.quoteSetAsideDraftDelete),
        ),
      ],
    ),
  );
  return agreed ?? false;
}
