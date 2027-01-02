// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/pay_back_providers.dart' show furtherPaymentsKnownProvider;
import '../invoice_journey.dart';
import '../invoice_status.dart';
import '../invoicing/receivables_adapter.dart';

/// #812 — whether the process view is on for this workspace.
bool invoiceJourneyOn(WidgetRef ref) => ref
    .watch(enabledFeaturesSyncProvider)
    .contains(WorkspaceFeature.invoiceJourney);

/// The journey of [invoice] from the live providers, or null while the
/// feature is off — every surface then falls back to the plain chips.
InvoiceJourney? watchInvoiceJourney(
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceMatch? match,
  required ({int count, DateTime last})? reminder,
  String replacedByNumber = '',
}) =>
    _journey(ref, invoice,
        watch: true,
        match: match,
        reminder: reminder,
        replacedByNumber: replacedByNumber);

/// The same, read once — for callbacks that open a sheet.
InvoiceJourney? readInvoiceJourney(
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceMatch? match,
  required ({int count, DateTime last})? reminder,
  String replacedByNumber = '',
}) =>
    _journey(ref, invoice,
        watch: false,
        match: match,
        reminder: reminder,
        replacedByNumber: replacedByNumber);

InvoiceJourney? _journey(
  WidgetRef ref,
  Invoice invoice, {
  required bool watch,
  required InvoiceMatch? match,
  required ({int count, DateTime last})? reminder,
  required String replacedByNumber,
}) {
  final features = watch
      ? ref.watch(enabledFeaturesSyncProvider)
      : ref.read(enabledFeaturesSyncProvider);
  if (!features.contains(WorkspaceFeature.invoiceJourney)) return null;
  final rules = watch
      ? ref.watch(dunningRulesProvider).value
      : ref.read(dunningRulesProvider).value;
  final now =
      (watch ? ref.watch(clockProvider) : ref.read(clockProvider)).now();
  final dayOf = (watch
          ? ref.watch(invoicingBusinessProvider)
          : ref.read(invoicingBusinessProvider))
      .dayOf;
  final events = watch
      ? ref.watch(eventsProvider).value
      : ref.read(eventsProvider).value;
  // #4892 — the archive the invoice's credit notes are read from.
  final invoices = watch
      ? ref.watch(shownInvoicesProvider).settled
      : ref.read(shownInvoicesProvider).settled;
  final matches = watch
      ? ref.watch(invoiceMatchesProvider).settled
      : ref.read(invoiceMatchesProvider).settled;
  final withoutLogin = watch
      ? ref.watch(_membersWithoutLoginProvider)
      : ref.read(_membersWithoutLoginProvider);
  // #3742 — no journey on the default rules: none until the business's own
  // are read.
  if (rules == null) return null;
  return InvoiceJourney.of(
    invoice: invoice,
    match: match,
    reminder: reminderOnDay(reminder, dayOf),
    rules: rules,
    at: (now: now, today: dayOf(now)),
    facts: withCredits(
      journeyFactsOf(
        invoice,
        match,
        events ?? const [],
        memberHasLogin: !withoutLogin.contains(invoice.memberId),
        partWaiting: ref.watch(furtherPaymentsKnownProvider).contains(invoice.id),
      ),
      // empty-ok: until the archive is read, no credit note is known
      invoices ?? const [],
      // empty-ok: until they are read, nothing was paid back on a credit note
      matches ?? const {},
    ),
    replacedByNumber: replacedByNumber,
  );
}

/// The members without a login, customers included: nobody can wait for them
/// to confirm a payment. One who is not read counts as having a login.
final _membersWithoutLoginProvider = Provider.autoDispose<Set<String>>((ref) {
  // null until the members are read: the customer is then named as before
  final members = ref.watch(workspaceMembersProvider).value;
  return {
    if (members != null)
      for (final m in members.withJoined)
        if (m.isManaged) m.id,
  };
});

