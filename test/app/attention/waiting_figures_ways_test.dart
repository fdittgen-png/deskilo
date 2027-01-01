// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of What needs you are the same whichever way they are read: from the lists the pages read, on a server without the
// figures, and from the figures of a server that counts the same rows. One set of rows for each of the sixteen sources, with
// rows beside them that nobody has to act on.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

import '../../helpers/content_range.dart';
import 'waiting_figures_app.dart';

typedef _Row = Map<String, Object?>;

/// The sources a server without the figures has a list for. It knows no limit of a link, so it has no notice about one.
final _sources = sourcesWithFigure.difference({'supplierLinkLimits', 'customerLinkLimits'});

/// What the server holds when [n] things wait at each source, by the table or the function the app reads. A table gives only
/// the rows its read selects.
Map<String, Object?> _rows(int n) {
  List<_Row> each(int count, _Row Function(int i) row) => [for (var i = 1; i <= count; i++) row(i)];
  _Row inbox(String id, {required String origin, String status = 'received'}) => {
    'id': id,
    'invoice_number': 'R-$id',
    'currency': 'EUR',
    'supplier_name': 'Sender $id',
    'gross_cents': 1200,
    'status': status,
    'document_type': '381',
    'due_date': '2026-12-20',
    'origin': origin,
    'syntax': origin == 'file' ? 'ubl' : null,
  };
  _Row link(int i, String state) => {'link_id': 'link-$i-$state', 'state': state, 'requested_at': '2026-12-0${i}T08:00:00Z'};
  _Row count(int i, String state) => {
    'count_id': 'count-$i-$state',
    'item_id': 'item-$i',
    'location_id': 'place-1',
    'observed': '4',
    'baseline': '5',
    'state': state,
    'author_member_id': 'm-1',
  };
  _Row task(String id, String due, {String state = 'open'}) => {
    'task_id': id,
    'plan_id': 'plan-1',
    'due_on': due,
    'state': state,
    'lines': 2,
    'pending': 2,
  };
  return {
    'members': [
      for (final (id, status) in [('m-0', 'active'), for (var i = 1; i <= n; i++) ('m-$i', 'pending')])
        {
          'id': id,
          'workspace_id': 'ws-1',
          'is_admin': false,
          'is_owner': false,
          'status': status,
          'created_datetime': '2026-12-0${id.substring(2)}T08:00:00Z'.replaceFirst('-00T', '-09T'),
        },
    ],
    // one payment: its records are counted, never the payment, and one that was explained is not counted
    'payment_adjustments_v1': [
      if (n > 0)
        {
          'id': 'pay-1',
          'member_id': 'm-1',
          'provider': 'stripe',
          'reference': 'PAY-1',
          'amount_cents': 5000,
          'currency': 'EUR',
          'status': 'reversed',
          'created_at': '2026-12-01T08:00:00Z',
          'finances': true,
          'records': [
            ...each(n, (i) => {
              'id': 'rec-$i',
              'kind': 'refund',
              'state': 'done',
              'amount_cents': 500,
              'currency': 'EUR',
              'day': '2026-12-0${i + 1}T08:00:00Z',
              'reported_at': '2026-12-09T08:00:00Z',
              'holds': true,
              'waits': true,
            }),
            {'id': 'rec-said', 'kind': 'fee', 'state': 'done', 'reported_at': '2026-12-01T09:00:00Z', 'waits': false},
          ],
        },
    ],
    'purchase_approval_page_v1': {'count': n, 'version': 'v', 'rows': <Object?>[], 'next': null},
    'provider_settlement_reviews': [
      ...each(n, (i) => {'id': 'rev-$i', 'settlement_id': 's-$i', 'reason': 'costs_changed'}),
      {'id': 'rev-0', 'settlement_id': 's-0', 'reason': 'costs_changed', 'handled_at': '2026-12-02T08:00:00Z'},
    ],
    'einvoice_inbox': [
      ...each(n, (i) => inbox('linked-$i', origin: 'linked')),
      ...each(n, (i) => inbox('file-$i', origin: 'file')),
      inbox('in-a-draft', origin: 'linked'),
      inbox('refused', origin: 'file', status: 'rejected'),
    ],
    'purchase_sources': [
      {'source_id': 'in-a-draft', 'purchase_id': 'purchase-1'},
    ],
    'purchase_documents': [
      {'id': 'purchase-1', 'kind': 'bill', 'state': 'draft', 'currency': 'EUR'},
    ],
    'einvoice_deliveries': [
      ...each(n, (i) => {'id': 'arrived-$i', 'state': i.isOdd ? 'waiting' : 'set_aside'}),
      {'id': 'arrived-0', 'state': 'unreadable'},
    ],
    'bank_statements_v1': each(2, (i) => {
      'id': 'bank-$i',
      'format': 'camt053',
      'account': 'A1',
      'currency': 'EUR',
      'statement_ref': '',
      'file_name': '',
      'source_sha256': 'h',
      'period_from': '2026-11-0$i',
      'period_to': '2026-11-30',
      'imported_at': '2026-12-01T08:00:00Z',
      'lines': 9,
      'open': i == 1 ? n : 0,
    }),
    'vat_declarations': [
      for (final (i, status) in [for (var i = 1; i <= n; i++) (i, i.isOdd ? 'draft' : 'prepared'), (8, 'submitted'), (9, 'filed')])
        {
          'id': 'vat-$i',
          'workspace_id': 'ws-1',
          'period_start': '2026-0$i-01',
          'period_end': '2026-0$i-28',
          'status': status,
          'total_net_cents': 100,
          'total_vat_cents': 20,
          'created_at': '2026-12-0${10 - i}T08:00:00Z',
        },
    ],
    // the day of an invoice is the day of its business
    'workspaces': [
      {'id': 'ws-1', 'timezone': 'Europe/Berlin'},
    ],
    // the list is asked for only where an invoice holds such goods
    'invoices': [if (n > 0) {
        'id': 'free-0', 'workspace_id': 'ws-1', 'member_id': 'c-1', 'issuer_member_id': 'm-1', 'number': 'F-0', 'issued_at': '2026-01-20T09:00:00Z',
        'period': '2026-01', 'title': 'Goods', 'total_cents': 3000, 'currency': 'EUR', 'member_name': 'Hafen GmbH', 'member_address': '',
        'workspace_name': 'Atelier', 'workspace_address': '', 'issuer_name': 'Ada', 'signature': '',
        'lines': [
          {'label': 'Mugs', 'amount_cents': 3000, 'commercial': {'schema_version': 1, 'version': 1, 'supply': 'goods', 'line_id': 'l-1', 'tax_facts': {
            'free_of_vat': {'kind': 'union', 'from': 'FR', 'to': 'DE', 'sender': 'business', 'delivered_on': '2026-01-20'}}}},
        ],
      }],
    'goods_proofs_missing_v1': each(n, (i) => {
      'invoice_id': 'free-$i', 'number': 'F-$i', 'customer': 'Hafen GmbH', 'day': '2026-02-10', 'due': true,
    }),
    'accounting_connections_v1': [
      for (final (i, status) in [for (var i = 1; i <= n; i++) (i, 'expired'), (8, 'connected'), (9, 'revoked')])
        {
          'id': 'con-$i',
          'issuer_site_id': 'site-1',
          'target_id': 't-$i',
          'auth_kind': 'token',
          'status': status,
          'revoked_at': i == 9 ? '2026-12-01T08:00:00Z' : null,
        },
    ],
    'rights_requests': [
      for (final (i, status) in [for (var i = 1; i <= n; i++) (i, i.isOdd ? 'received' : 'extended'), (9, 'completed')])
        {
          'id': 'right-$i',
          'kind': 'access',
          'status': status,
          'received_at': '2026-12-0${10 - i}T08:00:00Z',
          'due_on': '2026-12-3${i % 2}',
          'extended_due_on': i.isEven ? '2027-02-01' : null,
        },
    ],
    'billing_party_links_asked_v1': [...each(n, (i) => link(i + 1, 'requested')), link(1, 'confirmed')],
    'party_links_asked_v1': each(n, (i) => link(i + 2, 'requested')),
    'stock_low_v1': {
      'rows': each(n, (i) => {
        'point_id': 'point-$i',
        'item_id': 'item-$i',
        'site_id': 'site-1',
        'on_hand': '0',
        'reorder_point': '5',
        'on_order': '0',
        'in_drafts': '0',
        'promised': '0',
        'unread': 0,
        'since': '2026-12-0${i + 3}T08:00:00Z',
      }),
    },
    'stock_counts_v1': [...each(n, (i) => count(i, 'recorded')), count(1, 'applied')],
    'stock_count_tasks_v1': [
      ...each(n, (i) => task('task-$i', '2026-12-08')),
      task('task-later', '2026-12-20'),
      task('task-done', '2026-12-01', state: 'completed'),
    ],
    'stock_transfers': each(n, (i) => {
      'id': 'transfer-$i',
      'from_location_id': 'place-1',
      'to_location_id': 'place-2',
      'status': i.isOdd ? 'loaded' : 'partly_received',
      'revision': 1,
      'created_datetime': '2026-12-0${i + 4}T08:00:00Z',
      'stock_transfer_lines': <Object?>[],
    }),
    'session_bookings': [
      ...each(n, (i) => {
        'id': 'booking-$i',
        'session_id': 'session-$i',
        'state': 'offered',
        'offered_until': '2026-12-1${i}T18:00:00Z',
      }),
      {'id': 'booking-late', 'session_id': 'session-8', 'state': 'offered', 'offered_until': '2026-12-10T08:00:00Z'},
      {'id': 'booking-mine', 'session_id': 'session-9', 'state': 'booked'},
    ],
  };
}

