// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A planned expense that waits for its member is read from the server and
// stands on the Money page. The demonstration never sends this read, so these
// tests go through the repository of the server, against a stand-in that
// refuses a joined read exactly where the contract leaves it a choice. A read
// that fails is said on the page, with a way to try again.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_expense_repository.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/money_face.dart';
import 'package:deskilo/features/money/providers/expense_schedule_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/screens/money_faces.dart';
import '../../helpers/screens/money_screen.dart' show pumpMoney;
import '../../lint/joined_reads.dart';

/// A stand-in for the server that knows one planned expense of the member. It
/// answers a joined read as the server does: several relations and no name is
/// a refusal, the joined row stands under the alias or the table, and a filter
/// has to start with that same word.
class _ExpenseServer {
  final _relations = ContractRelations.fromContract(File('assets/instance/contract.txt').readAsStringSync());

  /// The reads of the occurrences, as they were sent.
  final reads = <Uri>[];

  /// While true the occurrences are refused.
  bool refuses = false;

  /// The app's client of this server. No sign-in is kept fresh: its timer would
  /// outlive a page test.
  late final client = SupabaseClient(
    'http://localhost:54321',
    'anon',
    httpClient: MockClient(_answer),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  /// The repository of the app in front of this server.
  late final repository = SupabaseExpenseRepository(client);

  Future<http.Response> _answer(http.Request request) async {
    http.Response answer(int status, Object? body) => http.Response(jsonEncode(body), status, request: request, headers: {
      'content-type': 'application/json',
      // The first page is counted by the server.
      'content-range': body is List && body.isNotEmpty ? '0-${body.length - 1}/${body.length}' : '*/0',
    });
    expect(request.url.pathSegments.last, 'expense_occurrences');
    reads.add(request.url);
    if (refuses) return answer(403, {'code': PgCode.insufficientPrivilege, 'message': 'permission denied'});
    final query = request.url.queryParameters;
    final join = joinedTables(query['select']!).single;
    final found = _relations.found('expense_occurrences', join);
    if (found.length > 1) return answer(300, {'message': 'more than one relationship was found'});
    if (found.isEmpty) return answer(400, {'code': PgCode.pgrstNoRelationship, 'message': 'no relationship was found'});
    if (query['${join.key}.origin'] != 'eq.member_outlay') return answer(400, {'message': 'the filter names no joined table'});
    return answer(200, [
      {
        'id': 'occ-1',
        'schedule_id': 'schedule-1',
        'workspace_id': 'ws-1',
        'member_id': 'member-1',
        'due_on': '2026-08-01',
        'amount_cents': 3999,
        'status': 'awaiting_member',
        join.key: {'title': 'Internet', 'amount_cents': 3999, 'origin': 'member_outlay'},
      },
    ]);
  }
}

void main() {
  late _ExpenseServer server;
  // The client is made and let go outside the page tests, whose clock stands
  // still: there its closing would never end.
  setUp(() => server = _ExpenseServer()..client);
  tearDown(() => server.client.dispose());

  /// The planned expenses, read from [server].
  Override fromServer() =>
      expenseOccurrencesProvider.overrideWith((ref, workspaceId) => server.repository.fetchExpenseOccurrences(workspaceId));

  /// Opens the Money page as one column. A failed read is asked again by the
  /// person alone.
  Future<void> open(WidgetTester tester) =>
      pumpMoney(tester, extraOverrides: [fromServer()], retry: (_, _) => null);

  test('the read names the relation that carries the business, and the answer is read whole', () async {
    final due = (await server.repository.fetchExpenseOccurrences('ws-1')).single;
    final query = server.reads.single.queryParameters;
    expect(
      query['select'],
      '*,expense_schedules!expense_occurrences_schedule_id_same_workspace!inner(title,amount_cents,origin)',
    );
    expect(query['expense_schedules.origin'], 'eq.member_outlay');
    expect(query['workspace_id'], 'eq.ws-1');
    expect((due.id, due.scheduleTitle, due.scheduledAmountCents), ('occ-1', 'Internet', 3999));
    expect((due.memberId, due.status), ('member-1', OccurrenceStatus.awaitingMember));
  });

  testWidgets('a due expense stands on the Money page of its member', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('occurrence-occ-1')), findsOneWidget);
    expect(find.textContaining('Internet'), findsWidgets);
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
  });

  testWidgets('a failed read is said on the page, the rest stays, and Try again brings the expense', (tester) async {
    server.refuses = true;
    await open(tester);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.text('SCHEDULED EXPENSES AWAITING YOU'), findsOneWidget);
    expect(find.byKey(const ValueKey('occurrence-occ-1')), findsNothing);
    expect(find.byKey(const ValueKey('scheduled-expenses-button'), skipOffstage: false), findsOneWidget,
        reason: 'the page keeps its other content');

    // Asked again while the server still refuses: the page keeps saying it.
    await tester.tap(find.byKey(const ValueKey('occurrences-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(server.reads, hasLength(2));

    server.refuses = false;
    await tester.tap(find.byKey(const ValueKey('occurrences-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
    expect(find.byKey(const ValueKey('occurrence-occ-1')), findsOneWidget);
  });

  for (final (name, size) in const [('phone', Size(320, 800)), ('desk', Size(1440, 1000))]) {
    testWidgets('on the Payments face of a $name the failure and the expense stand in the same place', (tester) async {
      server.refuses = true;
      await pumpFaces(tester, size: size, extraOverrides: [fromServer()], retry: (_, _) => null);
      await face(tester, MoneyFace.payments);
      final retry = find.byKey(const ValueKey('occurrences-retry'));
      expect(retry, findsOneWidget);

      server.refuses = false;
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(find.byKey(const ValueKey('occurrence-occ-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
