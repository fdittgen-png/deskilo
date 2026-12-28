// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit of an accepted quote as the server answers it: the standing deposit on a quote and an order, the prepared
// deposit invoice, the final invoice that takes it off, and the refusals. A server of the last release sends none of it.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/customer_quote_commands.dart';
import 'package:deskilo/features/money/application/quote_deposit_commands.dart';
import 'package:deskilo/features/money/data/supabase_customer_quote_repository.dart';
import 'package:deskilo/features/money/data/supabase_quote_deposits.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The deposit of the first example, 30 % of 3,736.80, as `quote_deposit_json` answers it.
const Map<String, Object?> _deposit = {
  'invoice_id': 'i-1',
  'number': 'INV-0007',
  'percent': 30,
  'amount_minor': 112104,
  'net_minor': 93420,
  'vat_minor': 18684,
  'currency': 'EUR',
  'credited_minor': 0,
  'due_minor': 12104,
  'state': 'partly',
  'asked_on': '2026-12-20',
  'due_on': '2027-01-05',
  'paid_on': null,
};

/// A frozen invoice line of [gross] at 20 %, [role] being what it has to do with a deposit.
Map<String, Object?> _line(String id, String label, int net, int gross, {String? role}) => {
  'kind': 'service',
  'label': label,
  'supply': 'general',
  'quantity': 1,
  'vat_percent': 20,
  'vat_category': 'S',
  'amount_cents': gross,
  'commercial': {
    'unit': {'code': 'piece', 'label': 'pc', 'un_ece_code': 'H87'},
    'supply': 'general',
    'amounts': {
      'rule': 'half_up_per_line',
      'currency': 'EUR',
      'net_minor': '$net',
      'tax_minor': '${gross - net}',
      'gross_minor': '$gross',
    },
    'line_id': id,
    'version': 1,
    'quantity': '1',
    'tax_facts': {'category': 'S', 'tax_point': '2026-12-20', 'vat_percent': 20},
    'unit_price': {'basis': 'gross', 'amount': '${gross / 100}', 'currency': 'EUR', 'base_quantity': '1'},
    if (role != null) 'deposit': {'role': role, 'for': 'service', 'invoice_id': 'i-1'},
  },
};

const _agreed = '6f1b2c3d-0000-4000-8000-000000000001';
const _asked = '6f1b2c3d-0000-4000-8000-000000000002';

/// `prepare_quote_deposit_v1` for 30 % of the first example.
final Map<String, Object?> _prepared = {
  'draft_id': 'd-1',
  'draft_revision': 2,
  'amount_minor': 112104,
  'percent': 30,
  'context_changed': false,
  'review_digest': 'abc',
  'preview': {
    'missing': <String>[],
    'preview': {
      'total_cents': 112104,
      'currency': 'EUR',
      'lines': [_line(_asked, 'Deposit: quote QUO-1 (30 %)', 93420, 112104, role: 'asked')],
      'vat_totals': [
        {'percent': 20, 'category': 'S', 'net_cents': 93420, 'vat_cents': 18684, 'gross_cents': 112104},
      ],
    },
  },
};

/// A server that answers every command with [answer] and keeps what was asked in [asked].
SupabaseClient _answering(Object? answer, List<(String, Object?)> asked, {int status = 200}) => SupabaseClient(
  'http://localhost',
  'anon',
  httpClient: MockClient((request) async {
    asked.add((request.url.pathSegments.last, jsonDecode(request.body)));
    return http.Response(jsonEncode(answer), status, request: request, headers: {'content-type': 'application/json'});
  }),
);

/// A server that refuses with [code] and [details].
SupabaseClient _refusing(String code, Object? details) => _answering(
  {'code': code, 'message': 'refused', 'details': details, 'hint': null},
  [],
  status: 400,
);

/// The deposit commands over [server], which also answers what a quote is read with.
QuoteDepositCommands _commands(SupabaseClient server) =>
    QuoteDepositCommands(SupabaseQuoteDeposits(server), CustomerQuoteCommands(SupabaseCustomerQuoteRepository(server)));

