// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Check the connection" and the switch "Receive suppliers' invoices": what each answer of the platform reads, when a
// good check turns receiving on, and that what a person turned off stays off. On a phone and on a wide screen.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/data/einvoice_receiving_rows.dart';
import 'package:deskilo/features/money/data/supabase_einvoice_transmissions.dart';
import 'package:deskilo/features/money/domain/einvoice_receiving.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_receiving_section.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _live = EInvoiceConnection(companyName: 'Atelier Martin', live: true, numberMatches: true);

/// The part of the page under [key].
Finder _by(String key) => find.byKey(ValueKey(key));

/// Whether the switch stands on.
bool _on(WidgetTester tester) => tester.widget<Switch>(find.descendant(
  of: _by('einvoice-receiving-switch'),
  matching: find.byType(Switch),
)).value;

/// A business connected to SUPER PDP whose platform answers [connection].
DemoMoney _connected(EInvoiceConnection connection) {
  final money = DemoMoney()
    ..einvoiceConfig.addAll(const {
      'provider': 'fr_pa',
      'base_url': 'https://api.superpdp.tech/afnor-flow',
      'token_url': 'https://api.superpdp.tech/oauth2/token',
      'client_id': 'client-1',
      'client_secret': 'kept-secret',
    });
  money.eInvoices.connection = connection;
  return money;
}

/// A demo platform whose check waits until the test lets it answer; it keeps for which businesses receiving was changed.
class _SlowPlatform extends DemoEInvoiceTransmissions {
  _SlowPlatform(super._m);

  final Completer<EInvoiceConnection> answer = Completer();
  final List<String> changed = [];

  @override
  Future<EInvoiceConnection> checkEInvoiceConnection(String workspaceId) => answer.future;

  @override
  Future<void> setEInvoiceReceiving(String workspaceId, {required bool on}) {
    changed.add(workspaceId);
    return super.setEInvoiceReceiving(workspaceId, on: on);
  }
}

/// The money of a business whose platform is [platform].
class _SlowMoney extends DemoMoney {
  late final _SlowPlatform platform = _SlowPlatform(this);

  @override
  DemoEInvoiceTransmissions get eInvoices => platform;
}

/// Opens the platform's page over what [money] holds; [copy] makes the business the test side of another,
/// [second] gives the person one more business.
Future<void> _open(WidgetTester tester, DemoMoney money, {double width = 390, bool copy = false, bool delivery = true, bool second = false}) async {
  await tester.binding.setSurfaceSize(Size(width, 3000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'einvoiceCustomerDelivery': delivery});
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    countryCode: 'FR',
    environment: (copy ? WorkspaceEnvironment.development : WorkspaceEnvironment.production).wire,
    pairId: copy ? 'pair-1' : '',
  );
  if (second) workspace.workspaces.add(workspace.workspaces[0].copyWith(id: 'ws-other', name: 'Other business'));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: money, workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/einvoice-config'));
  await tester.pumpAndSettle();
}

/// Presses what is under [key].
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_by(key));
  await tester.tap(_by(key));
  await tester.pumpAndSettle();
}

/// Presses "Check the connection".
Future<void> _check(WidgetTester tester) => _press(tester, 'einvoice-connection-check');

