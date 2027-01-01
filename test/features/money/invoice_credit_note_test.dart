// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A2 -- what a credit note of an issued standalone invoice may still
// take, the quantities it accepts, the refusals in its terms, the credit note
// sent once and looked for by its request id, and the workbook column naming
// the invoice a credit note credits.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/issue_credit_note.dart';
import 'package:deskilo/features/money/domain/credit_note_refusal.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/workspace/domain/workspace_excel_invoices.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';

Map<String, Object?> _snapshot(
  String lineId,
  String quantity,
  int gross, {
  String credits = '',
}) => {
  'kind': 'goods',
  'label': 'Mugs',
  'amount_cents': gross,
  'vat_percent': 20,
  'vat_category': 'S',
  'commercial': {
    'version': 1,
    'line_id': lineId,
    if (credits.isNotEmpty) 'credits_line_id': credits,
    'quantity': quantity,
    'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
    'unit_price': {
      'amount': '10',
      'currency': 'EUR',
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '${(gross / 1.2).round()}',
      'tax_minor': '${gross - (gross / 1.2).round()}',
      'gross_minor': '$gross',
      'rule': 'half_up_per_line',
    },
  },
};

Invoice _invoice(
  String id, {
  required List<Map<String, Object?>> lines,
  String source = 'standalone',
  String? creditOf,
  DateTime? voidedAt,
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'exemple',
  number: 'F-$id',
  issuedAt: DateTime(2026, 11, 30),
  title: '2026-11-30',
  lines: [for (final l in lines) invoiceLineFromSnapshot(l)],
  totalCents: lines.fold(0, (s, l) => s + (l['amount_cents']! as int)),
  currency: 'EUR',
  memberName: 'SASU Exemple',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  source: source,
  creditOfInvoiceId: creditOf,
  voidedAt: voidedAt,
);

final _sale = _invoice(
  '1',
  lines: [_snapshot('l-1', '3', 3600), _snapshot('l-2', '1.5', 1800)],
);

Invoice _credit(
  String id,
  String line,
  String quantity, {
  DateTime? voidedAt,
}) => _invoice(
  id,
  lines: [_snapshot('c-$id', quantity, -1200, credits: line)],
  creditOf: '1',
  voidedAt: voidedAt,
);

class _Commands implements StandaloneInvoiceCommands {
  final List<String> sent = [];
  Object? failWith;

  @override
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) => throw UnimplementedError();

  @override
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  }) async {
    sent.add(
      '$workspaceId|$invoiceId|$requestId|${lines.map((l) => '${l.lineId}:${l.quantity}').join(',')}',
    );
    final e = failWith;
    if (e != null) Error.throwWithStackTrace(e, StackTrace.current);
    return const StandaloneIssued(
      invoiceId: 'cn-1',
      number: 'AV-0001',
      replayed: false,
    );
  }

  @override
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  }) => throw UnimplementedError();

  @override
  Future<StandaloneSaved> saveDraft({
    required String workspaceId,
    required StandaloneDraft draft,
  }) => throw UnimplementedError();

  @override
  Future<PreviewedDocument> preview({
    required String workspaceId,
    required String draftId,
    required int revision,
  }) => throw UnimplementedError();
}

const _attempt = CreditNoteAttempt(
  workspaceId: 'ws-1',
  invoiceId: '1',
  requestId: 'req-1',
  lines: [(lineId: 'l-1', quantity: '1')],
);

