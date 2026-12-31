// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a bill asks of the sending service while it is issued, counted at the client. The service is asked one thing
// then: whether this business has a platform that sends (`config`), so that what the platform will need is told before
// the number is taken. Nothing is sent. A bill to a private person, a bill of a country with no channel, and any bill
// with sending off ask nothing; a business customer with sending on is asked for as before, and what the app does not
// know never counts as no.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/backend/operation_context.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/core/vat/tax_reference_snapshot.dart';
import 'package:deskilo/features/money/data/supabase_einvoice_transmissions.dart';
import 'package:deskilo/features/money/domain/einvoice_channel_check.dart';
import 'package:deskilo/features/money/domain/invoice_issue_draft.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_flow.dart';
import 'package:deskilo/features/money/presentation/issue_judgement.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

import '../../helpers/pump_app.dart';
import '../../helpers/real_async.dart';

const _ws = 'ws-1';

/// The server of one business, and what it was asked: the actions of the sending service, and the database's functions.
class _Server {
  _Server({this.stored = true, this.statusFails = false, this.serviceFails = false});

  /// Whether the business stored the access of a platform: sending is on.
  final bool stored;

  /// Whether the database refuses to say so.
  final bool statusFails;

  /// Whether the sending service is out of order.
  final bool serviceFails;

  final service = <String>[];
  final database = <String>[];

  late final client = SupabaseClient(
    'https://dev.invalid',
    'test-public-key',
    httpClient: MockClient(_answer),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  Future<http.Response> _answer(http.Request r) async {
    http.Response say(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: r);
    if (r.url.path.endsWith('/functions/v1/send-e-invoice')) {
      service.add((jsonDecode(r.body) as Map)['action'] as String);
      if (serviceFails) return http.Response('down', 503, request: r);
      return say({'configured': stored, 'provider': stored ? 'peppol' : 'generic', 'missing': <String>[]});
    }
    database.add(r.url.pathSegments.last);
    if (statusFails) return say({'code': DkCode.dkn01, 'message': 'no'}, 400);
    return say({'configured': stored, 'provider': 'peppol', 'fields': <String, Object?>{}, 'secrets_set': <String>[]});
  }
}

/// The dry run of each issue: nothing missing, sold from [country].
class _Drafts implements InvoiceIssueDrafts {
  const _Drafts(this.country, {this.sending});
  final String country;

  /// What the server says of the business's sending platform; null is a server of before, which says nothing of it.
  final bool? sending;

  @override
  Future<IssueDraft> issueDraft({
    required String workspaceId,
    required String memberId,
    required String period,
    InvoiceKind kind = InvoiceKind.full,
    String? replacesId,
    String correctionReason = '',
  }) async => IssueDraft.fromAnswer({
    'missing': const <String>[],
    'parties': {
      'seller': {'name': 'Hof', 'country': country},
      'buyer': {'name': memberId, 'country': country},
    },
    'sending_in_use': ?sending,
  });
}

/// The context of a business whose tax reference is read.
class _Context extends Fake implements WorkspaceContext {
  @override
  TaxReferenceSnapshot get taxReference => TaxReferenceSnapshot(ActiveTaxReference.current);
}

/// A customer who said to be a `business` or a `consumer`, or said nothing.
Member _customer(String id, String? capacity) => Member(
  id: id,
  workspaceId: _ws,
  userId: 'u-$id',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
  customerCapacity: capacity,
);

/// The business, which says of its customers who say nothing that they are [most].
Workspace _business(String country, String most) => Workspace(
  id: _ws,
  name: 'Hof',
  countryCode: country,
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'X',
  invoiceLegal: {if (most.isNotEmpty) 'customer_capacity': most},
);

/// Builds the client of [server] on the real clock: it reads its answers in an isolate, which the test's clock never
/// lets answer.
Future<void> _connect(WidgetTester tester, _Server server) => tester.runAsync(() async => server.client);

/// Whoever sets up the platform, and whoever only issues.
const _owner = {WorkspacePermission.issueInvoices, WorkspacePermission.manageIntegrations};
const _issuer = {WorkspacePermission.issueInvoices};

/// One business as the app reads it, its bills judged and its sending service asked over [server].
List<Override> _app(
  _Server server, {
  required FutureOr<List<Member>> Function() members,
  Set<WorkspacePermission> rights = _owner,
  String country = 'FR',
  String most = '',
  bool? sending,
}) => [
  invoiceIssueDraftsProvider.overrideWithValue(_Drafts(country, sending: sending)),
  eInvoiceTransmissionsProvider.overrideWithValue(SupabaseEInvoiceTransmissions(server.client)),
  currentWorkspaceProvider.overrideWith((ref) async => _business(country, most)),
  workspaceMembersProvider.overrideWith((ref) async => await members()),
  myPermissionsProvider.overrideWithValue(rights),
  readyWorkspaceContextProvider.overrideWith((ref) => _Context()),
];

/// Judges the bills of a month one after the other, each customer with what they said of themselves ([customers]), and
/// answers the judgements. [members] stands for the read of the customers where a test makes it fail or wait; [sending]
/// is what the server's check says of the sending platform.
Future<List<IssueJudgement>> _judgeMonth(
  WidgetTester tester,
  _Server server,
  Map<String, String?> customers, {
  Set<WorkspacePermission> rights = _owner,
  String country = 'FR',
  String most = '',
  FutureOr<List<Member>> Function()? members,
  bool? sending,
}) async {
  late WidgetRef captured;
  await _connect(tester, server);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: _app(
        server,
        members: members ?? () => [for (final c in customers.entries) _customer(c.key, c.value)],
        rights: rights,
        country: country,
        most: most,
        sending: sending,
      ),
      child: Consumer(
        builder: (context, ref, _) {
          captured = ref;
          ref
            ..watch(currentWorkspaceProvider)
            ..watch(workspaceMembersProvider);
          return const SizedBox();
        },
      ),
    ),
  );
  await tester.pump();
  final judged = <IssueJudgement>[];
  for (final id in customers.keys) {
    unawaited(
      judgeIssue(captured, _ws, (
        memberId: id,
        period: '2026-10',
        kind: InvoiceKind.full,
        replacesId: null,
        correctionReason: '',
      )).then(judged.add),
    );
    final before = judged.length;
    await untilRealAndPumped(tester, () => judged.length > before, what: 'the check of a bill');
  }
  return judged;
}

