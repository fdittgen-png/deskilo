// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of What needs you from the server: what the lines say, how often the server is asked, and which source is read
// again after which change.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/attention_writes.dart';
import 'package:deskilo/core/backend/own_writes.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/realtime/invalidation_map.dart' show kResyncSignal;
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/providers/attention_changes.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/waiting_figures.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

import 'waiting_figures_app.dart';

/// What waits in the business, as the server words it: two of most things.
Map<String, Object?> _figures() => {
  'members': {
    'count': 1,
    'since': '2026-12-01T08:00:00Z',
    'waits': {'m-1': '2026-12-01T08:00:00Z'},
  },
  'reversals': {'count': 2, 'since': '2026-12-02T08:00:00Z'},
  'purchaseApprovals': {'count': 2},
  'settlementReviews': {'count': 2},
  'linkedInvoices': {
    'count': 1,
    'document': {
      'id': 'inv-1',
      'number': 'R-7',
      'supplier_name': 'Sender',
      'gross_cents': 1200,
      'currency': 'EUR',
      'due_date': '2026-12-20',
      'document_type': '381',
    },
  },
  'eInvoiceInbox': {'count': 2},
  'bankLines': {'count': 2},
  'vatReturns': {'count': 2, 'since': '2026-12-03T08:00:00Z'},
  'accountingConnections': {'count': 2},
  'goodsProofs': {'count': 2},
  'rightsRequests': {'count': 2, 'since': '2026-12-04T08:00:00Z', 'due': '2026-12-31'},
  'linkRequests': {'count': 2, 'since': '2026-12-05T08:00:00Z'},
  'supplierLinkLimits': {
    'count': 1,
    'links': [
      {'id': 'link-1', 'subject': 'supplier-1', 'business': 'Atelier Nord'},
    ],
  },
  'customerLinkLimits': {
    'count': 1,
    'links': [
      {'id': 'link-2', 'subject': 'customer-1', 'business': 'Atelier Sud'},
    ],
  },
  // a source of a newer server, which this app never asks for
  'sourceOfTomorrow': {'count': 1, 'things': <Object?>[]},
  'stockLow': {'count': 2, 'since': '2026-12-06T08:00:00Z'},
  'stockCounts': {'count': 2},
  'stockCountTasks': {
    'count': 3,
    'days': [
      {'due': '2026-12-09', 'count': 1, 'task': 'task-1'},
      {'due': '2026-12-11', 'count': 2},
    ],
  },
  'stockTransfers': {'count': 2, 'since': '2026-12-07T08:00:00Z'},
  'placeOffers': {'count': 2, 'due': '2026-12-10T18:00:00Z'},
};

/// Where each of those lines leads and how many it counts.
const _lines = {
  'members': ('/members/m-1', 1),
  'reversals': ('/money/payments', 2),
  'purchaseApprovals': ('/money/purchases/approvals', 2),
  'settlementReviews': ('/payment-config', 2),
  'eInvoiceInbox': ('/einvoice-config', 2),
  'vatReturns': ('/vat-declarations', 2),
  'accountingConnections': ('/money/accounting', 2),
  'rightsRequests': ('/members/privacy', 2),
  'linkRequests': ('/settings/customer-links', 2),
  'supplierLinkLimits': ('/money/suppliers/supplier-1', 1),
  'customerLinkLimits': ('/money/customers?customer=customer-1', 1),
  'stockLow': ('/stock/reorder', 2),
  'stockCounts': ('/stock/counts', 2),
  'stockTransfers': ('/stock/transfers', 2),
};

/// A server that has the figures, or not, and notes what it is asked.
class _Server {
  _Server({this.has = true});

  /// Whether it has the read of the figures.
  final bool has;

  /// Whether it cannot be reached.
  bool gone = false;

  /// What it says waits for whoever asks.
  Map<String, Object?> waits = _figures();

  /// The figures whose answer is held back, oldest first, while a test wants to say when each arrives; null answers at once.
  List<Completer<void>>? held;

  /// The sources it says it could not read.
  final failed = <String>{};

  /// The sources of each read of the figures, in the order they came.
  final reads = <Set<String>>[];

  /// The businesses asked about.
  final businesses = <String>[];

  /// How many other requests came.
  int others = 0;

  late final client = SupabaseClient(
    'https://figures.example',
    'sb_publishable_figures',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: OwnWritesClient(MockClient(_answer)),
  );

