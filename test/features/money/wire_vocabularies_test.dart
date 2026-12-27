// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- each swept wire vocabulary decodes a value from the future to its
// named unknown, and the screen says the neutral wording for it.
import 'dart:convert';

import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/demo/data/deployment_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/l10n/number_journal_labels.dart';
import 'package:deskilo/core/settings/setting_group.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/directory/domain/message_event_kind.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/events/domain/event_payload_from_json.dart';
import 'package:deskilo/features/mcp/domain/mcp_setup_change.dart';
import 'package:deskilo/features/mcp/presentation/mcp_setup_change_text.dart';
import 'package:deskilo/features/money/application/issue_month_readiness.dart';
import 'package:deskilo/features/money/data/supabase_service_fulfilment_repository.dart';
import 'package:deskilo/features/money/domain/account_activity.dart';
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/invoice_missing.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo/features/money/domain/payment_intent.dart';
import 'package:deskilo/features/money/domain/payment_provider.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/reminder_evidence.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_placeholder.dart';
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/domain/standalone_missing.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/presentation/engagements/engagement_text.dart';
import 'package:deskilo/features/money/presentation/invoice_status.dart';
import 'package:deskilo/features/money/presentation/report_kind_labels.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/presentation/till_text.dart';
import 'package:deskilo/features/money/presentation/widgets/accounting_export_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_provider_section.dart';
import 'package:deskilo/features/money/presentation/widgets/finance_claim_state.dart';
import 'package:deskilo/features/money/presentation/widgets/host_activity.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_missing_sales_tax.dart';
import 'package:deskilo/features/money/presentation/widgets/online_payment_status_card.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_labels.dart';
import 'package:deskilo/features/money/presentation/widgets/reminder_evidence_list.dart';
import 'package:deskilo/features/money/presentation/widgets/report_field_picker.dart';
import 'package:deskilo/features/profile/domain/rights_request.dart';
import 'package:deskilo/features/profile/presentation/widgets/erasure_preview_view.dart';
import 'package:deskilo/features/workspace/domain/deployment.dart';
import 'package:deskilo/features/workspace/domain/kpi_sales.dart';
import 'package:deskilo/features/workspace/domain/workspace_data_report_values.dart';
import 'package:deskilo/features/workspace/domain/workspace_document.dart';
import 'package:deskilo/features/workspace/domain/workspace_readiness.dart';
import 'package:deskilo/features/workspace/presentation/screens/documents_screen.dart';
import 'package:deskilo/features/workspace/presentation/settings_labels.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_readiness_card.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/test_clock.dart';

final _en = lookupAppLocalizations(const Locale('en'));

Invoice _invoice() => Invoice(
  id: 'inv-1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-1',
  issuedAt: kTestNow,
  title: '2026-07',
  lines: const [],
  totalCents: 25000,
  currency: 'EUR',
  memberName: 'Flo',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
);