void main() {
  testWidgets('the help symbol of the switch opens the guide where receiving is described', (tester) async {
    await _open(tester, _connected(_live));
    final symbol = find.descendant(of: _by('einvoice-receiving-switch'), matching: find.byType(HelpDot));
    expect(tester.widget<HelpDot>(symbol).anchor, 'user.money.einvoice.receive');
  });

  for (final width in const [390.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px a good check of the live account turns receiving on once; off stays off', (tester) async {
      final money = _connected(_live);
      await _open(tester, money, width: width);
      expect(_on(tester), isFalse);
      await _check(tester);
      expect(find.text('Connected as Atelier Martin.'), findsOneWidget);
      expect(find.text('Live account.'), findsOneWidget);
      expect(_by('einvoice-connection-other-company'), findsNothing);
      expect(_by('einvoice-receiving-turned-on'), findsOneWidget);
      expect(_on(tester), isTrue);
      expect(money.eInvoices.receiving.receiving, isTrue);
      expect(find.textContaining('Not asked yet'), findsOneWidget);

      await _press(tester, 'einvoice-receiving-switch');
      expect(_on(tester), isFalse);
      expect(_by('einvoice-receiving-turned-on'), findsNothing);
      await _check(tester);
      expect(find.text('Connected as Atelier Martin.'), findsOneWidget);
      expect(_on(tester), isFalse, reason: 'a person turned it off');
      expect(money.eInvoices.receiving.receiving, isFalse);

      await _press(tester, 'einvoice-receiving-switch');
      expect(money.eInvoices.receiving.receiving, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (told, everOn) in const [('was on before', true), ('does not say whether it was on before', null)]) {
    testWidgets('a business whose server $told: a check leaves receiving off, and the switch turns it on', (tester) async {
      final money = _connected(_live);
      money.eInvoices.receiving = EInvoiceReceiving(everOn: everOn);
      await _open(tester, money);
      await _check(tester);
      expect(find.text('Connected as Atelier Martin.'), findsOneWidget);
      expect(_on(tester), isFalse);
      await _press(tester, 'einvoice-receiving-switch');
      expect(_on(tester), isTrue);
    });
  }

  test('whether receiving was ever on is what the server says, and unknown where it says nothing', () {
    expect(eInvoiceReceivingFromRow({'receiving': false, 'ever_on': true}).everOn, isTrue);
    expect(eInvoiceReceivingFromRow({'receiving': false, 'ever_on': false}).everOn, isFalse);
    expect(eInvoiceReceivingFromRow({'receiving': false}).everOn, isNull);
  });

  testWidgets('the page changes to another business during the check: nothing is turned on, and no result stands there', (tester) async {
    final money = _SlowMoney();
    final platform = money.platform;
    final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'einvoiceCustomerDelivery': true});
    final first = workspace.workspaces[0];
    final shown = ValueNotifier(first);
    addTearDown(shown.dispose);
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: ValueListenableBuilder(
            valueListenable: shown,
            builder: (_, business, _) => EInvoiceReceivingSection(workspace: business, unsaved: false),
          ),
        ),
      ),
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
      ],
      size: const Size(390, 1200),
    );
    await tester.pumpAndSettle();
    await tester.tap(_by('einvoice-connection-check'));
    await tester.pump();
    shown.value = first.copyWith(id: 'ws-other');
    await tester.pumpAndSettle();
    platform.answer.complete(_live);
    await tester.pumpAndSettle();
    expect(platform.changed, isEmpty);
    expect(_by('einvoice-connection-result'), findsNothing);
    expect(_by('einvoice-receiving-turned-on'), findsNothing);
    expect(_on(tester), isFalse);
    expect(tester.widget<OutlinedButton>(_by('einvoice-connection-check')).onPressed, isNotNull);
  });

  testWidgets('on the page itself, what was found for one business is gone when another one is chosen', (tester) async {
    final money = _connected(const EInvoiceConnection(companyName: 'Atelier Martin', live: false));
    await _open(tester, money, second: true);
    await _check(tester);
    expect(_by('einvoice-connection-result'), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(_by('einvoice-connection-check')));
    await container.read(activeWorkspaceIdProvider.notifier).select('ws-other');
    await tester.pumpAndSettle();
    expect(container.read(currentWorkspaceProvider).value?.id, 'ws-other');
    expect(_by('einvoice-connection-check'), findsOneWidget);
    expect(_by('einvoice-connection-result'), findsNothing);
  });

  testWidgets('a test account is said to be one, and receiving stays as it is', (tester) async {
    final money = _connected(const EInvoiceConnection(companyName: 'Atelier Martin', live: false, numberMatches: true));
    await _open(tester, money);
    await _check(tester);
    expect(find.textContaining('Test account'), findsOneWidget);
    expect(_on(tester), isFalse);
  });

  testWidgets('the account of another company is a warning and turns nothing on', (tester) async {
    final money = _connected(const EInvoiceConnection(companyName: 'Autre SARL', live: true, numberMatches: false));
    await _open(tester, money);
    await _check(tester);
    expect(find.text('Connected as Autre SARL.'), findsOneWidget);
    expect(_by('einvoice-connection-other-company'), findsOneWidget);
    expect(_on(tester), isFalse);
  });

  testWidgets('a platform that does not say whose account it is: connected, and nothing more', (tester) async {
    final money = _connected(const EInvoiceConnection());
    await _open(tester, money);
    await _check(tester);
    expect(find.text('Connected.'), findsOneWidget);
    expect(find.text('Live account.'), findsNothing);
    expect(find.textContaining('Test account'), findsNothing);
    expect(_by('einvoice-connection-other-company'), findsNothing);
    expect(_on(tester), isFalse);
  });

  testWidgets('each failure reads its own sentence and turns nothing on', (tester) async {
    final money = _connected(_live);
    await _open(tester, money);
    final said = <String>{};
    for (final failure in ConnectionFailure.values) {
      money.eInvoices.connection = EInvoiceConnection(failure: failure);
      await _check(tester);
      said.add(tester.widget<Text>(_by('einvoice-connection-result')).data!);
      expect(find.textContaining('Connected'), findsNothing, reason: failure.name);
    }
    expect(said, hasLength(ConnectionFailure.values.length));
    expect(said, contains('The connection cannot be checked yet.'));
    expect(_on(tester), isFalse);
  });

  test('only the answers of the check are believed; an older function says nothing about the access', () {
    ConnectionFailure? failure(int status, Object? body) => eInvoiceConnectionFromAnswer(status, body).failure;
    expect(failure(200, {'ok': false, 'error': 'access_refused'}), ConnectionFailure.accessRefused);
    expect(failure(200, {'ok': false, 'error': 'not_reachable'}), ConnectionFailure.notReachable);
    expect(failure(200, {'ok': false, 'error': 'unexpected_answer'}), ConnectionFailure.unexpectedAnswer);
    expect(failure(403, {'error': 'not allowed'}), ConnectionFailure.notAllowed);
    expect(failure(409, {'error': 'not_configured'}), ConnectionFailure.incomplete);
    for (final (status, body) in <(int, Object?)>[
      (409, {'error': 'check_not_supported'}),
      (400, {'error': 'invoice_id is required'}),
      (200, {'configured': true}),
      (200, {'ok': false, 'error': 'a newer reason'}),
      (404, 'not found'),
      (500, null),
    ]) {
      expect(failure(status, body), ConnectionFailure.notYet, reason: '$status $body');
    }
    final good = eInvoiceConnectionFromAnswer(200, {
      'ok': true, 'company_name': 'Atelier Martin', 'company_number': '123', 'live': true, 'number_matches': null,
    });
    expect((good.failure, good.companyName, good.live, good.numberMatches), (null, 'Atelier Martin', true, null));
  });

  testWidgets('on, it says when the platform was last asked and what went wrong, in words', (tester) async {
    final money = _connected(_live);
    money.eInvoices.receiving = EInvoiceReceiving(
      receiving: true,
      lastAskedAt: DateTime.utc(2026, 12, 20, 9),
      problem: ReceivingProblem.accessRefused,
    );
    await _open(tester, money);
    expect(find.textContaining('Last asked: '), findsOneWidget);
    expect(_by('einvoice-receiving-problem'), findsOneWidget);
    await _press(tester, 'einvoice-receiving-switch');
    expect(find.textContaining('Last asked: '), findsNothing);
  });

  testWidgets('refused by the server, the switch stays off and says why', (tester) async {
    final money = _connected(const EInvoiceConnection());
    money.eInvoices.receivingRefusal =
        const PostgrestException(message: 'no', code: DkCode.dki14, details: 'incomplete');
    await _open(tester, money);
    await _press(tester, 'einvoice-receiving-switch');
    expect(find.text('The access to your platform is not complete. Fill in every field and save.'), findsOneWidget);
    expect(_on(tester), isFalse);
  });

  testWidgets('a copy of a business says that receiving did not come along, and no check turns it on', (tester) async {
    final money = _connected(_live);
    await _open(tester, money, copy: true);
    expect(_by('einvoice-receiving-copy'), findsOneWidget);
    await _check(tester);
    expect(_on(tester), isFalse);
  });

  testWidgets('with the function off the switch cannot be turned on and says which function', (tester) async {
    final money = _connected(_live);
    await _open(tester, money, delivery: false);
    await _check(tester);
    expect(_on(tester), isFalse);
    expect(find.textContaining('E-invoice delivery to customers'), findsOneWidget);
    await _press(tester, 'einvoice-receiving-switch');
    expect(money.eInvoices.receiving.receiving, isFalse);
  });

  testWidgets('an access not saved yet is not checked', (tester) async {
    final money = _connected(_live);
    await _open(tester, money);
    await tester.enterText(_by('einvoice-provider-client_id'), 'client-2');
    await tester.pumpAndSettle();
    await _check(tester);
    expect(_by('einvoice-connection-result'), findsNothing);
    expect(_by('einvoice-connection-save-first'), findsOneWidget);
  });

  testWidgets('without the right to manage the integrations it shows how receiving stands and changes nothing', (tester) async {
    final money = _connected(_live);
    money.eInvoices.receiving = const EInvoiceReceiving(receiving: true);
    final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'einvoiceCustomerDelivery': true});
    await pumpApp(
      tester,
      Scaffold(body: SingleChildScrollView(child: EInvoiceReceivingSection(workspace: workspace.workspaces[0], unsaved: false))),
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances}),
      ],
      size: const Size(390, 1200),
    );
    await tester.pumpAndSettle();
    expect(_by('einvoice-receiving-no-right'), findsOneWidget);
    expect(_on(tester), isTrue);
    expect(tester.widget<OutlinedButton>(_by('einvoice-connection-check')).onPressed, isNull);
    await _press(tester, 'einvoice-receiving-switch');
    expect(money.eInvoices.receiving.receiving, isTrue);
  });

  test('the check names the business and the action, and never an invoice', () async {
    final sent = <Object?>[];
    final client = SupabaseClient(
      'https://backend.example.test',
      'key',
      httpClient: MockClient((request) async {
        sent.add(jsonDecode(request.body));
        return http.Response('{"error":"invoice_id is required"}', 400, headers: {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    final found = await SupabaseEInvoiceTransmissions(client).checkEInvoiceConnection('ws-1');
    expect(sent, [
      {'workspace_id': 'ws-1', 'action': 'check_connection'},
    ]);
    expect(found.failure, ConnectionFailure.notYet);
  });
}
