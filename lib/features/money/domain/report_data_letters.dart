// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1061 / #1048 task 3.1 — the LETTER data builders, in domain/: the
// statement, the financial agreement, the monthly payments sheet, the
// workspace report and the reminder. Pure functions of a
// `ReportStrings`, their facts and what they describe — no BuildContext,
// no WidgetRef, no Flutter. The invoice builders and the legal mentions
// they share are report_data.dart.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/i18n/rate_format.dart';
import '../../../core/time/workspace_time.dart';
import '../../events/domain/workspace_event.dart';
import '../../workspace/domain/workspace.dart';
import 'fee_band.dart';
import 'invoice_balance.dart';
import 'invoice_client_block.dart';
import 'invoice_issuer_country.dart';
import 'invoice_line_text.dart';
import 'own_price_groups.dart';
import 'period_label.dart';
import 'report_data.dart';
import 'report_data_balance.dart';
import 'report_data_bill.dart';
import 'report_facts.dart';
import 'seller_address.dart';

/// The two statutory notes of a letter of [workspace] itself, in the words of the day [on]; null has the last confirmed.
Map<String, Object?> _notesOn(ReportStrings strings, Workspace? workspace, TaxReferenceSet reference, DateTime? on) =>
    statutoryMentionData((
      workspace: workspace,
      seller: null,
      buyer: null,
      reverseCharged: false,
      counterpartyCategory: '',
      rateExemptionReasons: const [],
      frozen: null,
    ), reference: reference, asOf: on == null ? null : isoDay(on), strings: strings);

/// [legalMentionData] of a letter that is no invoice, dated [on]: its statutory notes name the law in force that day.
Map<String, Object?> letterMentionData(
  ReportStrings strings,
  Workspace? workspace, {
  required TaxReferenceSet reference,
  required DateTime? on,
  PaymentTerms? memberTerms,
}) => {
  ...legalMentionData(strings, workspace, reference: reference, memberTerms: memberTerms),
  ..._notesOn(strings, workspace, reference, on),
};

/// The statement data model (#476): the member's monthly summary as
/// report lines — subscription, overage, supplements, services,
/// packages and credits, with the balance as the total. Zero rows are
/// skipped so the document reads like the bill.
///
/// With a [bill] the services and the day packages of the month stand in rows of their own. The server takes them off
/// `credits_cents` (the function member_statement), so they are added back to what was paid: the charges less the
/// payments are then the balance, and what the document says was paid is what the member paid.
Map<String, Object?> statementReportData(
  ReportStrings strings,
  StatementFacts facts, {
  required TaxReferenceSet reference,
  BillFacts? bill,
}) {
  final StatementFacts(:statement, :workspaceName, :memberName, :periodLabel, :currencyCode, :workspace) = facts;
  final currency = documentMoneyFormat(currencyCode, locale: strings.formatLocale);
  final dates = DateFormat.yMMMd(strings.documentDateLocale);
  final printedAt = facts.printedAt;
  final servicesCents = bill?.sections.servicesTotalCents ?? 0;
  final packagesCents = bill?.sections.packagesTotalCents ?? 0;
  final chargesCents = statement.feeCents +
      statement.overageCents +
      statement.accessorySupplementCents +
      statement.levelSupplementCents +
      statement.officeSupplementCents +
      statement.deskSupplementCents +
      servicesCents +
      packagesCents;
  final paymentsCents = statement.creditsCents + servicesCents + packagesCents;
  return <String, Object?>{
    'workspace': workspaceName,
    'workspace_address': sellerAddressOf(workspace: workspace),
    'member': memberName,
    'number': '',
    'period': periodLabel,
    'issued': printedAt == null ? periodLabel : dates.format(printedAt),
    'issued_by': workspaceName,
    'replaces': '',
    // #4892 — once an invoice covers the month, what it still owes (#4851).
    ...documentTotalData(currencyCode, currency,
        monthBalanceCents(statement.balanceCents, facts.settlement).abs()),
    // #4957 -- paid and credited of every document the balance counts.
    ...invoiceBalanceData(strings, currencyCode, switch (facts.settlement) { final s? => monthBalanceOf(s), null => null }),
    'net_total': currency.formatMinor(chargesCents),
    'vat_total': currency.formatMinor(0),
    'charges': currency.formatMinor(chargesCents),
    'payments': currency.formatMinor(paymentsCents),
    'voided': false,
    'proforma': false,
    'copy': false,
    'has_vat': false,
    'lines': _statementLines(strings, facts, currency, bill, paymentsCents: paymentsCents),
    'vat': const <Map<String, Object?>>[],
    if (bill != null) ...billReportData(bill, facts, currency: currency, dates: dates),
    // #4522 -- the member's conditions: their own texts, the profile in force.
    ...letterMentionData(strings, workspace, reference: reference, on: printedAt, memberTerms: facts.memberTerms),
  };
}