void main() {
  group('what is left to credit', () {
    test(
      'every line of an issued standalone invoice, at its issued quantity',
      () {
        final left = creditableLines(_sale, [_sale]);
        expect(
          [for (final l in left) '${l.lineId}:${l.left.text}'],
          ['l-1:3', 'l-2:1.5'],
        );
      },
    );

    test('the live credit notes take their quantities; a voided one gives them back', () {
      final all = [
        _sale,
        _credit('2', 'l-1', '1'),
        _credit('3', 'l-1', '2', voidedAt: DateTime(2026, 11, 30)),
      ];
      final left = creditableLines(_sale, all);
      expect(
        [for (final l in left) '${l.lineId}:${l.left.text}'],
        ['l-1:2', 'l-2:1.5'],
      );
    });

    test('a line credited whole is no longer offered', () {
      final left = creditableLines(_sale, [_sale, _credit('2', 'l-1', '3')]);
      expect([for (final l in left) l.lineId], ['l-2']);
    });

    test('a monthly invoice, a voided one and a credit note itself are not credited', () {
      final monthly = _invoice(
        '4',
        lines: [_snapshot('l-1', '1', 100)],
        source: 'monthly',
      );
      final voided = _invoice(
        '5',
        lines: [_snapshot('l-1', '1', 100)],
        voidedAt: DateTime(2026, 11, 30),
      );
      final credit = _credit('6', 'l-1', '1');
      for (final i in [monthly, voided, credit]) {
        expect(creditableLines(i, [i]), isEmpty, reason: i.id);
      }
    });

    test('a row read from the server carries its source and the invoice it credits', () {
      final row = Invoice.fromRow({
        'id': 'cn',
        'workspace_id': 'ws-1',
        'member_id': 'exemple',
        'number': 'AV-1',
        'issued_at': '2026-11-30T10:00:00Z',
        'title': 't',
        'lines': [_snapshot('c-1', '1', -1200, credits: 'l-1')],
        'total_cents': -1200,
        'currency': 'EUR',
        'signature': 's',
        'source': 'standalone',
        'credit_of_invoice_id': '1',
      }, clock: (at) => at);
      expect(row.source, 'standalone');
      expect(row.creditOfInvoiceId, '1');
      final c = row.lines.single.commercial! as CommercialLineV1;
      expect(c.creditsLineId, 'l-1');
      expect(c.toJson()['credits_line_id'], 'l-1');
    });
  });

  group('the quantities entered', () {
    final line = creditableLines(_sale, [_sale]).first;

    test('empty is a line not credited; a decimal comma reads as a point', () {
      expect(creditQuantityProblem(line, ''), isNull);
      expect(creditQuantityProblem(line, '2,5'), isNull);
    });

    test(
      'zero, words and more than is left are refused before anything is sent',
      () {
        expect(
          creditQuantityProblem(line, '0'),
          CreditQuantityProblem.notPositive,
        );
        expect(
          creditQuantityProblem(line, 'two'),
          CreditQuantityProblem.malformed,
        );
        expect(
          creditQuantityProblem(line, '3.5'),
          CreditQuantityProblem.overLeft,
        );
      },
    );

    test('the request names the lines with a quantity, in canonical text', () {
      final lines = creditableLines(_sale, [_sale]);
      expect(creditNoteRequest(lines, {'l-2': '1,50'}), [
        (lineId: 'l-2', quantity: '1.5'),
      ]);
      expect(
        creditNoteRequest(lines, const {}),
        isNull,
        reason: 'nothing to credit',
      );
      expect(
        creditNoteRequest(lines, {'l-1': '9'}),
        isNull,
        reason: 'a line over what is left',
      );
    });
  });

  group('the refusals in the sheet\'s terms', () {
    test('DKI01 with a line over what is left, the feature off, DKI03, anything else', () {
      expect(
        creditNoteRefusalOf(
          const Refusal(code: DkCode.dki01, details: 'line_1_quantity_over'),
        ),
        CreditNoteRefusal.overLeft,
      );
      expect(
        creditNoteRefusalOf(
          const Refusal(code: DkCode.dki01, details: 'invoice_feature_disabled'),
        ),
        CreditNoteRefusal.featureOff,
      );
      expect(
        creditNoteRefusalOf(
          const Refusal(code: DkCode.dki03, details: '{"reason": "voided"}'),
        ),
        CreditNoteRefusal.voided,
      );
      for (final (code, details, refusal) in [
        (DkCode.dki01, 'approval_required', CreditNoteRefusal.approval),
        (DkCode.dki01, 'goods', CreditNoteRefusal.goods),
        (DkCode.dki01, 'goods_place', CreditNoteRefusal.goodsPlace),
        (DkCode.dki01, 'reason_too_long', CreditNoteRefusal.reasonTooLong),
        (DkCode.dkb02, 'refund_amount', CreditNoteRefusal.refundAmount),
        (DkCode.dkb02, 'refund_way', CreditNoteRefusal.refundWay),
        (DkCode.dkb02, 'refund_day_future', CreditNoteRefusal.refundDayFuture),
        (DkCode.dkb02, 'refund_day_before', CreditNoteRefusal.refundDayBefore),
        (DkCode.dki06, null, CreditNoteRefusal.refundWaits),
        (DkCode.dki11, null, CreditNoteRefusal.nothingToRefund),
        (DkCode.dk409, null, CreditNoteRefusal.refundBeyond),
        (DkCode.dkn01, null, CreditNoteRefusal.noRight),
      ]) {
        expect(creditNoteRefusalOf(Refusal(code: code, details: details)), refusal, reason: '$code $details');
      }
      expect(
        creditNoteRefusalOf(
          const Refusal(code: PgCode.raiseException, message: 'this payment is dated inside a closed period of the books'),
        ),
        CreditNoteRefusal.closedPeriod,
      );
      expect(
        creditNoteRefusalOf(
          const Refusal(code: DkCode.dki01, details: 'not_creditable'),
        ),
        CreditNoteRefusal.other,
      );
    });
  });

  group('issuing once', () {
    late DemoMoney repo;
    late _Commands commands;
    late CreditNoteIssuance issuance;

    setUp(() {
      repo = DemoMoney();
      commands = _Commands();
      issuance = CreditNoteIssuance(commands, repo.invoiceQueries);
    });

    test('the lines are sent under the attempt\'s request id, and the credit note is the answer', () async {
      final out = await issuance.issue(_attempt);
      expect((out as CommandDone<StandaloneIssued>).value.number, 'AV-0001');
      expect(commands.sent, ['ws-1|1|req-1|l-1:1']);
    });

    test('a refusal keeps the server\'s code and details', () async {
      commands.failWith = const PostgrestException(
        message: 'invoice_essentials_missing',
        code: DkCode.dki01,
        details: 'line_1_quantity_over',
      );
      final out = await issuance.issue(_attempt);
      expect(
        creditNoteRefusalOf((out as CommandRefused<StandaloneIssued>).refusal),
        CreditNoteRefusal.overLeft,
      );
    });

    test('a lost answer is unknown; looking never writes, and the receipt of THAT request is the credit note', () async {
      commands.failWith = const JsonShapeException(
        'rpc',
        'invoice_id',
        'String',
        'null',
      );
      final unknown = (await issuance.issue(
        _attempt,
      )) as CommandUnreached<StandaloneIssued>;
      expect(await issuance.look(_attempt, unknown), same(unknown));
      repo.invoiceReceipts['ws-2|req-1'] = 'cn-other';
      expect(
        await issuance.look(_attempt, unknown),
        same(unknown),
        reason: 'another workspace\'s receipt',
      );
      repo.invoiceReceipts['ws-1|req-1'] = 'cn-9';
      final found = await issuance.look(_attempt, unknown);
      expect((found as CommandDone<StandaloneIssued>).value.invoiceId, 'cn-9');
      expect(found.value.number, isNull);
      expect(commands.sent, hasLength(1), reason: 'nothing was sent twice');
    });
  });

  test(
    'the Invoices sheet names the invoice a credit note credits by its number',
    () {
      final sheet = workspaceInvoicesSheet(
        invoices: [_sale, _credit('2', 'l-1', '1')],
        memberName: const {},
        transmissionsByInvoice: const {},
        major: (c) => XlsxAmount(c / 100),
        at: (d) => d,
        day: (_) => null,
      );
      final column = sheet.rows.first.indexOf('credits');
      expect([for (final r in sheet.rows.skip(1)) r[column]], [null, 'F-1']);
    },
  );
}
