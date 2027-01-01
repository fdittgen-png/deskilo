// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a waiting decision asks, as a question a person can answer with yes or no: "Has Chiara Bernard paid €60.00?". It
// names who and how much from the request itself. A request that does not carry what its question names has no question
// here, and its line then says the kind of the decision, never a sentence with a gap. The words stand here, where the
// events and the workspace meet; attention_wiring.dart hands them to the lines.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/format_controller.dart';
import '../core/l10n/context_l10n.dart';
import '../core/state/keeps_shown_people.dart';
import '../core/state/settled_value.dart';
import '../features/events/domain/workspace_event.dart';
import '../features/events/presentation/event_person_name.dart';
import '../features/workspace/domain/attention.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../l10n/app_localizations.dart';

/// What the question of a decision names: [who] it is about, whether that is the reader ([mine]), the [amount] as the
/// business writes it and [what] it is for. An empty text is not known.
@visibleForTesting
typedef DecisionFacts = ({String who, bool mine, String amount, String what});

/// The question the line [item] asks, or null when it is no decision or its request does not say enough for one.
String? attentionQuestion(BuildContext context, WidgetRef ref, Attention item) {
  final about = item.about;
  if (item.action != AttentionAction.decide || about == null) return null;
  // who it is about is not known before the names have come, and a member always has one: no question with a gap
  final names = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
  if (names == null || names.isEmpty) return null;
  final format = appFormatOf(context);
  return decisionQuestion(context.l10n, EventType.fromDb(item.subject), (
    // somebody the names no longer hold is not named, and the line then says the kind of the decision
    who: names.containsKey(about.memberId) ? eventPersonName(context.l10n, names, about.memberId) : '',
    mine: ref.watch(myMemberProvider).settled?.id == about.memberId,
    amount: switch (about.amountMinor) {
      final minor? => format.moneyIn(ref.watch(currentWorkspaceProvider).settled?.currencyCode).formatMinor(minor),
      null => '',
    },
    what: about.what,
  ));
}

/// The question a waiting request of [type] asks about [facts]; null when a fact its question names is not known, and
/// for a type nobody decides.
@visibleForTesting
String? decisionQuestion(AppLocalizations l10n, EventType type, DecisionFacts facts) =>
    _aboutBusiness(l10n, type, facts) ??
    (facts.who.isEmpty ? null : _aboutMoney(l10n, type, facts) ?? _aboutPerson(l10n, type, facts.who, facts.mine ? 'yes' : 'other'));

/// The questions that name a person and an amount.
String? _aboutMoney(AppLocalizations l10n, EventType type, DecisionFacts facts) {
  final (:who, :mine, :amount, :what) = facts;
  if (amount.isEmpty) return null;
  return switch (type) {
    EventType.payment => l10n.attentionAskPayment(mine ? 'yes' : 'other', who, amount),
    EventType.serviceCharge when what.isNotEmpty => l10n.attentionAskServiceCharge(mine ? 'yes' : 'other', who, amount, what),
    EventType.expense => l10n.attentionAskExpense(who, amount),
    EventType.invoicePayment => l10n.attentionAskInvoicePayment(who, amount),
    EventType.refund => l10n.attentionAskRefund(who, amount),
    EventType.invoiceWriteoff => l10n.attentionAskInvoiceWriteoff(who, amount),
    EventType.expenseSchedule => l10n.attentionAskExpenseSchedule(who, amount),
    _ => null,
  };
}

/// The questions that name a person and no amount; [mine] picks the words for the reader's own.
String? _aboutPerson(AppLocalizations l10n, EventType type, String who, String mine) => switch (type) {
  EventType.reservation => l10n.attentionAskReservation(mine, who),
  EventType.usageRecordDelete => l10n.attentionAskUsageRecordDelete(mine, who),
  EventType.spaceReservation => l10n.attentionAskSpaceReservation(who),
  EventType.reservationDelete => l10n.attentionAskReservationDelete(who),
  EventType.quota => l10n.attentionAskQuota(who),
  EventType.roleChange => l10n.attentionAskRoleChange(who),
  EventType.memberJoin => l10n.attentionAskMemberJoin(who),
  EventType.priceNegotiation => l10n.attentionAskPriceNegotiation(who),
  EventType.usageCorrection => l10n.attentionAskUsageCorrection(who),
  EventType.paymentTermsChange => l10n.attentionAskPaymentTerms(who),
  EventType.memberStatusChange => l10n.attentionAskMemberStatus(who),
  EventType.subscriptionChange => l10n.attentionAskSubscription(who),
  EventType.invoiceIssue => l10n.attentionAskInvoiceIssue(who),
  EventType.invoiceVoid => l10n.attentionAskInvoiceVoid(who),
  EventType.sessionLateCheckIn => l10n.attentionAskLateCheckIn(who),
  EventType.sessionSubstitute => l10n.attentionAskSubstitute(who),
  EventType.memberAbsence => l10n.attentionAskAbsence(who),
  EventType.projectTime => l10n.attentionAskProjectTime(who),
  EventType.sessionRoomReservation => l10n.attentionAskRoom(who),
  _ => null,
};

/// The questions about the business itself, which name nobody.
String? _aboutBusiness(AppLocalizations l10n, EventType type, DecisionFacts facts) => switch (type) {
  EventType.matrixChange => l10n.attentionAskMatrix,
  EventType.leaseChange when facts.what.isNotEmpty => l10n.attentionAskLease(facts.what),
  EventType.expenseRepartition when facts.amount.isNotEmpty => l10n.attentionAskExpenseRepartition(facts.amount),
  EventType.commitmentVariance when facts.amount.isNotEmpty => l10n.attentionAskCommitmentVariance(facts.amount),
  _ => null,
};