/// The rows of a statement: each charge of the month, then what was paid. Each says its amount with its sign too
/// (`signed`), and whether the [bill] lists what it stands for (`listed`), so a design prints one or the other.
List<Map<String, Object?>> _statementLines(
  ReportStrings strings,
  StatementFacts facts,
  MoneyFormat currency,
  BillFacts? bill, {
  required int paymentsCents,
}) {
  final statement = facts.statement;
  Map<String, Object?> row(String label, int cents, {bool credit = false, bool listed = false}) => {
        'label': label,
        'amount': currency.formatMinor(cents),
        'negative': credit && cents > 0,
        'signed': billAmount(currency, cents, credit: credit),
        'listed': listed,
      };
  // #870 — the seller kind decides what the recurring position is
  // called; it must read the same here as on the invoice itself.
  final association = InvoiceLegal.fromJson(facts.workspace?.invoiceLegal ?? const {}).isAssociation;
  return [
    if (statement.feeCents > 0)
      row(
        subscriptionLabel(
          strings,
          statement.subscriptionPct,
          association: association,
          // #1000 — a bill's position names its month too.
          month: bill == null ? '' : monthNameOf(strings.localeName, statement.period),
        ),
        statement.feeCents,
      ),
    if (statement.overageCents > 0) row(strings.overage(statement.extraHalfDays), statement.overageCents),
    if (statement.accessorySupplementCents > 0) row(strings.accessorySupplements, statement.accessorySupplementCents),
    if (statement.levelSupplementCents > 0) row(strings.levelReservations, statement.levelSupplementCents),
    if (statement.officeSupplementCents > 0) row(strings.officeReservations, statement.officeSupplementCents),
    if (statement.deskSupplementCents > 0) row(strings.deskReservations, statement.deskSupplementCents),
    if (bill != null) ...[
      if (bill.sections.servicesTotalCents != 0)
        row(bill.words.services, bill.sections.servicesTotalCents, listed: true),
      if (bill.sections.packagesTotalCents != 0)
        row(bill.words.packages, bill.sections.packagesTotalCents, listed: true),
    ],
    if (paymentsCents != 0) row(strings.paymentsCredits, paymentsCents, credit: true, listed: bill != null),
  ];
}

/// The name a member's agreement goes by: an agreement once a deal is confirmed, a price overview before. The title on
/// the page and the name of the file are this one.
String agreementTitleOf(ReportStrings strings, AgreementFacts facts) => ownPriceGroups(strings, facts).title;