/// The same rows as the server counts them (the counts and days its own test holds): [n] things wait at each source.
Map<String, Object?> _figures(int n) {
  Object? some(Object? said) => n == 0 ? null : said;
  return {
    'members': {
      'count': n,
      'since': some('2026-12-01T08:00:00+00:00'),
      'waits': {for (var i = 1; i <= n; i++) 'm-$i': '2026-12-0${i}T08:00:00+00:00'},
    },
    'reversals': {'count': n, 'since': some('2026-12-02T08:00:00+00:00')},
    'purchaseApprovals': {'count': n},
    'settlementReviews': {'count': n},
    'linkedInvoices': {
      'count': n,
      if (n == 1)
        'document': {
          'id': 'linked-1',
          'number': 'R-linked-1',
          'supplier_name': 'Sender linked-1',
          'gross_cents': 1200,
          'currency': 'EUR',
          'due_date': '2026-12-20',
          'document_type': '381',
        },
    },
    'eInvoiceInbox': {'count': 2 * n},
    'bankLines': {'count': n},
    'vatReturns': {'count': n, 'since': some('2026-12-0${10 - n}T08:00:00+00:00')},
    'accountingConnections': {'count': n},
    'goodsProofs': {'count': n},
    'rightsRequests': {
      'count': n,
      'since': some('2026-12-0${10 - n}T08:00:00+00:00'),
      'due': some('2026-12-31'),
    },
    'linkRequests': {'count': 2 * n, 'since': some('2026-12-02T08:00:00+00:00')},
    'stockLow': {'count': n, 'since': some('2026-12-04T08:00:00+00:00')},
    'stockCounts': {'count': n},
    'stockCountTasks': {
      'count': n + 1,
      'days': [
        if (n > 0) {'due': '2026-12-08', 'count': n, if (n == 1) 'task': 'task-1'},
        {'due': '2026-12-20', 'count': 1, 'task': 'task-later'},
      ],
    },
    'stockTransfers': {'count': n, 'since': some('2026-12-05T08:00:00+00:00')},
    'placeOffers': {'count': n, 'due': some('2026-12-11T18:00:00+00:00')},
  }.map((source, said) => MapEntry(source, {...said}..removeWhere((_, v) => v == null)));
}

