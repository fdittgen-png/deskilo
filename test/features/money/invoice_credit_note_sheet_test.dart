// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The credit note of an issued standalone invoice from its More menu, on a phone
// (390), a tablet (768) and a desktop window (1440): the entries, then the check
// with the server's amounts, without which nothing is issued; offered while a line has
// something left and the feature is on, never beside Cancel once credited; the
// quantities are bounded before anything is sent; a refusal is worded; and a
// lost answer is looked for, then the same lines go again under the SAME
// request id, which the server answers with the credit note already made.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/application/issue_credit_note.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page_parts.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_session.dart';

Map<String, Object?> _snapshot(
  String lineId,
  String quantity,
  int gross, {
  String credits = '',
}) => {
  'kind': 'goods',
  'label': 'Mugs',
  'amount_cents': gross,
  'vat_percent': 0,
  'vat_category': 'S',
  'commercial': {
    'version': 1,
    'line_id': lineId,
    if (credits.isNotEmpty) 'credits_line_id': credits,
    'quantity': quantity,
    'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
    'unit_price': {
      'amount': '12',
      'currency': 'EUR',
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '$gross',
      'tax_minor': '0',
      'gross_minor': '$gross',
      'rule': 'half_up_per_line',
    },
  },
};

Invoice _invoice(
  String id,
  List<Map<String, Object?>> lines, {
  String? creditOf,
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
  source: 'standalone',
  creditOfInvoiceId: creditOf,
);

final _sale = _invoice('1', [_snapshot('l-1', '3', 3600)]);

Receivable _receivable() => Receivable(
  invoiceId: '1',
  customerId: 'exemple',
  customerName: 'SASU Exemple',
  number: 'F-1',
  currency: 'EUR',
  totalMinor: 3600,
  openMinor: 3600,
  issuedOn: DateTime(2026, 11, 30),
  stage: ReceivableStage.open,
  dueOn: DateTime(2026, 12, 30),
);

/// The server's figures of one mug of three, with what is left to pay.
CreditNotePreview _figures({int due = 224000, int back = 0}) => CreditNotePreview(
  netCents: 100000,
  vatCents: 20000,
  totalCents: 120000,
  currency: 'EUR',
  stillDueCents: due,
  refundDueCents: back,
  hasGoods: true,
  goodsPlaces: const [(id: 'p-1', name: 'Main store')],
);

StockPlaceConfig _place(String id, String name, {bool active = true, bool virtual = false}) => StockPlaceConfig(
  id: id,
  revision: 1,
  kind: virtual ? 'loss' : 'site',
  code: id.toUpperCase(),
  name: name,
  barcode: null,
  parentId: null,
  active: active,
  virtual: virtual,
);

class _Commands implements StandaloneInvoiceCommands {
  final List<String> sent = [];

  /// The credit notes that exist, by the request that made them: as on the
  /// server, a request sent again makes no second one.
  final Set<String> issued = {};
  final List<String> reasons = [];
  final List<CreditNoteGoods?> goodsSent = [];
  final List<CreditNoteGoods?> goodsAsked = [];
  Object? failWith;
  Object? previewFailsWith;

  /// While set, an answer comes only once the test completes it.
  Completer<void>? heldBack;
  CreditNotePreview figures = _figures();

  @override
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) async {
    goodsAsked.add(goods);
    final e = previewFailsWith;
    if (e != null) Error.throwWithStackTrace(e, StackTrace.current);
    return figures;
  }

  @override
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  }) async {
    reasons.add(reason ?? '');
    goodsSent.add(goods);
    sent.add(
      '$requestId|${lines.map((l) => '${l.lineId}:${l.quantity}').join(',')}',
    );
    if (heldBack case final wait?) await wait.future;
    final e = failWith;
    if (e != null) Error.throwWithStackTrace(e, StackTrace.current);
    issued.add(requestId);
    return StandaloneIssued(
      invoiceId: 'cn-1',
      number: 'AV-0001',
      replayed: sent.length > 1,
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

/// The server stopped the statement and undid it.
const _stopped = PostgrestException(message: 'canceling statement due to statement timeout', code: PgCode.queryCanceled);

/// Reads whose server stops the look for a receipt.
class _StoppedLook extends Fake implements InvoiceQueries {
  @override
  Future<CommandReceipt> invoiceCommandOutcome({required String workspaceId, required String requestId}) async => throw _stopped;
}

const _sizes = {
  'phone': Size(390, 1200),
  'tablet': Size(768, 1100),
  'desktop': Size(1440, 1000),
};

Future<_Commands> _pump(
  WidgetTester tester,
  Size size, {
  List<Invoice>? invoices,
  bool featureOn = true,
  Locale? locale,
  bool Function()? placesFail,
  TestSession? session,
}) async {
  final signedIn = session ?? TestSession();
  final commands = _Commands();
  await pumpApp(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topRight,
        // Another shell holds the page from 1000 px on, as in the app: a window
        // that crosses it builds the page anew.
        child: LayoutBuilder(
          builder: (context, room) => KeyedSubtree(
            key: ValueKey(room.maxWidth >= 1000),
            child: InvoiceMoreMenu(invoice: _sale, receivable: _receivable()),
          ),
        ),
      ),
    ),
    size: size,
    locale: locale ?? const Locale('en'),
    overrides: [
      ...standardTestOverrides(),
      signedIn.override,
      invoiceMatchesProvider.overrideWith((ref) async => const {}),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
      invoiceTransmissionsProvider.overrideWith((ref) async => const {}),
      invoiceRemindersProvider.overrideWith((ref) async => const {}),
      invoicesProvider.overrideWith((ref) async => invoices ?? [_sale]),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        if (featureOn) WorkspaceFeature.invoiceCreditNotes,
      }),
      stockPlaceConfigsProvider('ws-1').overrideWith(
        (ref) async => placesFail?.call() ?? false ? throw StateError('places') : [
          _place('p-1', 'Main store'),
          _place('p-2', 'Repairs'),
          _place('p-3', 'Old store', active: false),
          _place('p-4', 'Losses', virtual: true),
        ],
      ),
      creditNoteIssuanceProvider.overrideWithValue(
        CreditNoteIssuance(commands, DemoMoney().invoiceQueries),
      ),
    ],
  );
  signedIn.follow(ProviderScope.containerOf(tester.element(find.byType(InvoiceMoreMenu))));
  await _frames(tester);
  await _tap(tester, 'invoice-page-more');
  return commands;
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('invoice-more-credit-note')));
  await tester.pumpAndSettle();
}

