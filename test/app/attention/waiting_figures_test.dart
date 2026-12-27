// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of What needs you from the server: what the lines say, how often the server is asked, and which source is read
// again after which change.
import 'dart:convert';

import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/app/attention_writes.dart';
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/backend/own_writes.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/privacy/recording_providers.dart' show recordingPrivacyProvider;
import 'package:deskilo/core/realtime/invalidation_map.dart' show kResyncSignal;
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/data/supabase_waiting_figures.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_changes.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/waiting_figures.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

import '../../helpers/test_workspace_context.dart';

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
  'rightsRequests': {'count': 2, 'since': '2026-12-04T08:00:00Z', 'due': '2026-12-31'},
  'linkRequests': {'count': 2, 'since': '2026-12-05T08:00:00Z'},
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
    return said({
      'figures': {
        for (final MapEntry(:key, :value) in _figures().entries)
          if (only.contains(key) && !failed.contains(key)) key: value,
      },
      'failed': [...failed.intersection(only)],
    });
  }
}

/// The open business, which a test may change.
class _Business extends Notifier<String> {
  @override
  String build() => 'ws-1';

  /// Opens the business [id].
  void open(String id) => state = id;
}

final _business = NotifierProvider<_Business, String>(_Business.new);

/// The sixteen sources of the app that have a figure, held as a page holds them.
ProviderContainer _open(_Server server, {bool filmed = false}) {
  final app = ProviderContainer(
    overrides: [...attentionFromFeatures, recordingPrivacyProvider.overrideWithValue(filmed)],
  );
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      attentionSourcesProvider.overrideWithValue([
        for (final s in app.read(attentionSourcesProvider))
          if (attentionWrites.containsKey(s.id)) s,
      ]),
      attentionTablesProvider.overrideWithValue(app.read(attentionTablesProvider)),
      attentionWritesProvider.overrideWithValue(app.read(attentionWritesProvider)),
      sourcesReadByListProvider.overrideWithValue(app.read(sourcesReadByListProvider)),
      invalidationLookupProvider.overrideWithValue(invalidationFor),
      waitingFiguresProvider.overrideWithValue(SupabaseWaitingFigures(server.client)),
      clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))),
      testContextClients(client: server.client),
      currentWorkspaceProvider.overrideWith(
        (ref) async => Workspace(
          id: ref.watch(_business),
          name: 'Space',
          countryCode: 'FR',
          currencyCode: 'EUR',
          timezone: 'Europe/Paris',
          inviteCode: '',
        ),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      testReadyWorkspaceContext(),
    ],
  );
  app.dispose();
  addTearDown(container.dispose);
  container.listen(attentionProvider, (_, _) {});
  return container;
}

/// Lets the reads gathered after a change go out and answer.
Future<void> _settled() async {
  await Future<void>.delayed(waitingFiguresTogether + const Duration(milliseconds: 50));
  await pumpEventQueue();
}

/// The lines the list has now, by their source.
Future<Map<String, Attention>> _bySource(ProviderContainer container) async => {
  for (final line in await container.read(attentionProvider.future)) line.source: line,
};

