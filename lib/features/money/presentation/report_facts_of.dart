// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1061 slice two — the ONLY place the document facts are read from the
// providers. Each gatherer is the `ref.read` prelude its builder used to
// carry, moved out unchanged, so the builder is a pure function.
//
// #3680 — a document is never built on a read that did not answer: a
// gatherer takes `requireValue`, which throws while a read runs or after it
// failed, so the action that prints says it failed instead of printing an
// agreement without its prices or a payment list without its payments.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/work_hours.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/providers/event_providers.dart';
import '../../plan/domain/desk.dart';
import '../../plan/domain/floor_plan.dart';
import '../../plan/domain/office.dart';
import '../../plan/providers/accessory_providers.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../workspace/presentation/feature_names.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/bill_sections.dart';
import '../domain/invoice_balance.dart';
import '../domain/invoice_print_people.dart';
import '../domain/package.dart';
import '../domain/payment_term_profile.dart';
import '../domain/report_data_bill.dart';
import '../domain/report_data_sample.dart';
import '../domain/report_facts.dart';
import '../domain/seller_address.dart';
import '../domain/statement.dart';
import '../providers/money_providers.dart';
import '../providers/payment_term_profile_providers.dart';
import 'bill_words.dart';
import 'document_policies.dart';

AgreementFacts agreementFactsOf(WidgetRef ref) {
  final levels = ref.read(levelsProvider).requireValue;
  return AgreementFacts(
    now: ref.read(clockProvider).now(),
    workspace: ref.read(currentWorkspaceProvider).value,
    bands: ref.read(feeBandsProvider).requireValue,
    services: ref.read(servicesProvider).requireValue,
    packages: (ref.read(packagesProvider).value?.where((p) => p.active) ??
            const <Package>[])
        .toList(),
    levels: levels,
    offices: [
      for (final level in levels)
        ...(ref.read(floorPlanProvider(level.id)).value?.offices ??
            const <Office>[]),
    ],
    // #638 — DESKS are priced (0059), billed (`desk_supplement_cents`)
    // and shown on the bill as "Desk reservations": the agreement
    // disclosed every other scale but this one, so a member could be
    // charged a price their own agreement never named.
    desks: [
      for (final level in levels)
        ...(ref.read(floorPlanProvider(level.id)).value?.desks ??
            const <Desk>[]),
    ],
    accessories: ref.read(accessoriesProvider()).requireValue,
    association: ref.read(sellerIsAssociationProvider),
  );
}

PaymentsFacts paymentsFactsOf(WidgetRef ref, String period) => PaymentsFacts(
      now: ref.read(clockProvider).now(),
      workspace: ref.read(currentWorkspaceProvider).value,
      me: ref.read(myMemberProvider).value,
      ledger: ref.read(myLedgerProvider).requireValue,
      events: ref.read(eventsProvider).requireValue,
      statement: ref.read(myStatementProvider(period)).value,
    );

WorkspaceFacts workspaceFactsOf(WidgetRef ref, AppLocalizations l10n) {
  final levels = ref.read(levelsProvider).requireValue;
  return WorkspaceFacts(
    now: ref.read(clockProvider).now(),
    workspace: ref.read(currentWorkspaceProvider).value,
    association: ref.read(sellerIsAssociationProvider),
    levels: levels,
    plans: [
      for (final level in levels) ref.read(floorPlanProvider(level.id)).value,
    ].whereType<FloorPlan>().toList(),
    featureLabels: [
      for (final feature in ref.read(enabledFeaturesSyncProvider))
        featureName(l10n, feature),
    ],
    membersCount: ref.read(workspaceMembersProvider).requireValue.length,
    bands: ref.read(feeBandsProvider).requireValue,
    services: ref.read(servicesProvider).requireValue,
    openDays: ref.read(openWeekdaysProvider).requireValue,
    hours: WorkHours.current,
  );
}