/// Chooses the reason [code] from the list.
Future<void> _reason(WidgetTester tester, String code) async {
  await _tap(tester, 'invoice-credit-reason');
  await tester.tap(find.byKey(ValueKey('invoice-credit-reason-$code')).last);
  await tester.pumpAndSettle();
}

/// Turns the tablet to [size]; the page under the open sheet is replaced.
Future<void> _turn(WidgetTester tester, Size size) async {
  final page = tester.element(find.byType(InvoiceMoreMenu, skipOffstage: false));
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await _frames(tester);
  expect(page.mounted, isFalse, reason: 'the page beneath was built anew');
}

/// Presses the control under [key], brought into sight first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// From the opened entries to the check: one mug, for [reason].
Future<void> _toCheck(WidgetTester tester, {String reason = 'wrong_item'}) async {
  await tester.enterText(_qty, '1');
  await _reason(tester, reason);
  await _tap(tester, 'invoice-credit-check');
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey('invoice-credit-submit')),
  );
  await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
  await tester.pumpAndSettle();
}

/// A few frames, for a screen with a mark that keeps turning.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _qty = find.byKey(const ValueKey('invoice-credit-qty-l-1'));

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('on a $name', () {
      testWidgets(
        'one of three mugs is credited: the line, sent once, and the credit note named',
        (tester) async {
          final commands = await _pump(tester, size);
          expect(
            find.byKey(const ValueKey('invoice-more-cancel')),
            findsOneWidget,
          );
          await _openSheet(tester);
          expect(find.text('Credit note for F-1'), findsOneWidget);
          expect(find.textContaining('up to 3 pc'), findsOneWidget);
          await _toCheck(tester);
          expect(commands.sent, isEmpty);
          expect(find.text('Check the credit note for F-1'), findsOneWidget);
          expect(find.text('Mugs: 1 pc'), findsOneWidget);
          expect(find.text('Reason for the credit note: Wrong item'), findsOneWidget);
          expect(find.text('The goods go back to Main store'), findsOneWidget);
          expect(find.textContaining('1,000.00'), findsOneWidget);
          expect(find.textContaining('200.00'), findsWidgets);
          expect(find.textContaining('1,200.00'), findsOneWidget);
          expect(find.text('Still to pay after it'), findsOneWidget);
          expect(find.textContaining('2,240.00'), findsOneWidget);
          for (final (key, label, amount) in [
            ('total', 'Total', '1,200.00'),
            ('due', 'Still to pay after it', '2,240.00'),
          ]) {
            final read = tester.getSemantics(find.byKey(ValueKey('invoice-credit-check-$key'))).label;
            expect(read, allOf(startsWith(label), contains(amount)), reason: 'an amount is read with its label');
          }
          expect(find.text('To pay back'), findsNothing);
          final lines = tester.getRect(find.byKey(const ValueKey('invoice-credit-check-lines')));
          final amounts = tester.getRect(find.byKey(const ValueKey('invoice-credit-check-amounts')));
          if (size.width < 600) {
            expect(amounts.top, greaterThanOrEqualTo(lines.bottom));
          } else {
            expect(amounts.left, greaterThanOrEqualTo(lines.right));
            expect(amounts.top, lines.top);
          }
          await _submit(tester);
          expect(commands.sent, hasLength(1));
          expect(commands.sent.single, endsWith('|l-1:1'));
          expect(commands.reasons.single, 'wrong_item');
          expect(commands.goodsSent.single, const CreditNoteGoods(CreditGoodsTo.origin));
          expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
        },
      );

      testWidgets(
        'more than is left is refused before anything is sent; "everything left" fills it',
        (tester) async {
          final commands = await _pump(tester, size);
          await _openSheet(tester);
          await tester.enterText(_qty, '4');
          await _tap(tester, 'invoice-credit-check');
          expect(find.text('Choose a reason.'), findsOneWidget);
          expect(commands.goodsAsked, isEmpty);
          expect(
            find.text('At most 3 pc can still be credited.'),
            findsOneWidget,
          );
          expect(commands.sent, isEmpty);
          await tester.tap(find.byKey(const ValueKey('invoice-credit-all')));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<TextField>(
                  find.descendant(of: _qty, matching: find.byType(TextField)),
                )
                .controller!
                .text,
            '3',
          );
        },
      );

      testWidgets(
        'a refusal is worded: the invoice was marked erroneous meanwhile',
        (tester) async {
          final commands = await _pump(tester, size);
          commands.failWith = const PostgrestException(
            message: 'invoice already voided',
            code: DkCode.dki03,
            details: '{"reason": "voided"}',
          );
          await _openSheet(tester);
          await _toCheck(tester);
          await _submit(tester);
          expect(commands.goodsAsked, hasLength(3), reason: 'the figures are read afresh');
          expect(
            find.text(
              'This invoice was marked erroneous meanwhile, so it can no longer be credited.',
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'a lost answer is looked for first, then the same lines go once more under the same request',
        (tester) async {
          final commands = await _pump(tester, size);
          commands.failWith = const JsonShapeException(
            'rpc',
            'invoice_id',
            'String',
            'null',
          );
          await _openSheet(tester);
          await _toCheck(tester);
          // the sheet keeps its saving mark turning under the dialog: step the frames
          await tester.ensureVisible(
            find.byKey(const ValueKey('invoice-credit-submit')),
          );
          await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
          await _frames(tester);
          // only looking is offered; the receipt is not there yet
          await tester.tap(
            find.byKey(const ValueKey('invoice-action-check-again')),
          );
          await _frames(tester);
          expect(
            find.byKey(const ValueKey('invoice-action-unknown-close')),
            findsOneWidget,
          );
          await tester.tap(
            find.byKey(const ValueKey('invoice-action-unknown-close')),
          );
          await tester.pumpAndSettle();
          expect(
            find.textContaining(
              'Sending the same lines again never credits twice.',
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('invoice-credit-change')),
            findsNothing,
            reason: 'nothing is changed until the answer is known',
          );
          commands.failWith = null;
          await _submit(tester);
          expect(commands.sent, hasLength(2));
          expect(
            commands.sent.first,
            commands.sent.last,
            reason: 'the same request id and lines',
          );
          expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
        },
      );

      testWidgets('the sheet\'s controls are labelled targets of 48', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, size);
        await _openSheet(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    });
  }

  testWidgets(
    'a credited invoice offers the rest, never Cancel beside its credit notes',
    (tester) async {
      final credit = _invoice('2', [
        _snapshot('c-1', '1', -1200, credits: 'l-1'),
      ], creditOf: '1');
      await _pump(tester, _sizes['phone']!, invoices: [_sale, credit]);
      expect(find.byKey(const ValueKey('invoice-more-cancel')), findsNothing);
      await _openSheet(tester);
      expect(find.textContaining('up to 2 pc'), findsOneWidget);
    },
  );

  testWidgets('a credit note is sent once: its entries stay as sent until the answer is there', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    await _openSheet(tester);
    await _toCheck(tester);
    commands.heldBack = Completer<void>();
    await tester.ensureVisible(find.byKey(const ValueKey('invoice-credit-submit')));
    await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
    await _frames(tester);
    expect(commands.sent, hasLength(1));
    // Change, the system's back and the space beside the sheet lead nowhere
    await tester.tap(find.byKey(const ValueKey('invoice-credit-change')), warnIfMissed: false);
    await _frames(tester);
    expect(find.text('Check the credit note for F-1'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _frames(tester);
    await tester.tapAt(const Offset(10, 10));
    await _frames(tester);
    expect(find.text('Check the credit note for F-1'), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-credit-check')), findsNothing);
    commands.heldBack!.complete();
    await tester.pumpAndSettle();
    expect(commands.sent, hasLength(1));
    expect({for (final s in commands.sent) s.split('|').first}, hasLength(1));
    expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-credit-submit')), findsNothing);
  });

  testWidgets('a tablet turned in both steps issues once what was entered', (tester) async {
    final commands = await _pump(tester, const Size(800, 1280));
    await _openSheet(tester);
    await tester.enterText(_qty, '2');
    await _reason(tester, 'wrong_item');
    await _turn(tester, const Size(1280, 800));
    expect(tester.widget<EditableText>(find.descendant(of: _qty, matching: find.byType(EditableText))).controller.text, '2');
    await _tap(tester, 'invoice-credit-check');
    expect(find.text('Check the credit note for F-1'), findsOneWidget);
    await _turn(tester, const Size(800, 1280));
    await _submit(tester);
    expect(commands.sent, hasLength(1));
    expect(commands.sent.single.split('|').last, 'l-1:2');
    expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
  });

  testWidgets('a tablet turned while the answer is unknown tries again under the same request', (tester) async {
    final commands = await _pump(tester, const Size(800, 1280));
    commands.failWith = const JsonShapeException('rpc', 'invoice_id', 'String', 'null');
    await _openSheet(tester);
    await _toCheck(tester);
    await _turn(tester, const Size(1280, 800));
    await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
    await _frames(tester);
    await _tap(tester, 'invoice-action-unknown-close');
    await _turn(tester, const Size(800, 1280));
    commands.failWith = null;
    await _submit(tester);
    expect(commands.sent, hasLength(2));
    expect(commands.sent.toSet(), hasLength(1), reason: 'the same request id and lines');
    expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
  });

  testWidgets('a server that stopped (57014) issued nothing: the check stays, and the same request issues one credit note', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    commands.failWith = _stopped;
    await _openSheet(tester);
    await _toCheck(tester);
    await _submit(tester);
    expect(find.text('The server was too slow and stopped. Nothing was saved. Try again.'), findsOneWidget);
    expect(find.textContaining('can no longer be credited'), findsNothing);
    expect(find.textContaining('it is not known whether'), findsNothing);
    expect(find.byKey(const ValueKey('invoice-action-check-again')), findsNothing, reason: 'there is nothing to look for');
    expect(find.text('Check the credit note for F-1'), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-credit-change')), findsOneWidget, reason: 'nothing is outstanding');
    commands.failWith = null;
    await _submit(tester);
    expect(commands.sent, hasLength(2));
    expect(commands.sent.toSet(), hasLength(1), reason: 'the same request id and lines');
    expect(commands.issued, hasLength(1), reason: 'one credit note');
    expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
  });

  testWidgets('after a server that stopped, the entries are as they were typed', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    commands.failWith = _stopped;
    await _openSheet(tester);
    await _toCheck(tester);
    await _submit(tester);
    await _tap(tester, 'invoice-credit-change');
    expect(tester.widget<TextField>(find.descendant(of: _qty, matching: find.byType(TextField))).controller!.text, '1');
  });

  testWidgets('a server that stopped the second attempt does not settle the first, whose answer was lost', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    commands.failWith = const JsonShapeException('rpc', 'invoice_id', 'String', 'null');
    await _openSheet(tester);
    await _toCheck(tester);
    for (final failure in [commands.failWith!, _stopped]) {
      commands.failWith = failure;
      await tester.ensureVisible(find.byKey(const ValueKey('invoice-credit-submit')));
      await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
      await _frames(tester);
      await tester.tap(find.byKey(const ValueKey('invoice-action-unknown-close')));
      await _frames(tester);
      expect(find.textContaining('it is not known whether'), findsOneWidget);
      expect(find.textContaining('Nothing was saved'), findsNothing);
    }
    expect(commands.sent.toSet(), hasLength(1), reason: 'the same request id and lines');
  });

  test('a server that stopped the look for a credit note says nothing of the credit note', () async {
    const attempt = CreditNoteAttempt(workspaceId: 'ws-1', invoiceId: '1', requestId: 'r-1', lines: []);
    const lost = CommandUnreached<StandaloneIssued>(TransportFailure('lost'));
    final looked = await CreditNoteIssuance(_Commands(), _StoppedLook()).look(attempt, lost);
    expect((looked as CommandUnreached<StandaloneIssued>).nothingDone, isFalse);
  });

  testWidgets('places that could not be read are said, and read again', (tester) async {
    var fail = true;
    await _pump(tester, _sizes['phone']!, placesFail: () => fail);
    await _openSheet(tester);
    await _tap(tester, 'invoice-credit-goods-place');
    expect(find.byKey(const ValueKey('invoice-credit-places-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-credit-place')), findsNothing);
    fail = false;
    await _tap(tester, 'invoice-credit-places-retry');
    expect(find.byKey(const ValueKey('invoice-credit-place')), findsOneWidget);
  });

  testWidgets('closed while the answer is unknown, the same credit note is offered again under its request', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    commands.failWith = const JsonShapeException('rpc', 'invoice_id', 'String', 'null');
    await _openSheet(tester);
    await _toCheck(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('invoice-credit-submit')));
    await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('invoice-action-unknown-close')));
    await _frames(tester);
    await _tap(tester, 'form-sheet-cancel');
    await _tap(tester, 'invoice-page-more');
    await _openSheet(tester);
    expect(find.text('Check the credit note for F-1'), findsOneWidget);
    commands.failWith = null;
    await _submit(tester);
    expect(commands.sent, hasLength(2));
    expect(commands.sent.toSet(), hasLength(1), reason: 'the same request id and lines');
  });

  for (final same in [true, false]) {
    testWidgets('an unanswered credit note belongs to the account that sent it: '
        '${same ? 'the session read again goes on with it' : 'another account starts anew'}', (tester) async {
      final session = TestSession();
      final commands = await _pump(tester, _sizes['phone']!, session: session);
      commands.failWith = const JsonShapeException('rpc', 'invoice_id', 'String', 'null');
      await _openSheet(tester);
      await _toCheck(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('invoice-credit-submit')));
      await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
      await _frames(tester);
      await tester.tap(find.byKey(const ValueKey('invoice-action-unknown-close')));
      await _frames(tester);
      await _tap(tester, 'form-sheet-cancel');
      if (same) {
        ProviderScope.containerOf(tester.element(find.byType(InvoiceMoreMenu))).invalidate(authStateProvider);
      } else {
        session.signIn('user-2');
      }
      await tester.pumpAndSettle();
      commands.failWith = null;
      await _tap(tester, 'invoice-page-more');
      await _openSheet(tester);
      if (!same) {
        expect(tester.widget<EditableText>(find.descendant(of: _qty, matching: find.byType(EditableText))).controller.text, isEmpty);
        await _toCheck(tester);
      }
      await _submit(tester);
      expect(commands.sent, hasLength(2));
      expect({for (final s in commands.sent) s.split('|').first}, hasLength(same ? 1 : 2));
    });
  }

  testWidgets('another account signed in under the open check: no credit note is sent', (tester) async {
    final session = TestSession();
    final commands = await _pump(tester, _sizes['phone']!, session: session);
    await _openSheet(tester);
    await _toCheck(tester);
    session.signIn('user-2');
    await _frames(tester);
    await _submit(tester);
    expect(commands.sent, isEmpty);
    expect(find.textContaining('Nothing was sent: the account that opened this form'), findsOneWidget);
  });

  testWidgets('damaged goods stay with the customer unless chosen otherwise by hand', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    await _openSheet(tester);
    await _toCheck(tester, reason: 'damaged');
    expect(find.text('The customer keeps the goods'), findsOneWidget);
    await _tap(tester, 'invoice-credit-change');
    expect(find.text('1'), findsOneWidget, reason: 'what was typed is kept');
    await _tap(tester, 'invoice-credit-goods-place');
    await _tap(tester, 'invoice-credit-check');
    expect(find.text('Choose a place.'), findsWidgets);
    await _tap(tester, 'invoice-credit-place');
    expect(find.textContaining('Old store'), findsNothing);
    expect(find.textContaining('Losses'), findsNothing);
    await tester.tap(find.textContaining('Repairs').last);
    await tester.pumpAndSettle();
    await _reason(tester, 'wrong_item');
    await _reason(tester, 'damaged');
    await _tap(tester, 'invoice-credit-check');
    expect(find.textContaining('The goods go to '), findsOneWidget);
    await _submit(tester);
    expect(commands.goodsSent.single, const CreditNoteGoods(CreditGoodsTo.place, placeId: 'p-2'));
  });

  testWidgets('a reason of one\'s own needs its words, and is sent as written', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    await _openSheet(tester);
    await _toCheck(tester, reason: 'other');
    expect(find.text('Write the reason in your own words.'), findsOneWidget);
    expect(commands.goodsAsked, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('invoice-credit-reason-note')), 'Two mugs too many');
    await _tap(tester, 'invoice-credit-check');
    expect(find.text('Reason for the credit note: Two mugs too many'), findsOneWidget);
    await _submit(tester);
    expect(commands.reasons.single, 'Two mugs too many');
  });

  testWidgets('without the figures there is no check, and nothing is issued', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    commands.previewFailsWith = const JsonShapeException('rpc', 'net_cents', 'int', 'null');
    await _openSheet(tester);
    await _toCheck(tester);
    expect(find.textContaining('The amounts could not be read'), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-credit-submit')), findsNothing);
    commands.previewFailsWith = null;
    await _tap(tester, 'invoice-credit-check');
    // the figures fail once more, right before the issue
    commands.previewFailsWith = const JsonShapeException('rpc', 'net_cents', 'int', 'null');
    await _submit(tester);
    expect(find.byKey(const ValueKey('invoice-credit-check-amounts')), findsNothing);
    expect(commands.sent, isEmpty);
  });

  testWidgets('amounts that changed meanwhile are shown again before anything is issued', (tester) async {
    final commands = await _pump(tester, _sizes['phone']!);
    await _openSheet(tester);
    await _toCheck(tester);
    commands.figures = _figures(due: 0, back: 120000);
    await _submit(tester);
    expect(find.textContaining('The amounts have changed meanwhile'), findsOneWidget);
    expect(find.text('To pay back'), findsOneWidget);
    expect(find.text('Still to pay after it'), findsNothing);
    expect(commands.sent, isEmpty);
    await _submit(tester);
    expect(commands.sent, hasLength(1));
  });

  for (final changed in [false, true]) {
    testWidgets('amounts read again after a failure are checked once more, '
        '${changed ? 'and a change is said' : 'and no change is said where there is none'}', (tester) async {
      final commands = await _pump(tester, _sizes['phone']!);
      await _openSheet(tester);
      await _toCheck(tester);
      commands.previewFailsWith = const JsonShapeException('rpc', 'net_cents', 'int', 'null');
      await _submit(tester);
      expect(find.textContaining('The amounts could not be read'), findsOneWidget);
      commands.previewFailsWith = null;
      if (changed) commands.figures = _figures(due: 0, back: 120000);
      await _submit(tester);
      expect(find.byKey(const ValueKey('invoice-credit-check-amounts')), findsOneWidget);
      expect(find.textContaining('have changed meanwhile'), changed ? findsOneWidget : findsNothing);
      expect(find.textContaining('Nothing was issued yet'), changed ? findsNothing : findsOneWidget);
      expect(commands.sent, isEmpty);
      await _submit(tester);
      expect(commands.sent, hasLength(1));
    });
  }

  testWidgets('switched off, the owner switches credit notes on from the entry and goes on', (tester) async {
    final business = await _pumpOff(tester, {WorkspacePermission.workspaceSettings}, flags: {'standaloneInvoicing': true});
    expect(find.text('Credit notes are switched off'), findsOneWidget);
    await _tap(tester, 'credit-notes-off-switch');
    expect(business.workspaces.single.featureFlags[WorkspaceFeature.invoiceCreditNotes.dbKey], isTrue);
    expect(find.text('Credit note for F-1'), findsOneWidget);
  });

  testWidgets('switched off with what they need, one question names both and one yes goes on', (tester) async {
    final business = await _pumpOff(tester, {WorkspacePermission.workspaceSettings});
    expect(find.byKey(const ValueKey('credit-notes-off-dialog')), findsNothing);
    expect(find.textContaining('This switches on 2 functions.'), findsOneWidget);
    await _tap(tester, 'feature-switch-on-confirm');
    expect(business.workspaces.single.featureFlags[WorkspaceFeature.invoiceCreditNotes.dbKey], isTrue);
    expect(business.workspaces.single.featureFlags[WorkspaceFeature.standaloneInvoicing.dbKey], isTrue);
    expect(find.text('Credit note for F-1'), findsOneWidget);
  });

  testWidgets('switched off, someone who may not switch it on is told who can', (tester) async {
    final business = await _pumpOff(tester, {WorkspacePermission.issueInvoices});
    expect(find.textContaining('The owner of the business can switch credit notes on'), findsOneWidget);
    expect(find.byKey(const ValueKey('credit-notes-off-switch')), findsNothing);
    await _tap(tester, 'credit-notes-off-close');
    expect(business.workspaces.single.featureFlags[WorkspaceFeature.invoiceCreditNotes.dbKey], isNot(isTrue));
    expect(find.text('Credit note for F-1'), findsNothing);
  });

  for (final language in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('no label of the two steps is cut on a phone in $language', (tester) async {
      await _pump(tester, _sizes['phone']!, locale: Locale(language));
      await _openSheet(tester);
      _expectUncut(tester);
      await _toCheck(tester, reason: 'damaged');
      _expectUncut(tester);
      expect(tester.takeException(), isNull);
    });
  }
}