/// The FINANCIAL AGREEMENT data model (#494): the member's own prices in
/// three groups ([ownPriceGroups]), and in `lines` and `total` the prices
/// of the catalogue as a business's own design has always printed them. The
/// owner/admin SENDS it; the member reads, shares or downloads it
/// self-service.
Map<String, Object?> agreementReportData(
  ReportStrings strings,
  AgreementFacts facts, {
  required String memberName,
  required int subscriptionPct,
  required TaxReferenceSet reference,
  PaymentTerms? memberTerms,
}) {
  final workspace = facts.workspace;
  final currency = moneyFormat(requireCurrency(workspace?.currencyCode, where: 'letter'), locale: strings.formatLocale);
  final band = feeBandFor(facts.bands, subscriptionPct);
  final lines = <Map<String, Object?>>[
    if (band != null) ...[
      {
        'label': subscriptionLabel(
          strings,
          subscriptionPct,
          association: facts.association,
        ),
        'amount': currency.formatMinor(band.feeCents),
      },
      {
        'label': strings.agreementExtraHalfDay,
        'amount': currency.formatMinor(band.overageFeeCents),
      },
    ],
    for (final service in facts.services)
      {'label': service.name, 'amount': currency.formatMinor(service.priceCents)},
    for (final package in facts.packages)
      {
        'label': '${package.name} (${package.days}d)',
        'amount': currency.formatMinor(package.priceCents),
      },
    for (final level in facts.levels)
      if (level.bookableAsWhole && level.priceCents > 0)
        {
          'label': strings.supplementOf(level.name, strings.levelReservations),
          'amount': currency.formatMinor(level.priceCents),
        },
    for (final office in facts.offices)
      if (office.bookableAsWhole && office.priceCents > 0)
        {
          'label': strings.supplementOf(office.name, strings.officeReservations),
          'amount': currency.formatMinor(office.priceCents),
        },
    for (final desk in facts.desks)
      if (desk.bookableAsWhole && desk.priceCents > 0)
        {
          'label': strings.supplementOf(desk.name, strings.deskReservations),
          'amount': currency.formatMinor(desk.priceCents),
        },
    for (final accessory in facts.accessories)
      if (accessory.supplementCents > 0)
        {'label': accessory.name, 'amount': currency.formatMinor(accessory.supplementCents)},
  ];
  return <String, Object?>{
    'workspace': workspace?.name ?? '',
    'workspace_address': sellerAddressOf(workspace: workspace),
    'member': memberName,
    'subscription_pct': subscriptionPct,
    'number': '',
    'period': '',
    'issued': DateFormat.yMMMd(strings.documentDateLocale).format(facts.now),
    'issued_by': workspace?.name ?? '',
    'replaces': '',
    'total': band == null ? '' : currency.formatMinor(band.feeCents),
    'charges': '',
    'payments': '',
    'net_total': '',
    'vat_total': '',
    'voided': false,
    'proforma': false,
    'copy': false,
    'has_vat': false,
    'lines': lines,
    'vat': const <Map<String, Object?>>[],
    ...ownPriceGroups(strings, facts).data,
    ...letterMentionData(strings, workspace, reference: reference, on: facts.now, memberTerms: memberTerms),
  };
}