void main() {
  test('sixteen sources are one request, and every figure says its line', () async {
    final server = _Server();
    final lines = await _bySource(_open(server));

    expect(server.reads, [attentionWrites.keys.toSet()]);
    expect(server.others, 0);
    expect(lines.keys.toSet(), attentionWrites.keys.toSet());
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
    final container = _open(server);
    final lines = await container.read(attentionProvider.future);
    expect(unreadPartsOf(lines).map((l) => l.subject), ['stockLow']);
    expect(lines, hasLength(attentionWrites.length));

    server
      ..failed.clear()
      ..reads.clear();
    container.invalidate(waitingFigureProvider((workspaceId: 'ws-1', source: 'stockLow')));
    await _settled();
    expect(server.reads, [
      {'stockLow'},
    ]);
    expect(unreadPartsOf(await container.read(attentionProvider.future)), isEmpty);
  });

  test('a server that cannot be reached is every part not read, never nothing to do', () async {
    final lines = await _open(_Server()..gone = true).read(attentionProvider.future);
    expect(unreadPartsOf(lines), hasLength(attentionWrites.length));
  });

  test('a server without the figures is asked once in a session', () async {
    final server = _Server(has: false);
    final container = _open(server);
    await container.read(attentionProvider.future);
    expect(server.reads, hasLength(1));
    expect(server.others, greaterThan(0), reason: 'each source read its own list');
    container.invalidate(attentionProvider);
    await _settled();
    final another = _open(server);
    await another.read(attentionProvider.future);
    expect(server.reads, hasLength(1));
  });

  test('while the app is filmed no sender comes from the server: the linked invoices read their own list', () async {
    final server = _Server();
    final container = _open(server, filmed: true);
    final lines = await container.read(attentionProvider.future);
    expect(server.reads, [attentionWrites.keys.toSet().difference({'linkedInvoices'})]);
    expect(lines.where((l) => l.document?.sender == 'Sender'), isEmpty);
  });

  test('another business shows nothing of the one before', () async {
    final server = _Server();
    final container = _open(server)..listen(shownAttentionProvider, (_, _) {});
    await container.read(attentionProvider.future);
    container.read(_business.notifier).open('ws-2');
    await container.read(currentWorkspaceProvider.future);
    await container.pump();
    expect(container.read(shownAttentionProvider).value, isNull);
    await _settled();
    expect(server.businesses, ['ws-1', 'ws-2']);
    expect(container.read(shownAttentionProvider).value, isNotEmpty);
  });

  group('after a change', () {
    test('each table reads the sources it touches, in one request', () async {
      final server = _Server();
      final container = _open(server);
      await container.read(attentionProvider.future);
      final touched = Provider((ref) => {for (final t in attentionTables) t: sourcesTouchedBy(ref, t)});
      final byTable = container.read(touched);
      expect(byTable['members'], {'members', 'purchaseApprovals', 'placeOffers', 'vatReturns'});
      expect(byTable['payment_intents'], {'reversals'});
      expect(byTable['ledger_entries'], {'bankLines'});
      expect(byTable['events'], {'stockLow'});
      expect(byTable[kResyncSignal], attentionWrites.keys.toSet());
      for (final MapEntry(key: table, value: sources) in byTable.entries) {
        server.reads.clear();
        container.invalidate(attentionChangeProvider(table));
        await _settled();
        expect(server.reads, [if (sources.isNotEmpty) sources], reason: table);
      }
    });

    test('a write of any page reaches its sources without a message of the server, and no other', () async {
      final server = _Server();
      final container = _open(server);
      await container.read(attentionProvider.future);
      for (final MapEntry(key: source, value: writes) in attentionWrites.entries) {
        // the write that names the fewest sources is this source's own
        Set<String> touchedBy(String w) => {
          for (final MapEntry(:key, :value) in attentionWrites.entries)
            if (value.contains(w)) key,
        };
        final own = writes.reduce((a, b) => touchedBy(b).length < touchedBy(a).length ? b : a);
        server.reads.clear();
        await server.client.rpc<Object?>(own);
        await _settled();
        expect(server.reads, [touchedBy(own)], reason: '$source after $own');
      }
      server.reads.clear();
      await server.client.rpc<Object?>('deskilo_schema_version');
      await _settled();
      expect(server.reads, isEmpty, reason: 'a function that writes nothing of theirs');
    });

    test('several changes close together are one request, and a write that failed is read after too', () async {
      final server = _Server();
      final container = _open(server);
      await container.read(attentionProvider.future);
      server.reads.clear();
      container.invalidate(attentionChangeProvider('payment_intents'));
      await server.client.rpc<Object?>('stock_transfer_receive_v1');
      final lost = ownWrites.tell('POST', Uri.parse('https://x/rest/v1/rpc/save_vat_declaration'), Future<void>.error('lost'));
      await expectLater(lost, throwsA('lost'));
      await _settled();
      expect(server.reads, [
        // goods received may end what was low
        {'reversals', 'stockTransfers', 'stockLow', 'vatReturns'},
      ]);
    });
  });
}