  Future<http.Response> _answer(http.Request request) async {
    http.Response said(Object? body, [int status = 200]) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request);
    if (!request.url.path.endsWith('/workspace_waiting_v1')) {
      others++;
      return said(null);
    }
    if (gone) throw http.ClientException('no way to the server');
    final asked = jsonDecode(request.body) as Map<String, dynamic>;
    final only = {for (final s in asked['p_only'] as List) '$s'};
    reads.add(only);
    businesses.add('${asked['p_workspace_id']}');
    if (!has) return said({'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'}, 404);
    final answer = said({
      'figures': {
        for (final MapEntry(:key, :value) in waits.entries)
          if (only.contains(key) && !failed.contains(key)) key: value,
      },
      'failed': [...failed.intersection(only)],
    });
    final turn = Completer<void>();
    if (held case final held?) {
      held.add(turn);
      await turn.future;
    }
    return answer;
  }
}

void main() {
  test('sixteen sources are one request, and every figure says its line', () async {
    final server = _Server();
    final lines = await linesBySource(openWaiting(server.client));

    expect(server.reads, [sourcesWithFigure]);
    expect(server.others, 0);
    expect(lines.keys.toSet(), sourcesWithFigure);
    for (final MapEntry(key: source, value: (route, count)) in _lines.entries) {
      expect((lines[source]!.route, lines[source]!.count), (route, count), reason: source);
    }
    expect(lines['members']!.waits, {'member:m-1': DateTime.utc(2026, 12, 1, 8)});
    expect(lines['rightsRequests']!.dueOn, isNotNull);
    expect(lines['placeOffers']!.dueOn, isNotNull);
    expect(lines['vatReturns']!.waitingSince, isNotNull);
    final invoice = lines['linkedInvoices']!.document!;
    expect((invoice.number, invoice.sender, invoice.total.minor, invoice.isCredit), ('R-7', 'Sender', 1200, true));
    // two of the three tasks are due tomorrow: today there is one, and it opens itself
    expect((lines['stockCountTasks']!.count, lines['stockCountTasks']!.route), (1, '/stock/cycle-counts/task-1'));
  });

  test('a source the server names as failed gives its row, the others stand, and Try again reads that one', () async {
    final server = _Server()..failed.add('stockLow');
    final container = openWaiting(server.client);
    final lines = await container.read(attentionProvider.future);
    expect(unreadPartsOf(lines).map((l) => l.subject), ['stockLow']);
    expect(lines, hasLength(sourcesWithFigure.length));

    server
      ..failed.clear()
      ..reads.clear();
    container.invalidate(waitingFigureProvider((workspaceId: 'ws-1', source: 'stockLow')));
    await waitingSettled();
    expect(server.reads, [
      {'stockLow'},
    ]);
    expect(unreadPartsOf(await container.read(attentionProvider.future)), isEmpty);
  });

  test('a server that cannot be reached is every part not read, never nothing to do', () async {
    final lines = await openWaiting((_Server()..gone = true).client).read(attentionProvider.future);
    expect(unreadPartsOf(lines), hasLength(sourcesWithFigure.length));
  });

  test('a server without the figures is asked once in a session', () async {
    final server = _Server(has: false);
    final container = openWaiting(server.client);
    await container.read(attentionProvider.future);
    expect(server.reads, hasLength(1));
    expect(server.others, greaterThan(0), reason: 'each source read its own list');
    container.invalidate(attentionProvider);
    await waitingSettled();
    final another = openWaiting(server.client);
    await another.read(attentionProvider.future);
    expect(server.reads, hasLength(1));
  });

  test('while the app is filmed no sender comes from the server: the linked invoices read their own list', () async {
    final server = _Server();
    final container = openWaiting(server.client, filmed: true);
    final lines = await container.read(attentionProvider.future);
    expect(server.reads, [sourcesWithFigure.difference({'linkedInvoices'})]);
    expect(lines.where((l) => l.document?.sender == 'Sender'), isEmpty);
  });

  test('another business shows nothing of the one before', () async {
    final server = _Server();
    final container = openWaiting(server.client)..listen(shownAttentionProvider, (_, _) {});
    await container.read(attentionProvider.future);
    container.read(openBusiness.notifier).to('ws-2');
    await container.read(currentWorkspaceProvider.future);
    await container.pump();
    expect(container.read(shownAttentionProvider).value, isNull);
    await waitingSettled();
    expect(server.businesses, ['ws-1', 'ws-2']);
    expect(container.read(shownAttentionProvider).value, isNotEmpty);
  });

  group('another account in the same business', () {
    /// What waits for the second account: one person, and nothing else.
    const theirs = {
      'members': {
        'count': 1,
        'waits': {'m-9': '2026-12-09T08:00:00Z'},
      },
    };

    test('has nothing of the account before shown to it, on the page or on the menu', () async {
      final server = _Server();
      final container = openWaiting(server.client)
        ..listen(shownAttentionProvider, (_, _) {})
        ..listen(attentionMenuCountProvider, (_, _) {});
      await container.read(attentionProvider.future);
      await waitingSettled();
      expect(container.read(attentionMenuCountProvider), sourcesWithFigure.length);

      server
        ..waits = theirs
        ..reads.clear();
      container.read(openAccount.notifier).to('user-2');
      await container.pump();
      expect(container.read(shownAttentionProvider).value, isNull);
      expect(container.read(attentionMenuCountProvider), 0);
      await waitingSettled();
      expect(server.reads, [sourcesWithFigure], reason: 'every figure is asked for the new account, once');
      expect(container.read(shownAttentionProvider).value?.map((l) => l.route), ['/members/m-9']);
      expect(container.read(attentionMenuCountProvider), 1);
    });

    test('is not given the answer the account before was waiting for', () async {
      final held = <Completer<void>>[];
      final server = _Server()..held = held;
      final container = openWaiting(server.client)..listen(shownAttentionProvider, (_, _) {});
      await pumpEventQueue();
      expect(held, hasLength(1));

      server.waits = theirs;
      container.read(openAccount.notifier).to('user-2');
      await waitingSettled();
      expect(held, hasLength(2));
      held.last.complete();
      await pumpEventQueue();
      expect(container.read(shownAttentionProvider).value?.map((l) => l.route), ['/members/m-9']);
      held.first.complete();
      await waitingSettled();
      expect(container.read(shownAttentionProvider).value?.map((l) => l.route), ['/members/m-9']);
    });
  });

  group('after a change', () {
    test('each table reads the sources it touches, in one request', () async {
      final server = _Server();
      final container = openWaiting(server.client);
      await container.read(attentionProvider.future);
      final touched = Provider((ref) => {for (final t in attentionTables) t: sourcesTouchedBy(ref, t)});
      final byTable = container.read(touched);
      expect(byTable['members'], {'members', 'purchaseApprovals', 'placeOffers', 'vatReturns'});
      expect(byTable['payment_intents'], {'reversals'});
      expect(byTable['ledger_entries'], {'bankLines'});
      expect(byTable['events'], {'stockLow'});
      expect(byTable[kResyncSignal], sourcesWithFigure);
      for (final MapEntry(key: table, value: sources) in byTable.entries) {
        server.reads.clear();
        container.invalidate(attentionChangeProvider(table));
        await waitingSettled();
        expect(server.reads, [if (sources.isNotEmpty) sources], reason: table);
      }
    });

    test('a write of any page reaches its sources without a message of the server, and no other', () async {
      final server = _Server();
      final container = openWaiting(server.client);
      await container.read(attentionProvider.future);
      for (final MapEntry(key: source, value: writes) in attentionWrites.entries) {
        if (!sourcesWithFigure.contains(source)) continue;
        // the write that names the fewest sources is this source's own
        Set<String> touchedBy(String w) => {
          for (final MapEntry(:key, :value) in attentionWrites.entries)
            if (sourcesWithFigure.contains(key) && value.contains(w)) key,
        };
        final own = writes.reduce((a, b) => touchedBy(b).length < touchedBy(a).length ? b : a);
        server.reads.clear();
        await server.client.rpc<Object?>(own);
        await waitingSettled();
        expect(server.reads, [touchedBy(own)], reason: '$source after $own');
      }
      server.reads.clear();
      await server.client.rpc<Object?>('deskilo_schema_version');
      await waitingSettled();
      expect(server.reads, isEmpty, reason: 'a function that writes nothing of theirs');
    });

    test('several changes close together are one request, and a write that failed is read after too', () async {
      final server = _Server();
      final container = openWaiting(server.client);
      await container.read(attentionProvider.future);
      server.reads.clear();
      container.invalidate(attentionChangeProvider('payment_intents'));
      await server.client.rpc<Object?>('stock_transfer_receive_v1');
      final lost = ownWrites.tell('POST', Uri.parse('https://x/rest/v1/rpc/save_vat_declaration'), Future<void>.error('lost'));
      await expectLater(lost, throwsA('lost'));
      await waitingSettled();
      expect(server.reads, [
        // goods received may end what was low
        {'reversals', 'stockTransfers', 'stockLow', 'vatReturns'},
      ]);
    });
  });
}
