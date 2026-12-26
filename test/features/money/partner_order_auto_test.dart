// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a linked business sends is taken over by itself where that is switched on: how the app reads the setting, and the
// rules of the Demo, which are the server's.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _terms = CounterpartTerms(
  reference: 'PO-1',
  currency: 'EUR',
  netCents: 9000,
  lines: [CounterpartLine(id: 'l1', description: 'Oak desk', quantity: 1, unitPriceCents: 9000)],
);

/// The setting as a link's row of the server says it.
LinkAutoAccept? _read(Map<String, Object?> json) => LinkAutoAccept.of(JsonReader.of(json, context: 'test'));

/// Two linked businesses; [refuses] makes the document of whoever accepts fail.
FakeCounterpartRepository _shared({bool refuses = false, bool confirmed = true, bool Function()? ended}) => FakeCounterpartRepository(
  names: (id) => id,
  clock: () => DateTime.utc(2026, 12, 26),
  me: (_) => 'Nora Vidal',
  linkOf: (workspaceId, linkId) => ended?.call() ?? false ? null : switch ((workspaceId, linkId)) {
    ('seller', 'customer') => (partnerId: 'buyer', side: CounterpartSide.seller, confirmed: confirmed),
    ('buyer', 'supplier') => (partnerId: 'seller', side: CounterpartSide.buyer, confirmed: confirmed),
    _ => null,
  },
  documentOf: (_, _, _) => (partners: {'seller', 'buyer'}, revision: 1, terms: _terms, services: const <String>{}),
  make: (_, proposal, _) async {
    if (refuses) throw const PostgrestException(message: 'refused', code: DkCode.dkq19);
    final kind = proposal.origin == CounterpartKind.purchaseOrder ? CounterpartKind.salesOrder : CounterpartKind.purchaseOrder;
    return (kind: kind, documentId: 'made');
  },
);

/// Sends [kind] from [from] to [to]; what the receiver then reads of it.
Future<Counterpart> _send(FakeCounterpartRepository shared, String from, String to, CounterpartKind kind) async {
  await shared.propose(from, kind, 'doc-${kind.wire}', partnerId: to, revision: 1, requestId: 'r-${kind.wire}');
  return (await shared.of(to))!.first;
}

void main() {
  test('a link says since when and by whom; off, or on a server that does not know it, it says nothing', () {
    final on = _read({'auto_accept': true, 'auto_accept_since': '2026-12-26T10:00:00Z', 'auto_accept_by': 'Nora Vidal'});
    expect((on?.since, on?.by), (DateTime.utc(2026, 12, 26, 10), 'Nora Vidal'));
    expect(_read({'auto_accept': false}), isNull);
    expect(_read({}), isNull);
  });

  test('each side takes over the orders of the other, marked for itself alone', () async {
    final shared = _shared();
    await shared.setAutoAccept('seller', 'customer', on: true, requestId: 'a');
    await shared.setAutoAccept('buyer', 'supplier', on: true, requestId: 'b');
    final sold = await _send(shared, 'buyer', 'seller', CounterpartKind.purchaseOrder);
    expect((sold.state, sold.automatic), (CounterpartState.linked, true));
    expect(sold.documents, {CounterpartKind.salesOrder: 'made'});
    expect((await shared.of('buyer'))!.first.automatic, isFalse);
    final bought = await _send(shared, 'seller', 'buyer', CounterpartKind.salesOrder);
    expect((bought.state, bought.automatic), (CounterpartState.linked, true));
  });

  test('a quote waits for a person, and so does what is refused; the sender is told nothing', () async {
    final shared = _shared();
    await shared.setAutoAccept('buyer', 'supplier', on: true, requestId: 'a');
    expect((await _send(shared, 'seller', 'buyer', CounterpartKind.quote)).state, CounterpartState.proposed);
    final refusing = _shared(refuses: true);
    await refusing.setAutoAccept('seller', 'customer', on: true, requestId: 'a');
    final waits = await _send(refusing, 'buyer', 'seller', CounterpartKind.purchaseOrder);
    expect((waits.state, waits.automatic, waits.canAnswer), (CounterpartState.proposed, false, true));
  });

  test('the setting ends with its link: what comes by another link waits for a person', () async {
    var ended = false;
    final shared = _shared(ended: () => ended);
    await shared.setAutoAccept('seller', 'customer', on: true, requestId: 'a');
    ended = true;
    expect((await _send(shared, 'buyer', 'seller', CounterpartKind.purchaseOrder)).state, CounterpartState.proposed);
  });

  test('it is switched on at a confirmed link of one\'s own only, and off again', () async {
    final asked = _shared(confirmed: false);
    Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));
    await expectLater(asked.setAutoAccept('seller', 'customer', on: true, requestId: 'a'), refused(DkCode.dkq22));
    await expectLater(asked.setAutoAccept('buyer', 'customer', on: true, requestId: 'a'), refused(DkCode.dkq01));
    expect(await asked.setAutoAccept('seller', 'customer', on: false, requestId: 'a'), isNull);
    final shared = _shared();
    final on = await shared.setAutoAccept('seller', 'customer', on: true, requestId: 'a');
    expect((on?.by, shared.autoAcceptOf('customer')), ('Nora Vidal', on));
    await shared.setAutoAccept('seller', 'customer', on: false, requestId: 'b');
    expect((await _send(shared, 'buyer', 'seller', CounterpartKind.purchaseOrder)).state, CounterpartState.proposed);
  });
}
