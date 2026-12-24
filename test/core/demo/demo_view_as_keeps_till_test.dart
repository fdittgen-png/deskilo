// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "View as" changes who looks, never what the till did: a shift one person opened is still open for the next, with the
// sale in the book and its cash in the drawer, while who may read the drawer's amount is asked of the person looking.
@Timeout(Duration(seconds: 45))
library;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_visit.dart';

const _ws = demoFirstSpaceId;
const _front = 'demo-till-front';

/// The float every shift of these tests opens with, in minor units.
const _float = 10000;

/// Opens the shift of the front till as the person of [container]; the session's id.
Future<String> _open(ProviderContainer container, String request) async {
  final opened = await container
      .read(tillDrawerPortProvider)
      .openSession(_ws, requestId: request, tillId: _front, floatMinor: _float);
  return opened.sessionId;
}

/// One litre of oat milk sold for cash on the front till by the person of [container]: the receipt and what it cost.
Future<({String receipt, int gross})> _sell(ProviderContainer container, String request) async {
  final till = container.read(tillPortProvider);
  final draft = await till.draft(
    _ws,
    requestId: '$request-draft',
    lines: const [TillLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '1', unit: 'l')],
    header: const TillDraftHeader(tillId: _front),
  );
  await till.finalize(
    _ws,
    requestId: '$request-paid',
    receiptId: draft.receiptId,
    expectedRevision: draft.revision,
    tenders: [TillTender(kind: 'cash', amountMinor: draft.totals.grossMinor)],
  );
  return (receipt: draft.receiptId, gross: draft.totals.grossMinor);
}

/// The front till as the person of [container] finds it.
Future<DrawerTill> _till(ProviderContainer container) async =>
    (await container.read(tillDrawerPortProvider).tills(_ws)).firstWhere((t) => t.id == _front);

void main() {
  test('a sale the owner made is in the book, its shift is open and its cash is in the drawer', () async {
    final visit = DemoVisit();
    final owner = await visit.lookAs(DemoPersona.owner);
    final session = await _open(owner, 'req-open');
    final sold = await _sell(owner, 'req-sale');

    // the administrator reads the book first: no port of the till is read before it
    final admin = await visit.lookAs(DemoPersona.admin);
    final book = await admin.read(counterBookPortProvider).book(_ws);
    expect(book.receipts.where((r) => r.id == sold.receipt).map((r) => r.state), ['finalized']);
    // and sells on into the same shift
    final next = await _sell(admin, 'req-next');

    final again = await visit.lookAs(DemoPersona.owner);
    final found = (await _till(again)).session;
    expect(found?.id, session, reason: 'the shift is still open');
    expect(found?.openedByMemberId, DemoPersona.owner.memberId);
    final cash = await again.read(tillDrawerPortProvider).expected(_ws, sessionId: session);
    expect(cash.cashSalesMinor, sold.gross + next.gross);
    expect(cash.expectedMinor, _float + sold.gross + next.gross);
  });

  test('an open shift cannot be opened a second time by the next person', () async {
    final visit = DemoVisit();
    await _open(await visit.lookAs(DemoPersona.owner), 'req-open');

    final admin = await visit.lookAs(DemoPersona.admin);
    await expectLater(
      _open(admin, 'req-again'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkl12)),
    );
  });

  test('who may read the amount of an open drawer is asked of the person looking', () async {
    final visit = DemoVisit();
    final session = await _open(await visit.lookAs(DemoPersona.owner), 'req-open');

    final member = await visit.lookAs(DemoPersona.member);
    await expectLater(
      member.read(tillDrawerPortProvider).expected(_ws, sessionId: session),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01)),
    );
    final owner = await visit.lookAs(DemoPersona.owner);
    expect((await owner.read(tillDrawerPortProvider).expected(_ws, sessionId: session)).expectedMinor, _float);
  });

  test('a Demo started over has a till of its own', () async {
    final visit = DemoVisit();
    await _open(await visit.lookAs(DemoPersona.owner), 'req-open');

    expect((await _till(await visit.startOver())).session, isNull);
  });
}