/// The MONTHLY PAYMENTS data model (#494): everything the member paid,
/// declared or had validated in [period] — the little balance sheet a
/// member can pull self-service.
Map<String, Object?> paymentsReportData(
  ReportStrings strings,
  PaymentsFacts facts, {
  required String period,
  required String memberName,
  required TaxReferenceSet reference,
  PaymentTerms? memberTerms,
}) {
  final workspace = facts.workspace;
  final me = facts.me;
  final currency = moneyFormat(requireCurrency(workspace?.currencyCode, where: 'letter'), locale: strings.formatLocale);
  final dateFormat = DateFormat.yMMMd(strings.documentDateLocale);
  final ledger = facts.ledger
      .where(
        (entry) => entry.period == period && entry.kind == LedgerKind.credit,
      )
      .toList();
  final pending = facts.events
      .where(
        (event) =>
            event.isPending &&
            event.subjectMemberId == me?.id &&
            (event.type == EventType.payment ||
                event.type == EventType.expense) &&
            (event.payload['period'] as String? ?? period) == period,
      )
      .toList();
  final validatedCents = ledger.fold<int>(
    0,
    (sum, entry) => sum + entry.amountCents,
  );
  final pendingCents = pending.fold<int>(
    0,
    (sum, event) =>
        sum + ((event.payload['amount_cents'] as num?)?.toInt() ?? 0),
  );
  final statement = facts.statement;
  return <String, Object?>{
    'workspace': workspace?.name ?? '',
    'workspace_address': sellerAddressOf(workspace: workspace),
    'member': memberName,
    'number': '',
    'period': period,
    'issued': dateFormat.format(facts.now),
    'issued_by': workspace?.name ?? '',
    'replaces': '',
    'total': currency.formatMinor(statement?.balanceCents ?? 0),
    'charges': '',
    'payments': currency.formatMinor(validatedCents),
    'net_total': '',
    'vat_total': '',
    'validated_total': currency.formatMinor(validatedCents),
    'pending_total': currency.formatMinor(pendingCents),
    // #955 — pending payments and pending expense submissions apart.
    'pending_payments_total': currency.formatMinor(pending
        .where((e) => e.type == EventType.payment)
        .fold<int>(0, (s, e) => s + ((e.payload['amount_cents'] as num?)?.toInt() ?? 0))),
    'pending_expenses_total': currency.formatMinor(pending
        .where((e) => e.type == EventType.expense)
        .fold<int>(0, (s, e) => s + ((e.payload['amount_cents'] as num?)?.toInt() ?? 0))),
    'voided': false,
    'proforma': false,
    'copy': false,
    'has_vat': false,
    'lines': [
      for (final entry in ledger)
        {
          'label':
              '${dateFormat.format(WorkspaceTime.dateOf(entry.occurredOn ?? entry.createdAt))} · ${entry.description.isEmpty ? strings.paymentsCredits : entry.description}',
          'amount': currency.formatMinor(entry.amountCents),
        },
      for (final event in pending)
        {
          'label':
              strings.supplementOf(
                event.payload['note'] as String? ?? strings.eventTypePayment,
                strings.paymentsPendingTag,
              ),
          'amount': currency.formatMinor(
            (event.payload['amount_cents'] as num?)?.toInt() ?? 0,
          ),
        },
    ],
    'vat': const <Map<String, Object?>>[],
    ...letterMentionData(strings, workspace, reference: reference, on: facts.now, memberTerms: memberTerms),
  };
}

/// The WORKSPACE REPORT data model (#494): everything about the space —
/// identity, floor-plan counts, availability, features, prices.
Map<String, Object?> workspaceReportData(
  ReportStrings strings,
  WorkspaceFacts facts, {
  required TaxReferenceSet reference,
}) {
  final workspace = facts.workspace;
  final currency = moneyFormat(requireCurrency(workspace?.currencyCode, where: 'letter'), locale: strings.formatLocale);
  final levels = facts.levels;
  final plans = facts.plans;
  final hours = facts.hours;
  final dayNames = DateFormat.E(strings.documentDateLocale);
  final monday = DateTime(2024); // a Monday — weekday names only.
  return <String, Object?>{
    'workspace': workspace?.name ?? '',
    'workspace_address': sellerAddressOf(workspace: workspace),
    'member': '',
    'number': '',
    'period': '',
    'issued': DateFormat.yMMMd(strings.documentDateLocale).format(facts.now),
    'issued_by': workspace?.name ?? '',
    'replaces': '',
    'total': '',
    'charges': '',
    'payments': '',
    'net_total': '',
    'vat_total': '',
    'voided': false,
    'proforma': false,
    'copy': false,
    'has_vat': false,
    'country': workspace?.countryCode ?? '',
    'currency': workspace?.currencyCode ?? '',
    'timezone': workspace?.timezone ?? '',
    'members_count': facts.membersCount,
    'levels_count': levels.length,
    'offices_count': plans.fold<int>(
      0,
      (sum, plan) => sum + plan.offices.length,
    ),
    'desks_count': plans.fold<int>(0, (sum, plan) => sum + plan.desks.length),
    'seats_count': plans.fold<int>(0, (sum, plan) => sum + plan.seats.length),
    'open_days': facts.openDays
        .map((d) => dayNames.format(monday.add(Duration(days: d - 1))))
        .join(', '),
    'work_hours':
        '${clockFromMinutes(hours.startMinutes)}–${clockFromMinutes(hours.halfBoundaryMinutes)}–${clockFromMinutes(hours.endMinutes)}',
    'features': [
      for (final label in facts.featureLabels) {'label': label},
    ],
    'lines': [
      for (final band in facts.bands)
        {
          'label': _bandLabel(strings, facts.association, band),
          'amount': currency.formatMinor(band.feeCents),
        },
      for (final service in facts.services)
        {'label': service.name, 'amount': currency.formatMinor(service.priceCents)},
    ],
    'vat': const <Map<String, Object?>>[],
    // #4522 -- the business's terms in force: the default profile's clauses
    ...letterMentionData(strings, workspace, reference: reference, on: facts.now, memberTerms: facts.terms),
  };
}