/// #3680 — the agreement's facts READ, for an action that prints it: each
/// read is awaited (an auto-disposed read is not left half-loaded between a
/// warm-up and the build), and a failed one fails the action.
Future<AgreementFacts> readAgreementFacts(WidgetRef ref) async {
  final levels = await ref.read(levelsProvider.future);
  final plans = [
    for (final level in levels) await ref.read(floorPlanProvider(level.id).future),
  ];
  return AgreementFacts(
    now: ref.read(clockProvider).now(),
    workspace: ref.read(currentWorkspaceProvider).value,
    bands: await ref.read(feeBandsProvider.future),
    services: await ref.read(servicesProvider.future),
    packages: [
      for (final p in await ref.read(packagesProvider.future))
        if (p.active) p,
    ],
    levels: levels,
    offices: [for (final plan in plans) ...plan.offices],
    desks: [for (final plan in plans) ...plan.desks],
    accessories: await ref.read(accessoriesProvider().future),
    association: ref.read(sellerIsAssociationProvider),
  );
}

/// #3680 — the payments letter's facts READ, as [readAgreementFacts].
Future<PaymentsFacts> readPaymentsFacts(WidgetRef ref, String period) async =>
    PaymentsFacts(
      now: ref.read(clockProvider).now(),
      workspace: ref.read(currentWorkspaceProvider).value,
      me: ref.read(myMemberProvider).value,
      ledger: await ref.read(myLedgerProvider.future),
      events: await ref.read(eventsProvider.future),
      statement: await ref.read(myStatementProvider(period).future),
    );

/// What the member's bill of [statement] lists beside its figures, READ as [readAgreementFacts]: [nowPeriod] is the
/// month a payment made now belongs to.
Future<BillFacts> readBillFacts(
  WidgetRef ref,
  AppLocalizations l10n,
  Statement statement, {
  required String memberId,
  required String nowPeriod,
}) async =>
    _billFacts(ref, l10n, statement, buildBillSections(
      period: statement.period,
      memberId: memberId,
      ledger: await ref.read(myLedgerProvider.future),
      pendingEvents: await ref.read(eventsProvider.future),
      nowPeriod: nowPeriod,
    ));

/// [readBillFacts] from what is already read, for a preview; null while the account or the events are not.
BillFacts? billFactsOf(
  WidgetRef ref,
  AppLocalizations l10n,
  Statement statement, {
  required String memberId,
  required String nowPeriod,
}) {
  final ledger = ref.read(myLedgerProvider).value;
  final events = ref.read(eventsProvider).value;
  if (ledger == null || events == null) return null;
  return _billFacts(ref, l10n, statement, buildBillSections(
    period: statement.period, memberId: memberId, ledger: ledger, pendingEvents: events, nowPeriod: nowPeriod,
  ));
}

/// The [sections] the screen shows with their words and the business's calendar.
BillFacts _billFacts(WidgetRef ref, AppLocalizations l10n, Statement statement, BillSections sections) => BillFacts(
      sections: sections,
      words: billWordsOf(l10n, statement),
      timezone: ref.read(currentWorkspaceProvider).value?.timezone,
    );

/// #3680 — the workspace document's facts READ, as [readAgreementFacts].
Future<WorkspaceFacts> readWorkspaceFacts(
  WidgetRef ref,
  AppLocalizations l10n,
) async {
  final levels = await ref.read(levelsProvider.future);
  // #4522 -- the profiles every print awaits first: the report states the business's terms in force
  await readDocumentPolicies(ref);
  return WorkspaceFacts(
    now: ref.read(clockProvider).now(),
    workspace: ref.read(currentWorkspaceProvider).value,
    association: ref.read(sellerIsAssociationProvider),
    levels: levels,
    plans: [
      for (final level in levels)
        await ref.read(floorPlanProvider(level.id).future),
    ],
    featureLabels: [
      for (final feature in ref.read(enabledFeaturesSyncProvider))
        featureName(l10n, feature),
    ],
    membersCount: (await ref.read(workspaceMembersProvider.future)).length,
    bands: await ref.read(feeBandsProvider.future),
    services: await ref.read(servicesProvider.future),
    openDays: await ref.read(openWeekdaysProvider.future),
    hours: WorkHours.current,
    // no member: the business's default profile, when the business has profiles
    terms: memberTermsFor(ref, ''),
  );
}