void main() {
  testWidgets('a business customer with sending on: the platform is asked for once, and its gaps are told', (tester) async {
    final server = _Server();
    final judged = await _judgeMonth(tester, server, {'ada': 'business', 'bert': 'business', 'carl': 'business'});
    expect(server.service, ['config'], reason: 'asked whether a platform sends, never told to send');
    expect([for (final j in judged) j.gaps], everyElement(contains(ChannelGap.buyerEndpoint)));
  });

  testWidgets('bills to private persons ask the sending service nothing', (tester) async {
    final server = _Server();
    final judged = await _judgeMonth(tester, server, {'ada': 'consumer', 'bert': 'consumer', 'carl': 'consumer'});
    expect(server.service, isEmpty);
    expect([for (final j in judged) j.missing], everyElement(isEmpty));
    expect([for (final j in judged) j.gaps], everyElement(isEmpty));
  });

  testWidgets('customers who say nothing are what the business says of them; what one says of themselves wins', (tester) async {
    final private = _Server();
    await _judgeMonth(tester, private, {'ada': null, 'bert': null}, most: 'consumer');
    expect(private.service, isEmpty);
    await tester.pumpWidget(const SizedBox());
    final mixed = _Server();
    final judged = await _judgeMonth(tester, mixed, {'ada': null, 'bert': 'business'}, most: 'consumer');
    expect(mixed.service, ['config']);
    expect(judged.first.gaps, isEmpty);
    expect(judged.last.gaps, isNotEmpty);
  });

  testWidgets('with sending off no bill asks the sending service', (tester) async {
    final server = _Server(stored: false);
    final judged = await _judgeMonth(tester, server, {'ada': 'business', 'bert': null, 'carl': 'consumer'});
    expect(server.service, isEmpty);
    expect(server.database, ['einvoice_status'], reason: 'the database said it, once');
    expect([for (final j in judged) j.gaps], everyElement(isEmpty));
  });

  testWidgets('a business of a country with no channel asks nothing', (tester) async {
    final server = _Server();
    await _judgeMonth(tester, server, {'ada': 'business'}, country: 'CH');
    expect(server.service, isEmpty);
  });

  testWidgets('a customer nobody described is asked for', (tester) async {
    final server = _Server();
    await _judgeMonth(tester, server, {'ada': null});
    expect(server.service, ['config']);
  });

  testWidgets('customers not read, not readable, or without this one: the service is asked, whatever the business says of most', (tester) async {
    for (final members in <FutureOr<List<Member>> Function()>[
      () => Completer<List<Member>>().future,
      () => throw StateError('offline'),
      () => const [],
    ]) {
      final server = _Server();
      await _judgeMonth(tester, server, {'ada': 'consumer'}, most: 'consumer', members: members);
      expect(server.service, ['config']);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('whether sending is on could not be read: the service is asked as before', (tester) async {
    final server = _Server(statusFails: true);
    final judged = await _judgeMonth(tester, server, {'ada': 'business'});
    expect(server.service, ['config']);
    expect(judged.single.gaps, isNotEmpty);
  });

  testWidgets('who issues without the right to the platform, sending off: no bill asks the service', (tester) async {
    final server = _Server(stored: false);
    final judged = await _judgeMonth(tester, server, {'ada': 'business', 'bert': null}, rights: _issuer, sending: false);
    expect(server.service, isEmpty);
    expect(server.database, isEmpty, reason: 'the check of the bill said it: no second question');
    expect([for (final j in judged) j.missing], everyElement(isEmpty));
    expect([for (final j in judged) j.gaps], everyElement(isEmpty));
  });

  testWidgets('who issues without the right to the platform, sending on: asked for once, and its gaps are told', (tester) async {
    final server = _Server();
    final judged = await _judgeMonth(tester, server, {'ada': 'business', 'bert': 'business'}, rights: _issuer, sending: true);
    expect(server.service, ['config']);
    expect(server.database, isEmpty);
    expect([for (final j in judged) j.gaps], everyElement(contains(ChannelGap.buyerEndpoint)));
  });

  testWidgets('who may set up the platform reads whether one is stored, as before, whatever the check says', (tester) async {
    for (final on in [true, false]) {
      final server = _Server(stored: on);
      await _judgeMonth(tester, server, {'ada': 'business', 'bert': 'business'}, sending: on);
      expect(server.database, ['einvoice_status']);
      expect(server.service, on ? ['config'] : isEmpty);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a server of before says nothing of the platform: who may not set it up asks the service, once', (tester) async {
    final server = _Server(stored: false);
    await _judgeMonth(tester, server, {'ada': 'business', 'bert': 'business'}, rights: _issuer);
    expect(server.database, isEmpty);
    expect(server.service, ['config']);
  });

  testWidgets('a sending service out of order warns about nothing and stops no bill', (tester) async {
    final server = _Server(serviceFails: true);
    final judged = await _judgeMonth(tester, server, {'ada': 'business', 'bert': 'business'});
    expect(server.service, ['config'], reason: 'asked once, not for each bill');
    expect([for (final j in judged) j.missing], everyElement(isEmpty));
    expect([for (final j in judged) j.gaps], everyElement(isEmpty));
  });

  group('on the page that invoices the month', () {
    /// Opens the page for two customers who said to be [capacity]; [sending] is what the check says of the platform.
    Future<void> open(WidgetTester tester, _Server server, String capacity, {bool? sending}) async {
      await _connect(tester, server);
      await pumpApp(
        tester,
        Consumer(
          builder: (context, ref, _) {
            ref
              ..watch(currentWorkspaceProvider)
              ..watch(workspaceMembersProvider);
            return InvoiceMonthFlow(
              period: '2026-10',
              entries: const [
                (memberId: 'ada', name: 'Ada', totalCents: 12000, kind: InvoiceKind.full, wasMember: null),
                (memberId: 'bert', name: 'Bert', totalCents: 4550, kind: InvoiceKind.full, wasMember: null),
              ],
              currency: 'EUR',
              workspaceId: _ws,
              onFixCustomer: (_) async {},
              onFixBusiness: () async {},
            );
          },
        ),
        overrides: _app(server, members: () => [_customer('ada', capacity), _customer('bert', capacity)], rights: _issuer, sending: sending),
      );
    }

    testWidgets('two private persons are checked and offered to issue with no call', (tester) async {
      final server = _Server();
      await open(tester, server, 'consumer');
      await tester.pumpAndSettle();
      expect(find.textContaining('Issue 2 invoices'), findsOneWidget);
      expect(server.service, isEmpty);
    });

    testWidgets('two businesses are checked and offered to issue with no call where sending is off', (tester) async {
      final server = _Server(stored: false);
      await open(tester, server, 'business', sending: false);
      await tester.pumpAndSettle();
      expect(find.textContaining('Issue 2 invoices'), findsOneWidget);
      expect(server.service, isEmpty);
    });

    testWidgets('two businesses are checked with the one call', (tester) async {
      final server = _Server();
      await open(tester, server, 'business');
      await untilRealAndPumped(
        tester,
        () => find.textContaining('Issue 2 invoices').evaluate().isNotEmpty,
        what: 'the check of the month',
      );
      expect(server.service, ['config']);
      await tester.pumpAndSettle();
    });
  });
}