/// The next move, in the reader's language and from the reader's side:
/// an issuer reads what the member does and what they do themselves; a
/// member reads "your move" when it is theirs.
String invoiceMoveText(
  BuildContext context,
  InvoiceJourney journey, {
  required Invoice invoice,
  required InvoiceMatch? match,
  required bool issuer,
}) {
  final l10n = context.l10n;
  final currency = appFormatOf(context).moneyIn(invoice.currency);
  final dateFormat = appFormatOf(context).dates(DateShape.date);
  // #910 — the client, company included when there is no person.
  final name = invoice.clientName;
  final owed = currency.formatMinor(journey.remainingCents);
  final due = dateFormat.format(journey.dueOn);
  final declared = currency.formatMinor(journey.facts.declaredCents);
  final recorded = currency.formatMinor(journey.facts.recordedForMemberCents);
  final registered = currency.formatMinor(journey.facts.registeredCents);
  final refund = currency.formatMinor(-invoice.totalCents);
  return switch (journey.move) {
    InvoiceMove.memberPays => _memberPaysText(context, journey, name: name, owed: owed, due: due, issuer: issuer),
    InvoiceMove.memberPaysRemainder => issuer
        ? (l10n.journeyIssuerMemberPaysRemainder(name, owed))
        : (l10n.journeyMemberPaysRemainder(owed)),
    InvoiceMove.adminConfirmsPayment => issuer
        ? (l10n.journeyIssuerAdminConfirms(name, declared))
        : (l10n.journeyMemberDeclared(declared)),
    InvoiceMove.memberConfirmsPayment => issuer
        ? (l10n.journeyIssuerMemberConfirms(name, recorded))
        : (l10n.journeyMemberConfirms(recorded)),
    InvoiceMove.validatorsConfirmPayment => l10n.journeyValidatorsPayment(recorded),
    InvoiceMove.issuerMatchesPayment => issuer
        ? (l10n.journeyIssuerMatches(registered))
        : (l10n.journeyMemberRegistered(registered)),
    InvoiceMove.validatorsDecideMatch => issuer
        ? (l10n.journeyValidatorsMatch)
        : (l10n.journeyMemberValidators),
    InvoiceMove.validatorsDecideWriteoff => issuer
        ? (l10n.journeyValidatorsWriteoff)
        : (l10n.journeyMemberWriteoff),
    InvoiceMove.issuerRefunds => issuer
        ? (l10n.journeyIssuerRefunds(name, refund))
        : (l10n.journeyMemberRefund(refund)),
    InvoiceMove.issuerReplaces => issuer
        ? (l10n.journeyIssuerReplaces)
        : (l10n.journeyMemberReplaces),
    InvoiceMove.none => _closedText(l10n, journey, match, dateFormat),
  };
}

String _closedText(
  AppLocalizations l10n,
  InvoiceJourney journey,
  InvoiceMatch? match,
  DateFormat dateFormat,
) {
  if (journey.settled) {
    return l10n.journeyClosedSettled;
  }
  final on = match == null ? '' : dateFormat.format(match.matchedAt);
  return switch (journey.lifecycle) {
    InvoiceLifecycle.paid =>
      l10n.journeyClosedPaid(on),
    InvoiceLifecycle.remainderCancelled => l10n.journeyClosedRemainder(
          match?.writeoffAt == null ? on : dateFormat.format(match!.writeoffAt!),
        ),
    InvoiceLifecycle.refunded =>
      l10n.journeyClosedRefunded(on),
    InvoiceLifecycle.settledWithCredit => l10n.journeyClosedWithCredit,
    InvoiceLifecycle.credited => l10n.journeyClosedCredited,
    InvoiceLifecycle.takenOffInvoice => l10n.journeyClosedTakenOff,
    _ => l10n.journeyClosedReplaced(journey.replacedByNumber),
  };
}

/// The move as one line: an icon for WHO moves, the sentence, error tone
/// when the member is late, primary tone when it is the reader's own
/// move.
class InvoiceMoveLine extends StatelessWidget {
  const InvoiceMoveLine({
    super.key,
    required this.journey,
    required this.invoice,
    required this.match,
    required this.issuer,
  });

  final InvoiceJourney journey;
  final Invoice invoice;
  final InvoiceMatch? match;

