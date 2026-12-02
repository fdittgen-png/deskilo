// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2585 C2 — an issue attempt carries its own request id. A lost answer is
// recovered by reading THAT request's receipt: the original invoice id comes
// back, nothing is written again, and an invoice that merely looks like the
// attempt (same member and month) is never taken for it.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/money/application/issue_invoice.dart';
import 'package:deskilo/features/money/data/command_receipt_decoder.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';

/// The server commits under the request id, then the answer is lost.
class _Server extends DemoMoney {
  CommandReceipt? receiptOnRead;
  Exception? readFails;
  bool loseAnswer = true;
  int issueCalls = 0;
  int legacyCalls = 0;
  int outcomeReads = 0;
  final readIds = <String>[];

  @override
  DemoInvoiceCommands get invoiceCommands => _invoiceCommands;
  late final _invoiceCommands = _ServerInvoiceCommands(this);

  @override
  DemoInvoiceQueries get invoiceQueries => _invoiceQueries;
  late final _invoiceQueries = _ServerInvoiceQueries(this);
}

class _ServerInvoiceCommands extends DemoInvoiceCommands {
  _ServerInvoiceCommands(this._o) : super(_o);
  final _Server _o;

  /// The receipt path creates the invoice itself; only a call from outside
  /// it is a legacy call.
  bool _issuing = false;

  @override
  Future<String> issueInvoiceWithReceipt(InvoiceIssueCommand command) async {
    _o.issueCalls++;
    _issuing = true;
    try {
      await super.issueInvoiceWithReceipt(command);
    } finally {
      _issuing = false;
    }
    if (!_o.loseAnswer) return 'seeded';
    throw const JsonShapeException(
      'request_invoice_issue_v1',
      'invoice_id',
      'String',
      'null',
    );
  }

  @override
  Future<String> createInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
    String? replacesId,
    bool detailed = false,
    InvoiceKind kind = InvoiceKind.full,
    String buyerReference = '',
    String purchaseOrder = '',
    String correctionReason = '',
  }) {
    if (!_issuing) _o.legacyCalls++;
    return super.createInvoice(
      workspaceId: workspaceId,
      memberId: memberId,
      period: period,
      replacesId: replacesId,
      detailed: detailed,
      kind: kind,
    );
  }
}

class _ServerInvoiceQueries extends DemoInvoiceQueries {
  _ServerInvoiceQueries(this._o) : super(_o);
  final _Server _o;

  @override
  Future<CommandReceipt> invoiceCommandOutcome({
    required String workspaceId,
    required String requestId,
  }) {
    _o.outcomeReads++;
    _o.readIds.add('$workspaceId|$requestId');
    final fail = _o.readFails;
    if (fail != null) throw fail;
    return _o.receiptOnRead != null
        ? Future.value(_o.receiptOnRead)
        : super.invoiceCommandOutcome(
            workspaceId: workspaceId,
            requestId: requestId,
          );
  }
}

InvoiceIssueAttempt _attempt(
  String requestId, {
  String? workspaceId,
  String? replacesId,
}) => InvoiceIssueAttempt(
  workspaceId: workspaceId ?? 'ws-1',
  memberId: 'member-1',
  period: '2026-09',
  requestId: requestId,
  replacesId: replacesId,
);

/// Commits the replacement, then loses the answer.
class _LossyReplace extends FakeInvoiceActionCommands {
  // ignore: use_super_parameters
  _LossyReplace(DemoMoney repo) : super(repo);

  int sends = 0;

  @override
  Future<String> replaceInvoiceOnce(InvoiceIssueCommand c) async {
    sends++;
    await super.replaceInvoiceOnce(c);
    throw const JsonShapeException(
      'create_invoice_replacement_v1',
      'id',
      'String',
      'null',
    );
  }
}

/// An answer that was lost.
CommandUnreached<String> _lost() =>
    CommandUnreached<String>(Defect(StateError('lost')));