/// The reminder-letter data model (#472/#474) — the invoice basics plus
/// the level, the letter date and the days the invoice sits open.
Map<String, Object?> reminderReportData(
  ReportStrings strings,
  ReminderFacts facts,
  Invoice invoice, {
  required int level,
  required TaxReferenceSet reference,
}) {
  final currency = documentMoneyFormat(invoice.currency, locale: strings.formatLocale);
  final dateFormat = DateFormat.yMMMd(strings.documentDateLocale);
  final now = facts.now;
  final workspace = facts.workspace;
  final daysOpen = now.difference(invoice.issuedAt).inDays;
  return <String, Object?>{
    'workspace': invoice.workspaceName,
    'workspace_address': invoiceSellerAddress(strings, invoice, workspace),
    // #946 — the site the document concerns, when it is not the default
    // one, and the other sites the month's attendance stood at.
    'site_name': siteNameOf(invoice),
    'site_address': siteAddressOf(invoice),
    'usage_sites': usageSitesOf(invoice),
    'member': invoice.clientName,
    'number': invoice.number,
    'issued': dateFormat.format(invoice.issuedAt),
    ...documentTotalData(invoice.currency, currency, invoice.totalCents),
    // #4892 — a reminder asks for what is still owed, never the total alone.
    ...invoiceBalanceData(strings, invoice.currency, facts.balance),
    'reminder_level': level,
    'reminder_date': dateFormat.format(now),
    'days_open': daysOpen,
    // #3768 — the same count as a whole line with its plural.
    'days_open_text': strings.daysOpen(daysOpen),
    // #480 — a reminder cites the same statutory payment clauses.
    ...legalMentionData(
      strings,
      workspace,
      reference: reference,
      seller: invoice.sellerParty,
      buyer: invoice.buyerParty,
      // #5291 -- abroad as seen from the country the invoice was issued from.
      clientAddress: clientAddressOf(
          invoice, invoiceIssuerCountry(invoice, businessCountry: workspace?.countryCode ?? ''), strings),
      clientName: clientNameOf(invoice),
      reverseCharged: invoice.isReverseCharged,
      counterpartyCategory: invoice.counterpartyCategory,
      memberTerms: facts.memberTerms,
      // #1916 — a reminder cites the invoice's FROZEN clauses, once.
      frozen: invoice.legalClauses,
      legacy: isLegacyInvoice(invoice),
    ),
    // whatever day it is written on, it repeats the notes of its invoice
    ...statutoryMentionData((
      workspace: workspace,
      seller: invoice.sellerParty,
      buyer: invoice.buyerParty,
      reverseCharged: invoice.isReverseCharged,
      counterpartyCategory: invoice.counterpartyCategory,
      rateExemptionReasons: const [],
      frozen: invoice.legalClauses,
    ), reference: reference, asOf: notesDayOf(invoice), strings: strings),
  };
}

/// A fee band: its subscription label and the share it spans, the upper
/// share in the document's locale.
String _bandLabel(ReportStrings strings, bool association, FeeBand band) {
  final locale = strings.formatLocale;
  return '${subscriptionLabel(strings, band.toPct, association: association)}'
      ' (${band.fromPct + 1}–${ratePercentText(band.toPct, locale: locale)})';
}