/// What the deposit of 30 % on the quote `q` is answered with by [server].
Future<CommandOutcome<QuoteConversionPrep>> _ask(SupabaseClient server) => _commands(
  server,
).prepare('w', 'q', ask: const DepositShare(30), dueOn: DateTime(2027, 1, 5));

/// The deposit's own refusal in [outcome]; fails the test for any other answer.
QuoteDepositRefusal _depositRefusal(CommandOutcome<Object?> outcome) =>
    (outcome as CommandRefused).refusal.cause! as QuoteDepositRefusal;

void main() {
  Map<String, Object?> quote(Object? deposit) => {
    'quote_id': 'q',
    'subject_id': 's',
    'reference': 'QUO-1',
    'status': 'accepted',
    'expired': false,
    'revisions': const <Object?>[],
    'deposit': ?deposit,
  };

  test('a quote and an order carry the deposit that stands; an older server sends none', () {
    final read = CustomerQuote.fromJson(quote(_deposit)).deposit!;
    expect((read.invoiceId, read.number, read.percent), ('i-1', 'INV-0007', 30));
    expect((read.amountCents, read.netCents, read.vatCents, read.dueCents), (112104, 93420, 18684, 12104));
    expect(read.state, QuoteDepositState.partly);
    expect((read.dueOn, read.paidOn), (DateTime(2027, 1, 5), null));
    expect(CustomerQuote.fromJson(quote(null)).deposit, isNull);
    const order = {
      'order_id': 'o',
      'subject_id': 's',
      'reference': 'ORD-1',
      'status': 'confirmed',
      'revisions': <Object?>[],
    };
    expect(CustomerOrder.fromJson(const {...order, 'deposit': _deposit}).deposit?.number, 'INV-0007');
    expect(CustomerOrder.fromJson(order).deposit, isNull);
  });

  test('a state this app does not know makes no claim about the payment', () {
    expect(QuoteDeposit.fromJson(JsonReader.of({..._deposit, 'state': 'refunded'})).state, QuoteDepositState.unknown);
    for (final (word, state) in [
      ('unpaid', QuoteDepositState.unpaid),
      ('awaiting_approval', QuoteDepositState.awaitingApproval),
      ('paid', QuoteDepositState.paid),
    ]) {
      expect(QuoteDeposit.fromJson(JsonReader.of({..._deposit, 'state': word})).state, state);
    }
  });

  test('a share or an amount is asked for, never both, and the preview is the deposit invoice', () async {
    final asked = <(String, Object?)>[];
    final commands = _commands(_answering(_prepared, asked));
    final byShare = await commands.prepare('w', 'q', ask: const DepositShare(30), dueOn: DateTime(2027, 1, 5));
    await commands.prepare('w', 'q', ask: const DepositAmount(50000), dueOn: DateTime(2027, 1, 5));
    expect(asked.map((a) => a.$1).toSet(), {'prepare_quote_deposit_v1'});
    expect(asked.map((a) => a.$2).toList(), [
      {'p_workspace_id': 'w', 'p_quote_id': 'q', 'p_percent': 30, 'p_amount_minor': null, 'p_due_on': '2027-01-05'},
      {'p_workspace_id': 'w', 'p_quote_id': 'q', 'p_percent': null, 'p_amount_minor': 50000, 'p_due_on': '2027-01-05'},
    ]);
    final prep = (byShare as CommandDone<QuoteConversionPrep>).value;
    expect((prep.draftRevision, prep.acceptedTotalCents, prep.contextChanged), (2, 112104, false));
    final document = prep.documentOfLines(prep.lines);
    expect((document.ready, document.totalCents), (true, 112104));
    expect(document.lines.single.label, 'Deposit: quote QUO-1 (30 %)');
    expect((document.vatTotals.single.netCents, document.vatTotals.single.vatCents), (93420, 18684));
  });

  test('issuing names the prepared revision, the request and the reviewed preview', () async {
    final asked = <(String, Object?)>[];
    final commands = _commands(
      _answering({'invoice_id': 'i-1', 'number': 'INV-0007', 'replayed': false}, asked),
    );
    final done = await commands.issue('w', 'q', draftRevision: 2, requestId: 'r', reviewedDigest: 'abc');
    expect((done as CommandDone<QuoteConverted>).value.number, 'INV-0007');
    expect(asked.single.$1, 'issue_quote_deposit_v1');
    expect(asked.single.$2, {
      'p_workspace_id': 'w',
      'p_quote_id': 'q',
      'p_draft_revision': 2,
      'p_request_id': 'r',
      'p_reviewed_digest': 'abc',
    });
  });

  test('the final invoice shows the agreed lines and takes the deposit off below them', () {
    final prep = QuoteConversionPrep.fromJson({
      'draft_revision': 1,
      'accepted_total_cents': '373680',
      'context_changed': false,
      'review_digest': '',
      'deposit': Map.of(_deposit)..addAll(const {'state': 'paid', 'due_minor': 0, 'paid_on': '2026-12-22'}),
      'preview': {
        'missing': const <String>[],
        'preview': {
          'total_cents': 261576,
          'currency': 'EUR',
          'lines': [
            _line(_agreed, 'Kitchen', 311400, 373680),
            _line(_asked, 'Less deposit invoice no. INV-0007', -93420, -112104, role: 'deducted'),
          ],
          'vat_totals': const [
            {'percent': 20, 'category': 'S', 'net_cents': 217980, 'vat_cents': 43596, 'gross_cents': 261576},
          ],
        },
      },
    });
    expect((prep.totalMoved, prep.deposit?.state), (false, QuoteDepositState.paid));
    final document = prep.documentOfLines([prep.lines.first]);
    expect(document.lines.map((l) => l.label), ['Kitchen', 'Less deposit invoice no. INV-0007']);
    expect(document.totalCents, 261576);
    expect((document.vatTotals.single.netCents, document.vatTotals.single.vatCents), (217980, 43596));
  });

  test('a check says whether the VAT rate changed since the deposit; an older server does not', () {
    QuoteConversionPrep read(Map<String, Object?> more) => QuoteConversionPrep.fromJson({
      'draft_revision': 1,
      'accepted_total_cents': '11000',
      'preview': const {'missing': ['deposit_exceeds']},
      ...more,
    });
    expect(read(const {'deposit_rate_changed': true}).depositRateChanged, isTrue);
    expect(read(const {'deposit_rate_changed': false}).depositRateChanged, isFalse);
    expect(read(const {}).depositRateChanged, isFalse);
  });

  test('the refusals: the country, what may not be asked, and those of the quote', () async {
    final country = _depositRefusal(await _ask(_refusing(DkCode.dkq18, '{"reason": "country", "country": "DE"}')));
    expect(country.kind, QuoteDepositRefusalKind.country);
    final spain = _depositRefusal(await _ask(_refusing(DkCode.dkq18, '{"reason": "received_only", "country": "ES"}')));
    expect(spain.kind, QuoteDepositRefusalKind.receivedOnly);
    final amount = _depositRefusal(await _ask(_refusing(DkCode.dkq06, '{"field": "amount", "below": 373680}')));
    expect((amount.kind, amount.belowCents), (QuoteDepositRefusalKind.amount, 373680));
    final share = _depositRefusal(await _ask(_refusing(DkCode.dkq06, '{"field": "percent"}')));
    expect((share.kind, share.belowCents), (QuoteDepositRefusalKind.share, null));
    for (final (code, kind) in [
      (DkCode.dkq02, QuoteRefusalKind.stale),
      (DkCode.dkq03, QuoteRefusalKind.state),
      (DkCode.dkq08, QuoteRefusalKind.needsReview),
      (DkCode.dkq07, QuoteRefusalKind.notAllowed),
    ]) {
      final refused = (await _ask(_refusing(code, null)) as CommandRefused).refusal.cause;
      expect(refused, isA<QuoteRefusal>().having((r) => r.kind, code, kind));
    }
  });
}
