// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1848 — a read is complete whatever the server's row cap is. A server
// capped at 2 rows answers a 500-row page with 2: under "a short page is
// the end" the third reservation — the one that occupies the seat — was
// never read, and the seat drew as free. Now the server's own count of the
// rows or an empty page ends the read, every row arrives exactly once, a
// second-page failure fails the read (never a shorter list), and the ceiling
// still stops a runaway.
import 'dart:convert';

import 'package:deskilo/core/data/paged_fetch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/content_range.dart';

/// A server holding [rows] in their (total) order, answering at most
/// [cap] rows per request, recording each request.
class _CappedServer {
  _CappedServer(this.rows, {this.cap = 2, this.failAtCall});
  final List<Map<String, dynamic>> rows;
  final int cap;
  final int? failAtCall;
  final requests = <(int, int)>[];

  Future<List<Map<String, dynamic>>> page(int from, int to) async {
    requests.add((from, to));
    if (failAtCall == requests.length) throw StateError('connection lost');
    final end = [
      to + 1,
      from + cap,
      rows.length,
    ].reduce((a, b) => a < b ? a : b);
    return from >= rows.length ? const [] : rows.sublist(from, end);
  }
}

List<Map<String, dynamic>> _reservations(int n) => [
  // Equal starts on purpose: the order is total only with the id.
  for (var i = 0; i < n; i++)
    {'id': 'r$i', 'starts_at': '2026-10-01T09:00:00Z'},
];

void main() {
  test(
    'cap 2, page 500, three overlapping reservations: all three, once',
    () async {
      final server = _CappedServer(_reservations(3));
      final rows = await fetchPages(table: 'reservations', page: server.page);
      expect([for (final r in rows) r['id']], ['r0', 'r1', 'r2']);
      expect(server.requests, [
        (0, 499),
        (2, 501),
        (3, 502),
      ], reason: 'each page starts after the rows actually returned');
    },
  );

  test('no rows: one request, an empty read', () async {
    final server = _CappedServer(const []);
    expect(await fetchPages(table: 't', page: server.page), isEmpty);
    expect(server.requests, hasLength(1));
  });

  test('a cap above the page size: full pages, then the empty end', () async {
    final server = _CappedServer(_reservations(4), cap: 1000);
    final rows = await fetchPages(table: 't', page: server.page, pageSize: 2);
    expect(rows, hasLength(4));
    expect(server.requests, [(0, 1), (2, 3), (4, 5)]);
  });

  test(
    'a failure on a later page fails the read, never a shorter list',
    () async {
      final server = _CappedServer(_reservations(3), failAtCall: 2);
      await expectLater(
        fetchPages(table: 't', page: server.page),
        throwsA(isA<StateError>()),
      );
    },
  );

  test('the ceiling stops a read that never ends', () async {
    final server = _CappedServer(_reservations(10));
    await expectLater(
      fetchPages(table: 'reservations', page: server.page, maxRows: 4),
      throwsA(isA<ExportTooLargeException>()),
    );
  });

  test('#2011 — ids are sent in bounded chunks, every id exactly once', () {
    final ids = [for (var i = 0; i < 250; i++) 'id$i'];
    final chunks = chunked(ids);
    expect([for (final c in chunks) c.length], [100, 100, 50]);
    expect(chunks.expand((c) => c).toList(), ids);
    expect(chunked(const []), isEmpty);
  });

  group('the first page brings the count of all rows', () {
    late List<http.Request> asked;
    late int closed;

    /// Reads a table of [rows] rows, with a closing count, from a server that
    /// sends at most [cap] of them in one answer.
    Future<List<Map<String, dynamic>>> read(int rows, {int cap = 1000}) {
      final client = SupabaseClient(
        'http://localhost',
        'anon',
        httpClient: MockClient((request) async {
          asked.add(request);
          final query = request.url.queryParameters;
          final offset = int.parse(query['offset'] ?? '0');
          final limit = int.parse(query['limit']!);
          final n = (rows - offset).clamp(0, limit < cap ? limit : cap);
          return http.Response(
            jsonEncode([
              for (var i = offset; i < offset + n; i++) {'id': 'r$i'},
            ]),
            200,
            headers: {
              'content-type': 'application/json',
              ...contentRange(n, offset: offset, total: rows),
            },
            request: request,
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      return fetchAllPages(
        table: 'desks',
        build: () => client.from('desks').select('id').order('id'),
        count: () async {
          closed++;
          return rows;
        },
      );
    }

    setUp(() {
      asked = [];
      closed = 0;
    });

    for (final rows in [0, 3]) {
      test('a list of $rows rows takes one request', () async {
        expect(await read(rows), hasLength(rows));
        expect(asked, hasLength(1));
        expect(closed, 0, reason: 'one answer is one moment: its count closes it');
      });
    }

    test('a server that sends two rows at most: all three, in two requests', () async {
      final rows = await read(3, cap: 2);
      expect([for (final r in rows) r['id']], ['r0', 'r1', 'r2']);
      expect([for (final r in asked) r.url.queryParameters['offset']], ['0', '2']);
      expect(closed, 1, reason: 'a change between two answers is still noticed');
    });
  });

  group('a window that changes while it is read (#1848)', () {
    test('a row repeated across pages is read again, then exact', () async {
      var round = 0;
      final stable = _reservations(3);
      Future<List<Map<String, dynamic>>> page(int from, int to) async {
        // First pass: a delete shifted the offsets, so r1 comes twice.
        final source = round == 0
            ? [stable[0], stable[1], stable[1]]
            : stable;
        return from >= source.length
            ? const []
            : source.sublist(from, (from + 2).clamp(0, source.length));
      }

      final rows = await fetchPages(
        table: 'reservations',
        page: (f, t) async {
          final r = await page(f, t);
          if (r.isEmpty) round = round == 0 ? 1 : round;
          return r;
        },
        count: () async => 3,
      );
      expect([for (final r in rows) r['id']], ['r0', 'r1', 'r2']);
    });

    test('a count that never agrees is refused as incomplete', () async {
      final server = _CappedServer(_reservations(3));
      await expectLater(
        fetchPages(
            table: 'reservations', page: server.page, count: () async => 4),
        throwsA(isA<IncompleteReadException>()),
      );
    });
  });
}