  /// Whether the reader issues invoices (their side of the sentence).
  final bool issuer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = switch (journey.move.who) {
      InvoiceMover.issuer => issuer,
      InvoiceMover.member => !issuer,
      _ => false,
    };
    final color = journey.overdue
        ? scheme.error
        : mine
            ? scheme.primary
            : scheme.onSurfaceVariant;
    final icon = switch (journey.move.who) {
      InvoiceMover.member => Icons.person_outline,
      InvoiceMover.issuer => Icons.admin_panel_settings_outlined,
      InvoiceMover.validators => Icons.how_to_vote_outlined,
      InvoiceMover.nobody => Icons.check_circle_outline,
    };
    return Row(
      key: const ValueKey('invoice-move-line'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            invoiceMoveText(
              context,
              journey,
              invoice: invoice,
              match: match,
              issuer: issuer,
            ),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: color,
                  fontWeight: mine || journey.overdue ? FontWeight.w600 : null,
                ),
          ),
        ),
      ],
    );
  }
}

/// #3587 — what the payment events say about each invoice, read once for a
/// whole list (the invoicing home): the journey's facts and the customer's
/// own declaration. It lives beside the journey, which already reads the
/// event feed.
final invoiceEventFactsProvider =
    Provider.autoDispose<InvoiceEventFacts Function(Invoice, InvoiceMatch?)>(
      (ref) {
        final events = ref.watch(eventsProvider).value ?? const []; // empty-ok: a failed read is the source `declarations`, whose figures and actions the invoicing screens withhold
        final withoutLogin = ref.watch(_membersWithoutLoginProvider);
        final further = ref.watch(furtherPaymentsKnownProvider);
        return (invoice, match) => (
          journey: journeyFactsOf(
            invoice,
            match,
            events,
            memberHasLogin: !withoutLogin.contains(invoice.memberId),
            partWaiting: further.contains(invoice.id),
          ),
          declaration: declarationOf(invoice, events),
        );
      },
    );

/// #3587 — what a decision on a customer's declared payment left it as,
/// read back once the decision landed.
enum DeclaredPaymentDecided {
  /// Approved: the payment is confirmed and may be matched.
  approved,

  /// This person's vote is recorded; the payment waits for other approvers.
  waitsForOthers,

  /// Declined, or no longer readable.
  ended,
}

/// #3587 — the decision on a customer's declared payment (Confirm / Not
/// received), handed to the invoicing screens through the journey that
/// already reads the event feed. It answers what the decision left the
/// payment as; a refusal throws the server's own error, after reading the
/// feed again so the page shows the true state, not a stale Confirm.
final declaredPaymentDecisionProvider =
    Provider<
      Future<DeclaredPaymentDecided> Function(
        WidgetRef ref,
        String eventId, {
        required bool accept,
      })
    >(
      (_) =>
          (ref, eventId, {required accept}) async {
            try {
              final read = await decideEventAndRead(
                ref,
                eventId,
                accept: accept,
              );
              if (read.approved) return DeclaredPaymentDecided.approved;
              if (read.pending) return DeclaredPaymentDecided.waitsForOthers;
              return DeclaredPaymentDecided.ended;
            } on Object {
              ref.invalidate(eventsProvider);
              rethrow;
            }
          },
    );

/// The line of an unpaid invoice: days late, due today, or its due day in
/// [due]; said to the business ([issuer]) or to the customer.
String _memberPaysText(
  BuildContext context,
  InvoiceJourney journey, {
  required String name,
  required String owed,
  required String due,
  required bool issuer,
}) {
  final l10n = context.l10n;
  final late = -journey.daysToTerm;
  if (journey.overdue) {
    return issuer
        ? l10n.journeyIssuerMemberPaysOverdue(name, owed, late)
        : l10n.journeyMemberPaysOverdue(owed, late);
  }
  if (journey.dueToday) {
    return issuer ? l10n.journeyIssuerMemberPaysToday(name, owed) : l10n.journeyMemberPaysToday(owed);
  }
  return issuer ? l10n.journeyIssuerMemberPays(name, owed, due) : l10n.journeyMemberPays(owed, due);
}