void main() {
  group('bank-match resolution', () {
    test('every known name reads back; a value from the future is unknown', () {
      for (final r in MatchResolution.sendable) {
        expect(MatchResolution.fromWire(r.wire), r);
      }
      expect(MatchResolution.fromWire('over_split_future'), MatchResolution.unknown);
      expect(MatchResolution.fromWire(null), MatchResolution.unknown);
      expect(MatchResolution.sendable, isNot(contains(MatchResolution.unknown)));
    });

    test('#4959 -- a match of an unknown resolution awaits verification: never paid, never an invented remainder', () {
      final match = InvoiceMatch(
        invoiceId: 'inv-1',
        paidCents: 3000,
        resolution: 'over_split_future',
        matchedAt: kTestNow,
      );
      expect(match.settles, MatchResolution.unknown);
      final lifecycle = invoiceLifecycleOf(_invoice(), match);
      expect(lifecycle, InvoiceLifecycle.unverified);
      expect(invoiceLifecycleLabel(_en, lifecycle), _en.invoiceStatusUnverified);
      final balance = invoiceBalanceOf(_invoice(), match);
      expect(balance.remainingUnknown, isTrue);
      expect(balance.remainingCents, 0, reason: 'nothing is collected or reminded until it is verified');
      // a supported resolution, read again, is what it always was
      final known = InvoiceMatch(invoiceId: 'inv-1', paidCents: 3000, resolution: 'under_accepted', matchedAt: kTestNow);
      expect(invoiceLifecycleOf(_invoice(), known), InvoiceLifecycle.partiallyPaid);
      expect(invoiceBalanceOf(_invoice(), known).remainingUnknown, isFalse);
    });
  });

  group('payment match status', () {
    test('every known name reads back; a value from the future is unknown', () {
      expect(MatchStatus.fromWire('pending'), MatchStatus.pending);
      expect(MatchStatus.fromWire('confirmed'), MatchStatus.confirmed);
      expect(MatchStatus.fromWire('disputed_future'), MatchStatus.unknown);
      expect(MatchStatus.fromWire(''), MatchStatus.unknown);
      expect(MatchStatus.fromWire(null), MatchStatus.unknown);
    });

    InvoiceMatch match(String status) =>
        InvoiceMatch(invoiceId: 'inv-1', paidCents: 25000, resolution: 'exact', status: status, matchedAt: kTestNow);

    test('only a confirmed match closes the invoice for the wizard', () {
      expect(openInvoicesOf([_invoice()], {'inv-1': match('confirmed')}), isEmpty);
      expect(openInvoicesOf([_invoice()], {'inv-1': match('pending')}), hasLength(1));
    });

    test('a match of an unknown status is not read as waiting, and does not close the invoice', () {
      final m = match('disputed_future');
      expect(m.standing, MatchStatus.unknown);
      expect(m.pending, isFalse);
      expect(openInvoicesOf([_invoice()], {'inv-1': m}), hasLength(1));
    });
  });

  group('document kind (number series)', () {
    test('every known name reads back; a value from the future is unknown', () {
      for (final j in NumberJournal.offered) {
        expect(NumberJournal.fromWire(j.wire), j);
      }
      expect(NumberJournal.fromWire('delivery_note_future'), NumberJournal.unknown);
      expect(NumberJournal.fromWire(null), NumberJournal.unknown);
      expect(NumberSequence.journals, ['invoice', 'credit_note', 'vat_declaration', 'member', 'payment', 'quote', 'order', 'purchase_order']);
    });

    test('a series of an unknown kind is named neutrally, on the screen and in a proposal', () {
      const series = NumberSequence(journal: 'delivery_note_future');
      expect(series.kind, NumberJournal.unknown);
      expect(numberJournalLabel(_en, series.kind), _en.numberSequenceJournalUnknown);
      final text = McpSetupChangeText(_en, AppFormat.fallback);
      final subject = text.subject({'kind': 'number_sequence', 'journal': 'delivery_note_future'});
      expect(subject, _en.numberSequenceJournalUnknown);
      expect(subject, isNot(_en.featureInvoicing));
      expect(text.subject({'kind': 'number_sequence', 'journal': 'credit_note'}), _en.numberSequenceJournalCreditNote);
    });
  });

  group('assistant setup proposal (kind and fields)', () {
    final text = McpSetupChangeText(_en, AppFormat.fallback);
    String change(String field, Object? from, Object? to) => text.change({
          'kind': 'number_sequence',
          'changes': [
            {'field': field, 'from': from, 'to': to},
          ],
        })!;

    test('every kind and field reads back; one from the future is said nothing about or shown as itself', () {
      for (final k in McpSetupKind.values) {
        if (k == McpSetupKind.unknown) continue;
        expect(McpSetupKind.fromWire(k.wire), k);
      }
      for (final f in McpSetupField.values) {
        if (f == McpSetupField.other) continue;
        expect(McpSetupField.fromWire(f.wire), f);
      }
      expect(text.subject({'kind': 'parking_rules_future'}), isNull);
      expect(text.change({'kind': 'parking_rules_future'}), isNull);
      expect(change('colour_future', 'a', 'b'), _en.mcpConfirmFieldChange('colour_future', 'a', 'b'));
    });

    test('a series field is worded as the series screen words it', () {
      expect(change('digits', 4, 5), _en.mcpConfirmFieldChange(_en.numberSequenceDigits, '4', '5'));
      expect(change('date_part', 'year', 'year_month'),
          _en.mcpConfirmFieldChange(
            _en.numberSequenceDatePart,
            _en.numberSequenceDateYear,
            _en.numberSequenceDateYearMonth,
          ));
      expect(change('date_part', 'decade_future', 'none'),
          _en.mcpConfirmFieldChange(
            _en.numberSequenceDatePart,
            _en.numberSequenceDateNone,
            _en.numberSequenceDateNone,
          ));
      expect(change('reset', 'never', 'monthly'),
          _en.mcpConfirmFieldChange(
            _en.numberSequenceReset,
            _en.numberSequenceResetNever,
            _en.numberSequenceResetMonthly,
          ));
      expect(change('address', '', 'Rue 1'), _en.mcpConfirmFieldChange(_en.workspaceAddressLabel, '—', 'Rue 1'));
      expect(change('prefix', '', 'F-'),
          _en.mcpConfirmFieldChange(_en.numberSequencePrefix, _en.numberSequenceDateNone, 'F-'));
    });
  });

  group('commercial source kind (subject of a line or an engagement)', () {
    ServiceFulfilment engagement(String kind) => ServiceFulfilment.fromJson({
      'fulfilment_id': 'f',
      'subject_id': 's',
      'state': 'ordered',
      'revision': 1,
      'source': {'kind': kind, 'id': 'src-1', 'line_id': 'l'},
      'scope': const {'description': 'x', 'quantity': '1', 'unit': ''},
      'history': const <Object?>[],
      'invoices': const <Object?>[],
    });

    test('every known name reads back; a value from the future is unknown', () {
      const stored = {
        CommercialSourceKind.quote: 'quote',
        CommercialSourceKind.commitment: 'commitment',
        CommercialSourceKind.invoice: 'invoice',
        CommercialSourceKind.direct: 'direct',
      };
      for (final MapEntry(:key, :value) in stored.entries) {
        expect(key.wire, value);
        expect(CommercialSourceKind.fromWire(value), key);
      }
      expect(CommercialSourceKind.fromWire('order_future'), CommercialSourceKind.unknown);
      expect(CommercialSourceKind.fromWire(null), CommercialSourceKind.unknown);
      expect(CommercialSourceKind.fromWire(''), CommercialSourceKind.unknown);
    });

    test('a line names only a quote, a commitment or an invoice as its source; '
        'only an invoice makes it a correction', () {
      for (final k in CommercialSourceKind.values) {
        final ref = CommercialSourceRef(kind: k.wire, id: 'x');
        expect(ref.origin, k);
        expect(ref.known, CommercialSourceKind.lineSources.contains(k), reason: k.name);
      }
      expect(const CommercialSourceRef(kind: 'direct', id: 'x').known, isFalse);
      expect(const CommercialSourceRef(kind: 'order_future', id: 'x').known, isFalse);
      expect(const CommercialSourceRef(kind: 'order_future', id: 'x').toJson()['kind'], 'order_future',
          reason: 'a kind this app does not know is kept as written');
    });

    test('an engagement from a kind this app does not know is never said to come from a quote or an invoice', () {
      expect(engagement('quote').source.origin, CommercialSourceKind.quote);
      expect(engagement('direct').source.origin, CommercialSourceKind.direct);
      final future = engagement('order_future');
      expect(future.source.origin, CommercialSourceKind.unknown);
      expect(future.source.kind, 'order_future');
      expect(engagementSourceLine(_en, future), _en.engagementDirect);
    });

    test('the data layer alone writes the stored name of the source kind', () async {
      final bodies = <String, Map<String, dynamic>>{};
      final client = SupabaseClient(
        'https://source.example',
        'sb_publishable_source',
        httpClient: MockClient((request) async {
          bodies[request.url.pathSegments.last] = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('null', 200, request: request, headers: {'content-type': 'application/json'});
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final found = await SupabaseServiceFulfilmentRepository(client).ofLine(
        'ws-1',
        kind: CommercialSourceKind.invoice,
        id: 'inv-1',
        lineId: 'l-1',
      );
      expect(found, isNull);
      expect(bodies['service_fulfilment_of_line_v1']?['p_kind'], 'invoice');
    });
  });

  group('report placeholder (a saved template\'s field names)', () {
    test('every field reads back from its stored name; a name the registry does not have is none of them', () {
      for (final p in ReportPlaceholder.values) {
        expect(ReportPlaceholder.of(p.key), p);
      }
      expect(InvoicePdfTemplate.placeholders.toSet(), hasLength(ReportPlaceholder.values.length));
      expect(ReportPlaceholder.of('signature_future'), isNull);
      expect(ReportPlaceholder.of('text.greeting'), isNull);
    });

    test('a name from another build is grouped under the legal mentions, reads as itself and inserts as a token', () {
      expect(reportFieldGroup('signature_future'), ReportFieldGroup.legal);
      expect(reportFieldMeaning('signature_future', _en), 'signature_future');
      expect(reportFieldMarkup('signature_future'), '{{ signature_future }}');
      expect(InvoicePdfTemplate.placeholderDefaults.containsKey('signature_future'), isFalse);
    });

    test('an absent flag is false, an absent loop empty, any other field empty text', () {
      final defaults = InvoicePdfTemplate.placeholderDefaults;
      expect(defaults['proforma'], isFalse);
      expect(defaults['receipt_tenders'], isEmpty);
      expect(defaults['status_members'], isEmpty);
      expect(defaults['status_members'], isA<List<Object?>>());
      for (final p in ReportPlaceholder.values) {
        expect(reportFieldMeaning(p.key, _en), isNot(p.key), reason: '${p.key} has a meaning');
        expect(reportFieldMarkup(p.key).startsWith('{% for'), p.fill == ReportPlaceholderFill.list, reason: p.key);
      }
    });
  });

  group('account activity status', () {
    test('every known name reads back; a value from the future is unknown '
        'and the row says no status word', () {
      for (final s in ActivityStatus.values) {
        if (s == ActivityStatus.unknown) continue;
        expect(ActivityStatus.fromWire(s.wire), s);
        expect(activityStatusText(_en, s), isNotEmpty);
      }
      final row = AccountActivity.fromJson({
        'id': 'a-1',
        'workspace_id': 'ws-1',
        'workspace_name': 'Test Space',
        'occurred_at': kTestNow.toIso8601String(),
        'currency': 'EUR',
        'status': 'escrowed_future',
      });
      expect(row.state, ActivityStatus.unknown);
      expect(activityStatusText(_en, row.state), isEmpty);
    });

    test('the account screen and a provider row say the same words', () {
      expect(activityStatusText(_en, ActivityStatus.issued), _en.accountInvoiceIssued);
      expect(activityStatusText(_en, ActivityStatus.awaitingMatch), _en.accountPaymentAwaitingMatch);
    });
  });

  group('online payment attempt status', () {
    PaymentIntent attempt(String id, String status) => PaymentIntent(
      id: id,
      memberId: 'member-1',
      provider: 'stripe',
      orderId: 'cs_test_$id',
      reference: 'PAY-2026-$id',
      period: kTestPeriod,
      amountCents: 1600,
      status: status,
      createdAt: kTestNow,
    );

    test('every known name reads back; a value from the future is unknown, '
        'awaits no review and is not listed as pending or failed', () {
      for (final s in PaymentIntentStatus.values) {
        if (s == PaymentIntentStatus.unknown) continue;
        expect(PaymentIntentStatus.fromWire(s.wire), s);
      }
      final future = attempt('9', 'disputed_future');
      expect(future.state, PaymentIntentStatus.unknown);
      expect(future.awaitsReview, isFalse);
      expect(
        OnlinePaymentStatusCard.shown([future, attempt('1', 'created')], kTestPeriod)
            .map((i) => i.id),
        ['1'],
      );
    });
  });

  group('payment claim state', () {
    test('every known name reads back; a value from the future is unknown '
        'and no word is said about it', () {
      for (final s in PaymentClaimState.values) {
        if (s == PaymentClaimState.unknown) continue;
        expect(PaymentClaimState.fromWire(s.wire), s);
      }
      expect(PaymentClaimState.fromWire('paused_future'), PaymentClaimState.unknown);
      expect(claimEndedText(_en, PaymentClaimState.unknown), isNull);
      expect(claimEndedText(_en, null), isNull);
      expect(claimEndedText(_en, PaymentClaimState.expired), _en.financesPaymentExpired);
    });
  });

  group('report document', () {
    test('every registered kind is a known document, each document but the '
        'reminder and unknown is registered once', () {
      final kinds = reportKinds(reminderLevels: 2);
      for (final kind in kinds) {
        expect(kind.document, isNot(ReportDocument.unknown), reason: kind.id);
      }
      expect(kinds.where((k) => k.isReminder).map((k) => k.document).toSet(),
          {ReportDocument.reminder});
      for (final d in ReportDocument.values) {
        if (d == ReportDocument.reminder || d == ReportDocument.unknown) continue;
        expect(kinds.where((k) => k.id == d.id), hasLength(1), reason: d.name);
      }
    });

    test('an id from the future is unknown and the editor names it by its id',
        () {
      const kind = ReportKind(id: 'packing_slip', slot: ReportDocSlot('packing_slip'));
      expect(kind.document, ReportDocument.unknown);
      expect(reportKindLabel(_en, kind), 'packing_slip');
    });
  });

  group('missing invoice essential', () {
    test('every known key reads back with its own words; a key from the '
        'future is unknown, shown as itself and kept on its side', () {
      for (final m in InvoiceMissing.values) {
        if (m == InvoiceMissing.unknown) continue;
        expect(InvoiceMissing.fromWire(m.wire), m);
        expect(invoiceMissingLabel(_en, m.wire), isNot(m.wire), reason: m.wire);
      }
      expect(InvoiceMissing.fromWire('seller_eori_future'), InvoiceMissing.unknown);
      expect(invoiceMissingLabel(_en, 'seller_eori_future'), 'seller_eori_future');
      expect(isBusinessEssential('seller_eori_future'), isTrue);
      expect(isBusinessEssential('buyer_eori_future'), isFalse);
      expect(isBusinessEssential(InvoiceMissing.exemptionReason.wire), isTrue);
    });
  });

  group('standalone missing fact (what a draft lacks)', () {
    test('every known fact reads back and is worded, never shown as its key', () {
      for (final f in StandaloneLineFact.values) {
        if (f == StandaloneLineFact.unknown) continue;
        expect(StandaloneLineFact.fromWire(f.wire), f);
        expect(standaloneMissingList(_en, ['line_2_${f.wire}']),
            isNot(_en.standaloneInvoiceMissingLine('2', f.wire)), reason: f.wire);
      }
      for (final f in StandaloneDraftFact.values) {
        if (f == StandaloneDraftFact.unknown) continue;
        expect(StandaloneDraftFact.fromWire(f.wire), f);
        expect(standaloneMissingList(_en, [f.wire]), isNot(f.wire), reason: f.wire);
      }
      expect(standaloneMissingList(_en, ['line_2_unit_price']),
          _en.standaloneInvoiceMissingLine('2', _en.standaloneFieldPrice));
    });

    test('a key from the future is unknown and shown as itself; an invoice essential keeps its words', () {
      expect(standaloneLineMissing('line_3_colour_future'),
          (position: '3', fact: StandaloneLineFact.unknown, raw: 'colour_future', component: null));
      expect(standaloneMissingList(_en, ['line_3_colour_future']),
          _en.standaloneInvoiceMissingLine('3', 'colour_future'));
      expect(standaloneLineMissing('due_on'), isNull);
      expect(StandaloneDraftFact.fromWire('seller_eori_future'), StandaloneDraftFact.unknown);
      expect(standaloneMissingList(_en, ['seller_eori_future']), 'seller_eori_future');
      expect(standaloneMissingList(_en, [InvoiceMissing.exemptionReason.wire]),
          invoiceMissingLabel(_en, InvoiceMissing.exemptionReason.wire));
    });
  });

  group('accounting export format (named by its writer family)', () {
    test('every offered format is worded, a book report too (#5002)', () {
      final formats = {
        for (final c in ['FR', 'DE', 'PT', 'NO', 'LU', 'AT', 'DK', 'RO', 'CH', 'GB', 'US', 'CA', 'IT', 'ES', 'PL'])
          for (final f in formatsFor(c, reference: ActiveTaxReference.current)) f.id: f,
      };
      expect(formats.keys, containsAll(['fec', 'datev', 'saft_no', 'faia_lu', 'saft_pt', 'audit_trail', 'bundle']));
      for (final f in formats.values) {
        expect(accountingFormatName(_en, f), isNot(f.id), reason: f.id);
      }
      expect(accountingFormatName(_en, formats['saft_no']!), _en.invoiceExportSafTNo);
      expect(accountingFormatName(_en, formats['faia_lu']!), _en.invoiceExportFaiaLu);
      expect(accountingFormatName(_en, formats['saft_dk']!), _en.invoiceExportSafTDk);
      expect(accountingFormatName(_en, formats['saft_ro']!), _en.invoiceExportSafTRo);
    });
  });

  group('counter operation and offline refusal (the till)', () {
    TillOperation op(String name, {bool supported = false}) =>
        TillOperation(operation: name, outcome: supported ? 'supported' : 'unavailable', reason: '', note: '');

    test('every known operation reads back and is worded; one from the future is shown as itself, never needed to sell',
        () {
      for (final o in CounterOperation.values) {
        if (o == CounterOperation.unknown) continue;
        expect(CounterOperation.fromWire(o.wire), o);
        expect(tillOperationName(_en, op(o.wire)), isNot(o.wire), reason: o.wire);
      }
      expect(op('sign_fiscal_v2').kind, CounterOperation.unknown);
      expect(tillOperationName(_en, op('sign_fiscal_v2')), 'sign_fiscal_v2');
      final readiness = TillReadiness(country: 'FR', fiscalObligation: 'none', ready: false, operations: [
        op('issue_receipt'),
        op('reconcile_tender', supported: true),
        op('sign_fiscal'),
        op('sign_fiscal_v2'),
      ]);
      expect(readiness.blocking.map((o) => o.kind), [CounterOperation.issueReceipt]);
    });

    test('every known offline refusal is worded; any other answer is said plainly', () {
      for (final r in OfflineSaleReason.values) {
        if (r == OfflineSaleReason.unknown) continue;
        expect(OfflineSaleReason.fromWire(r.wire), r);
        expect(tillOfflineReasonText(_en, r), isNot(_en.tillOfflineReasonOther), reason: r.wire);
      }
      for (final raw in ['session', 'refused:DKT01', 'late_future']) {
        expect(OfflineSaleReason.fromWire(raw), OfflineSaleReason.unknown, reason: raw);
      }
      expect(tillOfflineReasonText(_en, OfflineSaleReason.unknown), _en.tillOfflineReasonOther);
    });
  });

  group('reminder delivery and origin', () {
    test('every known status reads back; the server\'s own unknown is an unanswered push, a future one is legacy', () {
      for (final d in ReminderDelivery.values) {
        if (d == ReminderDelivery.legacy) continue;
        expect(ReminderDelivery.fromWire(d.wire), d);
        expect(reminderStatusLabel(_en, d), isNot(_en.reminderStatusLegacy), reason: d.wire);
      }
      expect(ReminderDelivery.fromWire('unknown'), ReminderDelivery.unanswered);
      expect(ReminderDelivery.fromWire('legacy_unknown'), ReminderDelivery.legacy);
      expect(ReminderDelivery.fromWire('bounced_future'), ReminderDelivery.legacy);
      expect(reminderStatusLabel(_en, ReminderDelivery.unanswered, email: true), _en.reminderStatusEmailUnknown);
      expect(ReminderOrigin.fromWire('automatic'), ReminderOrigin.automatic);
      expect(ReminderOrigin.fromWire('legacy'), ReminderOrigin.legacy);
      expect(ReminderOrigin.fromWire('api_future'), ReminderOrigin.legacy);
    });

    test('an e-mailed reminder is known by its attempts', () {
      ReminderEvidence sent(String channel) => ReminderEvidence(
            intentId: 'i-1',
            level: 1,
            origin: 'manual',
            status: 'provider_accepted',
            preparedAt: kTestNow,
            attempts: [ReminderAttempt(channel: channel, outcome: 'accepted', detail: '', at: kTestNow)],
          );
      expect(sent('email').sentByEmail, isTrue);
      expect(sent('push').sentByEmail, isFalse);
      expect(sent('email').preparedBy, ReminderOrigin.manual);
      expect(sent('email').delivery, ReminderDelivery.providerAccepted);
    });
  });

  group('payment provider config field', () {
    test('every field is sent under the Edge Function\'s own name, once per provider', () {
      expect([for (final k in PaymentConfigKey.values) k.wire], [
        'client_id', 'secret', 'env', 'webhook_id', 'return_url', 'secret_key', 'webhook_secret', 'api_key',
      ]);
      for (final MapEntry(key: provider, value: fields) in paymentProviderFields.entries) {
        expect(fields.map((f) => f.key).toSet(), hasLength(fields.length), reason: provider.name);
        for (final f in fields) {
          expect(f.key, f.name.wire);
        }
      }
    });
  });

  group('purchase purpose (what a bought line is for)', () {
    test('every purpose reads back and has its own words; one from the future asks for a review', () {
      for (final p in PurchasePurpose.values) {
        expect(PurchasePurpose.fromWire(p.wire), p);
      }
      expect({for (final p in PurchasePurpose.values) purchasePurposeLabel(_en, p)},
          hasLength(PurchasePurpose.values.length));
      expect(PurchasePurpose.fromWire('lease_future'), PurchasePurpose.unresolved);
      expect(PurchasePurpose.fromWire(null), PurchasePurpose.unresolved);
      expect(purchasePurposeLabel(_en, PurchasePurpose.unresolved), _en.purchasesPurposeReview);
    });
  });

  group('deployable entity (what a deployment carries)', () {
    test('every entity the registry offers is named; one from the future is unknown', () {
      for (final e in DeploymentEntity.values) {
        if (e == DeploymentEntity.unknown) continue;
        expect(DeploymentEntity.fromWire(e.wire), e);
      }
      for (final entity in FakeDeploymentRepository.defaultRegistry) {
        expect(DeploymentEntity.fromWire(entity.key), isNot(DeploymentEntity.unknown), reason: entity.key);
      }
      expect(DeploymentEntity.fromWire('parking_future'), DeploymentEntity.unknown);
    });
  });

  group('calendar row (verb, lease notice, decision)', () {
    CalendarItem item(CalendarKind kind, String status) =>
        CalendarItem(kind: kind, id: 'c', at: kTestNow, memberId: 'm', title: 't', status: status);

    test('every verb reads back by its own name; one from the future is unknown', () {
      for (final v in CalendarVerb.values) {
        if (v == CalendarVerb.unknown) continue;
        expect(CalendarVerb.fromWire(v.name), v);
      }
      expect(CalendarVerb.fromWire('archived_future'), CalendarVerb.unknown);
      expect(CalendarVerb.fromWire(''), CalendarVerb.unknown);
    });

    test('a lease row knows its notice deadline and a decision row its answer', () {
      expect(item(CalendarKind.lease, 'notice_deadline').isLeaseNotice, isTrue);
      expect(item(CalendarKind.lease, 'end').isLeaseNotice, isFalse);
      expect(item(CalendarKind.validation, 'accept').decisionAccepted, isTrue);
      expect(item(CalendarKind.validation, 'refuse').decisionAccepted, isFalse);
    });
  });

  group('event payload values (payment attempt, credentials)', () {
    test('every known value reads back; one from the future is the neutral one the feed already showed', () {
      for (final p in PaymentAttemptProblem.values) {
        if (p == PaymentAttemptProblem.unknown) continue;
        expect(PaymentAttemptProblem.fromWire(p.wire), p);
      }
      for (final e in PaymentAttemptEnd.values) {
        if (e == PaymentAttemptEnd.open) continue;
        expect(PaymentAttemptEnd.fromWire(e.wire), e);
      }
      expect(CredentialChange.fromWire('clear'), CredentialChange.clear);
      expect(CredentialChange.fromWire('replace'), CredentialChange.replace);
      expect(PaymentAttemptProblem.fromWire('timeout_future'), PaymentAttemptProblem.unknown);
      expect(PaymentAttemptEnd.fromWire(null), PaymentAttemptEnd.open);
      expect(PaymentAttemptEnd.fromWire('archived_future'), PaymentAttemptEnd.open);
      expect(CredentialChange.fromWire('set'), CredentialChange.set);
      expect(CredentialChange.fromWire('rotate_future'), CredentialChange.set);
    });
  });

  group('setting group (where a setting is listed)', () {
    test('every group reads back and has its own words; one from the future is shown by its key', () {
      for (final g in SettingGroup.values) {
        if (g == SettingGroup.unknown) continue;
        expect(SettingGroup.fromWire(g.wire), g);
        expect(settingGroupLabel(_en, g.wire), isNot(g.wire), reason: g.wire);
      }
      expect(SettingGroup.fromWire('parking_future'), SettingGroup.unknown);
      expect(settingGroupLabel(_en, 'parking_future'), 'parking_future');
    });
  });

  group('document library (provider and shelf)', () {
    test('the offered providers and shelves are the named ones; anything else is a plain link on the other shelf', () {
      expect(WorkspaceDocument.providers, [for (final p in DocumentProvider.values) p.wire]);
      expect(WorkspaceDocument.categories, [for (final c in DocumentCategory.values) c.wire]);
      expect(DocumentProvider.fromWire('box_future'), DocumentProvider.link);
      expect(DocumentCategory.fromWire('contracts_future'), DocumentCategory.other);
      expect(DocumentsScreen.providerName('box_future'), 'Link');
      expect(DocumentsScreen.providerName('gdrive'), 'Google Drive');
      expect(DocumentsScreen.categoryName(_en, 'contracts_future'), _en.documentsCategoryOther);
    });
  });

  group('workspace readiness reason and data report values', () {
    test('every readiness reason reads back and is worded; another eligibility reason is the general one', () {
      for (final r in ReadinessReason.values) {
        if (r == ReadinessReason.unknown || r == ReadinessReason.eligibilityOther) continue;
        expect(ReadinessReason.fromWire(r.wire), r);
        expect(readinessReasonLabel(_en, r.wire), isNotNull, reason: r.wire);
      }
      expect(ReadinessReason.fromWire('eligibility_paused_future'), ReadinessReason.eligibilityOther);
      expect(readinessReasonLabel(_en, 'eligibility_paused_future'), _en.readinessReasonEligibilityMissing);
      expect(ReadinessReason.fromWire('quota_future'), ReadinessReason.unknown);
      expect(readinessReasonLabel(_en, 'quota_future'), isNull);
      expect(readinessReasonLabel(_en, null), isNull);
    });

    test('a data report row value reads back; anything else is the workbook word or a member', () {
      for (final w in DataReportPurchaseWord.values) {
        if (w == DataReportPurchaseWord.other) continue;
        expect(DataReportPurchaseWord.fromWire(w.wire), w);
      }
      expect(DataReportPurchaseWord.fromWire('disputed_future'), DataReportPurchaseWord.other);
      for (final r in DataReportRole.values) {
        expect(DataReportRole.fromWire(r.wire), r);
      }
      expect(DataReportRole.fromWire('auditor_future'), DataReportRole.member);
    });
  });

  group('erasure store (what an erasure removes or keeps)', () {
    test('every store reads back and is worded; one from the future reads as the controller wrote it', () {
      for (final k in ErasureStoreKind.values) {
        if (k == ErasureStoreKind.unknown) continue;
        expect(ErasureStoreKind.fromWire(k.wire), k);
        expect(erasureStoreLabel(_en, k.wire), isNot(k.wire), reason: k.wire);
      }
      expect(erasureStoreLabel(_en, 'invoices'), erasureStoreLabel(_en, 'ledger_entries'));
      expect(ErasureStoreKind.fromWire('analytics_future'), ErasureStoreKind.unknown);
      expect(erasureStoreLabel(_en, 'analytics_future'), 'analytics_future');
    });
  });

  group('erasure outcome (what a controller recorded for a store)', () {
    test('every outcome reads back; an unknown category asks for a look', () {
      for (final o in ErasureOutcome.values) {
        expect(ErasureOutcome.fromWire(o.wire), o);
      }
      expect(ErasureOutcome.fromWire('archived_future'), ErasureOutcome.failed);
      expect(ErasureOutcome.fromWire(null), ErasureOutcome.failed);
    });
  });

  group('sales line kind (the BI sales figures)', () {
    test('every kind reads back; one this app does not name is other', () {
      for (final k in SalesLineKind.values) {
        if (k == SalesLineKind.other) continue;
        expect(SalesLineKind.fromWire(k.wire), k);
      }
      expect(SalesLineKind.fromWire('voucher_future'), SalesLineKind.other);
      expect(SalesLineKind.fromWire(''), SalesLineKind.other);
    });
  });

  group('public host type (who runs a public space)', () {
    test('every type reads back and is accepted; anything else reads as a person', () {
      for (final t in PublicHostType.values) {
        expect(PublicHostType.fromWire(t.wire), t);
        expect(PublicHostType.accepts(t.wire), isTrue);
      }
      expect(PublicHostType.fromWire('cooperative'), PublicHostType.person);
      expect(PublicHostType.accepts('cooperative'), isFalse);
      expect(PublicHostType.accepts(null), isFalse);
    });
  });

  group('message history event', () {
    test('every event reads back by its name; one from the future is unknown', () {
      for (final k in MessageEventKind.values) {
        if (k == MessageEventKind.unknown) continue;
        expect(MessageEventKind.fromWire(k.wire), k);
      }
      expect(MessageEventKind.fromWire('pinned_future'), MessageEventKind.unknown);
      expect(MessageEventKind.fromWire(''), MessageEventKind.unknown);
    });
  });

  group('e-invoice connector', () {
    test('every known name reads back; a value from the future is unknown, never the generic one', () {
      for (final p in EInvoiceProvider.offered) {
        expect(EInvoiceProvider.fromWire(p.wire), p);
        expect(eInvoiceProviderName(_en, p), isNotEmpty);
      }
      expect(EInvoiceProvider.fromWire('de_xrechnung_future'), EInvoiceProvider.unknown);
      expect(EInvoiceProvider.fromWire(null), EInvoiceProvider.unknown);
      expect(EInvoiceProvider.offered, isNot(contains(EInvoiceProvider.unknown)));
      expect(EInvoiceProvider.unknown.fields, isEmpty);
    });

    test('a transmission through a connector from the future is decoded once and named neutrally', () {
      final row = InvoiceTransmission.fromRow({
        'invoice_id': 'inv-1',
        'phase': 'submitted',
        'status': 'accepted',
        'sent_at': kTestNow.toIso8601String(),
        'provider': 'de_xrechnung_future',
      });
      expect(row.provider, EInvoiceProvider.unknown);
      expect(eInvoiceProviderName(_en, row.provider), _en.eInvoiceProviderUnknown);
      expect(eInvoiceProviderName(_en, row.provider), isNot(_en.eInvoiceProviderGeneric));
    });
  });
}