ReminderFacts reminderFactsOf(WidgetRef ref, Invoice invoice) => ReminderFacts(
      now: ref.read(clockProvider).now(),
      workspace: ref.read(currentWorkspaceProvider).value,
      memberTerms: memberTermsFor(ref, invoice.memberId),
      balance: invoiceBalanceFor(ref, invoice),
    );

/// #4892 — what [invoice] still owes, as its documents print it: less its
/// standing match and the credit notes of the archive as read.
InvoiceBalance invoiceBalanceFor(WidgetRef ref, Invoice invoice) =>
    invoiceBalanceOf(
      invoice,
      ref.read(invoiceMatchesProvider).settled?[invoice.id],
      all: ref.read(invoicesProvider).requireValue,
      matches: ref.read(invoiceMatchesProvider).settled ?? const {}, // empty-ok: no match read, nothing paid back
    );

/// The setup guide's sample invoice: the current workspace, [seller] laid
/// over its stored identity, its line taxed as an issued one would be.
SampleInvoiceFacts sampleInvoiceFactsOf(WidgetRef ref, {SellerDraft? seller}) {
  final workspace = ref.read(currentWorkspaceProvider).value;
  return SampleInvoiceFacts(
    now: ref.read(clockProvider).now(),
    workspace: workspace,
    seller: seller,
    vatPercent: sampleVatPercentOf(
      seller?.vatRegime ?? workspace?.vatRegime ?? '',
      ref.read(vatRatesProvider).requireValue,
    ),
  );
}

/// #881 — the member's own payment conditions, from the members list
/// already loaded; null when they inherit the workspace's.
/// #1916 — the member's stated customer capacity (wire), null when not
/// stated or unknown here.
String? memberCapacityFor(WidgetRef ref, String memberId) => ref
    .read(workspaceMembersProvider)
    .value
    ?.withJoined
    .where((m) => m.id == memberId)
    .firstOrNull
    ?.customerCapacity;

///
/// #4522 -- with the payment-term profile in force (their own, else the business's default), from the profiles every print
/// awaited first (`readDocumentPolicies`): a document not yet issued prints its clauses as an issued one will.
/// #4715 -- a document that names its own profile ([profileId], a quote's) prints that one in place of the member's.
PaymentTerms? memberTermsFor(WidgetRef ref, String memberId, {String? profileId}) {
  final member = ref.read(workspaceMembersProvider).value?.withJoined.where((m) => m.id == memberId).firstOrNull;
  final texts = member?.paymentTerms;
  final profiles = ref.read(documentPaymentTermProfilesProvider).value;
  final named = profiles?.where((p) => p.id == profileId).firstOrNull;
  final profile = named ?? (profiles == null ? null : profileInForce(profiles, member?.paymentTermProfileId));
  if (profile == null) return texts;
  final terms = profile.clauseTerms(ref.read(currentWorkspaceProvider).value?.currencyCode ?? '');
  return texts?.withProfile(terms) ?? PaymentTerms.ofProfile(terms);
}

/// The issuer's stated name and whether the customer is a member, as [invoice]
/// prints them, from the people every print awaited first
/// (`readDocumentPolicies`). A person the reader may not see is not named.
InvoicePrintPeople invoicePrintPeopleOf(WidgetRef ref, Invoice invoice) {
  final members = ref.read(workspaceMembersProvider).value;
  if (members == null) return const InvoicePrintPeople(); // unread: nobody is named
  final issuer = members.where((m) => m.id == invoice.issuerMemberId).firstOrNull;
  return InvoicePrintPeople(
    issuedBy: ref.read(memberProfilesReadAsSentProvider).value?[issuer?.userId]?.identity.personName ?? '',
    // the members of the business leave out its customers, who are billed only
    customerIsMember: members.withJoined.any((m) => m.id == invoice.memberId),
  );
}

/// #4166 — the business's name, currency and letterhead ([sellerLetterhead])
/// as a quote prints them: read here, with the other document facts.
({String name, String currency, Map<String, Object?> letterhead}) quoteLetterheadOf(
  WidgetRef ref,
) {
  final workspace = ref.read(currentWorkspaceProvider).value;
  return (
    name: workspace?.name ?? '',
    currency: workspace?.currencyCode ?? '',
    letterhead: sellerLetterhead(workspace),
  );
}
