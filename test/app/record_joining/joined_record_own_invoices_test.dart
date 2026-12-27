// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer record was joined into the membership of Anna, who has no right to read the customers: her own finances page
// lists the invoices of both, although the joined record is not among the members she can read.
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_overview.dart';
import 'package:deskilo/features/money/presentation/widgets/my_invoices_list.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Her membership, and the customer record that was joined into it.
const _me = 'member-1', _joined = 'customer-anna';

/// An invoice issued to the record [memberId].
Invoice _invoice(String id, String memberId) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: memberId,
  number: id.toUpperCase(),
  issuedAt: DateTime.utc(2026, 9),
  title: 'Invoice',
  lines: const [],
  totalCents: 1000,
  currency: 'EUR',
  memberName: 'Anna',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
);

/// The invoices of her own finances page; [admin] gives her the rights of one who reads the customers.
Future<void> _open(WidgetTester tester, FakeWorkspaceRepository space, {bool admin = false}) async {
  space
    ..myMember = space.myMember.copyWith(isAdmin: admin, isOwner: admin)
    ..joinedInto[_joined] = _me;
  await pumpApp(
    tester,
    const Scaffold(
      body: SingleChildScrollView(
        child: MyInvoicesList(
          memberId: _me,
          exposure: InvoiceExposure(open: [], overdue: [], dueCents: 0, currency: 'EUR', termDays: 30),
        ),
      ),
    ),
    overrides: [
      ...standardTestOverrides(workspace: space),
      invoicesProvider.overrideWith((ref) async => [_invoice('own', _me), _invoice('old', _joined), _invoice('other', 'd')]),
    ],
  );
  await tester.pumpAndSettle();
}

/// The line of the invoice [id].
Finder _row(String id) => find.byKey(ValueKey('my-invoice-$id'));

void main() {
  testWidgets('a member without a right to the customers finds the invoice of their joined record', (tester) async {
    await _open(tester, FakeWorkspaceRepository.withWorkspace());
    expect(_row('own'), findsOneWidget);
    expect(_row('old'), findsOneWidget);
    expect(_row('other'), findsNothing);
  });

  testWidgets('whoever reads the customers has them from the members and asks nothing more', (tester) async {
    final space = _Asked();
    await _open(tester, space, admin: true);
    expect(_row('old'), findsOneWidget);
    expect(space.asked, 0);
  });

  testWidgets('a failed question leaves the own invoices, is in the trace, and is asked again with the members', (tester) async {
    final space = _Asked()..fails = true;
    TraceLogger.instance.clear().ignore();
    await _open(tester, space);
    expect((_row('own').evaluate().length, _row('old').evaluate().length, space.asked), (1, 0, 1));
    expect(
      [for (final entry in TraceLogger.instance.entries) entry.message],
      contains('the records joined into my own were not read'),
    );
    space.fails = false;
    ProviderScope.containerOf(tester.element(find.byType(MyInvoicesList))).invalidate(workspaceMembersProvider);
    await tester.pumpAndSettle();
    expect((_row('own').evaluate().length, _row('old').evaluate().length, space.asked), (1, 1, 2));
  });

  group('the server', () {
    /// What the repository of the app makes of [answer], and what it asked.
    Future<(JoinedRecords, String)> ask(int status, Object? answer) async {
      var asked = '';
      final client = SupabaseClient('http://localhost', 'k', httpClient: MockClient((request) async {
        asked = '${request.url.path} ${request.body}';
        return Response(jsonEncode(answer), status, headers: const {'content-type': 'application/json'}, request: request);
      }));
      return (await SupabaseWorkspaceRepository(client).fetchMyJoinedRecords('ws-1'), asked);
    }

    test('names each record with the one it was joined into', () async {
      final (read, asked) = await ask(200, [{'record_id': 'b', 'joined_into': 'a'}, {'record_id': 'c', 'joined_into': 'b'}]);
      expect(asked, '/rest/v1/rpc/my_joined_records_v1 {"p_workspace":"ws-1"}');
      expect(read.recordsOf('a'), {'a', 'b', 'c'});
    });

    test('from before the question names none, and a refusal is none of that', () async {
      final (read, _) = await ask(404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'});
      expect(read, JoinedRecords.none);
      await expectLater(ask(403, {'code': PgCode.insufficientPrivilege, 'message': 'permission denied'}), throwsA(isA<PostgrestException>()));
    });
  });
}

/// A business that counts how often it is asked for the person's own joined records, and can fail to answer.
class _Asked extends FakeWorkspaceRepository {
  _Asked() : super.withWorkspace();

  int asked = 0;
  bool fails = false;

  @override
  Future<JoinedRecords> fetchMyJoinedRecords(String workspaceId) {
    asked++;
    return fails ? Future.error(const SocketException('no route')) : super.fetchMyJoinedRecords(workspaceId);
  }
}