void main() {
  late _Server server;
  late InvoiceIssuance issuance;
  setUp(() {
    server = _Server();
    issuance = InvoiceIssuance(server.invoiceCommands, server.invoiceQueries);
  });

  test(
    'a lost answer after the commit is recovered by the request id',
    () async {
      final attempt = _attempt('req-1');
      final unknown = await issuance.issue(attempt);
      expect(unknown, isA<CommandUnreached<String>>());
      final found = await issuance.look(
        attempt,
        unknown as CommandUnreached<String>,
      );
      expect(found, isA<CommandDone<String>>());
      final original = (await server.invoiceQueries.fetchInvoices('ws-1')).single.id;
      expect((found as CommandDone<String>).value, original);
      // Looking twice reads again and never writes again.
      await issuance.look(attempt, unknown);
      expect(server.issueCalls, 1);
      expect(server.legacyCalls, 0);
      expect(server.outcomeReads, 2);
      expect(await server.invoiceQueries.fetchInvoices('ws-1'), hasLength(1));
    },
  );

  test(
    'another request for the same member and month is not this one',
    () async {
      // A different attempt (another actor, another id) already issued it.
      server.loseAnswer = false;
      await server.invoiceCommands.issueInvoiceWithReceipt(
        const InvoiceIssueCommand(
          workspaceId: 'ws-1',
          memberId: 'member-1',
          period: '2026-09',
          requestId: 'someone-else',
        ),
      );
      final unknown = _lost();
      final out = await issuance.look(_attempt('req-2'), unknown);
      expect(out, same(unknown), reason: 'still unknown, the attempt kept');
    },
  );

  test('equal request ids in two workspaces never meet', () async {
    server.loseAnswer = false;
    await server.invoiceCommands.issueInvoiceWithReceipt(
      const InvoiceIssueCommand(
        workspaceId: 'ws-2',
        memberId: 'member-1',
        period: '2026-09',
        requestId: 'same-id',
      ),
    );
    final out = await issuance.look(_attempt('same-id'), _lost());
    expect(out, isA<CommandUnreached<String>>());
    expect(server.readIds.single, 'ws-1|same-id');
  });

  test('pending and declined receipts resolve with their event', () async {
    final attempt = _attempt('req-3');
    final unknown = _lost();
    server.receiptOnRead = const CommandReceipt(
      CommandReceiptState.pending,
      eventId: 'ev-1',
    );
    expect(
      (await issuance.look(attempt, unknown) as CommandHeld<String>).eventId,
      'ev-1',
    );
    server.receiptOnRead = const CommandReceipt(
      CommandReceiptState.refused,
      eventId: 'ev-1',
    );
    final declined =
        await issuance.look(attempt, unknown) as CommandRefused<String>;
    expect(declined.refusal.cause, isA<InvoiceIssueDeclined>());
  });

  test('an unreadable receipt keeps the attempt unknown', () async {
    server.readFails = Exception('offline');
    final out = await issuance.look(_attempt('req-4'), _lost());
    expect(out, isA<CommandUnreached<String>>());
  });

  test('an attempt without a request id keeps the legacy path', () async {
    const attempt = InvoiceIssueAttempt(
      workspaceId: 'ws-1',
      memberId: 'member-1',
      period: '2026-09',
      replacesId: 'inv-x',
    );
    expect(attempt.hasReceipt, isFalse);
    final out = await issuance.issue(attempt);
    expect(server.legacyCalls, 1);
    expect(server.issueCalls, 0);
    expect(out, isA<CommandRefused<String>>()); // unknown replaced invoice
  });

  test(
    'a replacement under a request id is recovered by it after a lost answer',
    () async {
      server.loseAnswer = false;
      final erroneous = await server.invoiceCommands.createInvoice(
        workspaceId: 'ws-1',
        memberId: 'member-1',
        period: '2026-09',
      );
      final lossy = _LossyReplace(server);
      final withActions = InvoiceIssuance(server.invoiceCommands, server.invoiceQueries, lossy);
      final attempt = InvoiceIssueAttempt(
        workspaceId: 'ws-1',
        memberId: 'member-1',
        period: '2026-09',
        replacesId: erroneous,
        correctionReason: 'R2',
        requestId: 'rep-1',
      );
      expect(attempt.hasReceipt, isTrue);
      final out = await withActions.issue(attempt);
      expect(out, isA<CommandUnreached<String>>());
      final found = await withActions.look(
        attempt,
        out as CommandUnreached<String>,
      ) as CommandDone<String>;
      final replacement = server.invoices.firstWhere(
        (i) => i.replacesInvoiceId == erroneous,
      );
      expect(found.value, replacement.id);
      await withActions.look(attempt, out);
      expect(lossy.sends, 1, reason: 'looking never sends again');
      expect(
        server.invoices.where((i) => i.replacesInvoiceId == erroneous),
        hasLength(1),
      );
    },
  );

  test('the pending answer of the receipt path is a hold, not a failure', () {
    expect(
      () => applyOrPending({
        'pending': true,
        'event_id': 'ev-9',
        'replayed': true,
      }),
      throwsA(isA<PendingValidationException>()),
    );
  });

  group('decodeCommandReceipt', () {
    test('every state', () {
      expect(
        decodeCommandReceipt({'state': 'not_observed'}).state,
        CommandReceiptState.notObserved,
      );
      expect(
        decodeCommandReceipt({'state': 'applied', 'invoice_id': 'i'}).invoiceId,
        'i',
      );
      expect(
        decodeCommandReceipt({'state': 'pending', 'event_id': 'e'}).eventId,
        'e',
      );
      expect(
        decodeCommandReceipt({
          'state': 'refused',
          'event_id': 'e',
          'event_status': 'rejected',
        }).state,
        CommandReceiptState.refused,
      );
    });

    test('refuses what the server did not say', () {
      for (final bad in <Object?>[
        null,
        <String, Object?>{},
        {'state': 'done'},
        {'state': 'applied'},
        {'state': 'applied', 'invoice_id': ''},
        {'state': 'pending'},
      ]) {
        expect(
          () => decodeCommandReceipt(bad),
          throwsA(isA<JsonShapeException>()),
          reason: '$bad',
        );
      }
    });
  });
}