/// Pumps the menu over a business whose stored features decide, credit notes
/// off and [flags] chosen, for someone with [permissions]; the entry leads to [switchCreditNotesOn].
Future<FakeWorkspaceRepository> _pumpOff(
  WidgetTester tester,
  Set<WorkspacePermission> permissions, {
  Map<String, bool> flags = const {},
}) async {
  final business = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  final commands = _Commands();
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          ref.watch(currentWorkspaceProvider);
          return InvoiceMoreMenu(invoice: _sale, receivable: _receivable());
        },
      ),
    ),
    size: _sizes['phone'],
    overrides: [
      ...standardTestOverrides(workspace: business),
      myPermissionsProvider.overrideWithValue(permissions),
      invoiceMatchesProvider.overrideWith((ref) async => const {}),
      invoicesProvider.overrideWith((ref) async => [_sale]),
      creditNoteIssuanceProvider.overrideWithValue(
        CreditNoteIssuance(commands, DemoMoney().invoiceQueries),
      ),
    ],
  );
  await _frames(tester);
  await _tap(tester, 'invoice-page-more');
  expect(find.text('Issue a credit note (switched off)'), findsOneWidget);
  await _openSheet(tester);
  return business;
}

/// Every text on screen shows all of its words.
void _expectUncut(WidgetTester tester) {
  for (final e in find.byType(RichText).evaluate()) {
    final box = e.renderObject;
    if (box is RenderParagraph) {
      expect(box.didExceedMaxLines, isFalse, reason: box.text.toPlainText());
    }
  }
}