/// A server on which [n] things wait at each source; one without the [figures] gives its lists only. [lapsed] says whether the
/// places it offered are no longer on offer: it counts none of them then, while a list still names them with their time.
SupabaseClient _server(int n, {required bool figures, bool Function()? lapsed}) => SupabaseClient(
  'https://ways.example',
  'sb_publishable_ways',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
  httpClient: MockClient((request) async {
    final asked = request.url.path.split('/').last;
    final missing = asked == 'workspace_waiting_v1' && !figures;
    final body = switch (asked) {
      'workspace_waiting_v1' when figures => {
        'figures': {
          ..._figures(n),
          if (lapsed?.call() ?? false) 'placeOffers': {'count': 0},
        },
        'failed': <String>[],
      },
      'workspace_waiting_v1' => {'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'},
      _ when figures => fail('$asked was asked beside the figures'),
      _ => _rows(n)[asked] ?? fail('the rows say nothing of $asked'),
    };
    return http.Response(
      jsonEncode(body),
      missing ? 404 : 200,
      headers: {'content-type': 'application/json', ...contentRange(body is List ? body.length : 0)},
      request: request,
    );
  }),
);

/// Everything a line says and does, with each time as the instant it is.
Map<String, Object?> _said(Attention line) => {
  'kind': line.kind,
  'subject': line.subject,
  'action': line.action,
  'count': line.count,
  'route': line.route,
  'since': line.waitingSince?.toUtc(),
  'due': line.dueOn?.toUtc(),
  'waits': {for (final MapEntry(:key, :value) in line.waits.entries) key: value?.toUtc()},
  'about': line.about,
  'owed': line.owed,
  'record': line.record,
  'document': line.document,
};

/// A clock a test moves.
class _Moving implements Clock {
  /// What it shows.
  DateTime at = DateTime.utc(2026, 12, 10, 9);

  @override
  DateTime now() => at;
}

void main() {
  for (final figures in [false, true]) {
    test('a place offer that has lapsed is gone when the list is made again, by ${figures ? 'figure' : 'list'}', () async {
      final clock = _Moving();
      final container = openWaiting(
        _server(1, figures: figures, lapsed: () => clock.at.isAfter(DateTime.utc(2026, 12, 11, 18))),
        sources: {'placeOffers', 'reversals'},
        clock: clock,
      );
      expect((await linesBySource(container)).keys, {'placeOffers', 'reversals'});
      clock.at = DateTime.utc(2026, 12, 11, 19);
      // another part of the list changed
      container.invalidate(attentionProvider);
      await waitingSettled();
      expect((await linesBySource(container)).keys, {'reversals'});
    });
  }

  for (final n in [0, 1, 2]) {
    test('the lists and the figures give the same lines where $n wait at each source', () async {
      final byList = await linesBySource(openWaiting(_server(n, figures: false)));
      final byFigure = await linesBySource(openWaiting(_server(n, figures: true)));

      expect(unreadPartsOf([...byList.values, ...byFigure.values]).map((l) => l.subject), isEmpty);
      expect(byList.keys.toSet(), n == 0 ? isEmpty : _sources);
      expect(byFigure.keys.toSet(), byList.keys.toSet());
      for (final source in byList.keys) {
        expect(_said(byFigure[source]!), _said(byList[source]!), reason: source);
      }
    });
  }
}
