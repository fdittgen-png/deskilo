// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator names the other servers whose businesses may connect with those of this one: the list, one more, one less,
// each after the second factor; what the server refuses is said and nothing typed is lost. A server that does not know its
// own address says where it is set, and an empty list says what it means.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/instance_linked_servers.dart';
import 'package:deskilo/features/mcp/presentation/widgets/second_factor_sheet.dart';
import 'package:deskilo/features/workspace/domain/linked_servers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _other = 'https://werkhof.example';

/// A server that refuses the next change with [refusal].
class _Server extends FakeInstanceRepository {
  PostgrestException? refusal;

  @override
  Future<LinkedServers?> setLinkedServers(List<String> servers) async {
    if (refusal case final refusal?) throw refusal;
    return super.setLinkedServers(servers);
  }
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the tab on [server] at [size]; [aal2]: the session holds the second factor already.
Future<void> _open(WidgetTester tester, _Server server,
    {Size size = const Size(390, 844), bool aal2 = true, double textScale = 1}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(tester, const DiagnosticsScreen(), size: size, overrides: standardTestOverrides(
    instance: server,
    secondFactor: FakeSecondFactorRepository(aal2: aal2, verifiedTotpId: 'factor'),
  ));
  await tester.pumpAndSettle();
  await _tap(tester, 'diagnostics-tab-businesses');
}

void main() {
  final l10n = AppLocalizationsEn();

  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(768, 1024), 1.0), (Size(1440, 900), 1.0), (Size(390, 844), 2.0)]) {
    testWidgets('one server is added and one removed at ${size.width.round()} px, text $scale', (tester) async {
      final server = _Server();
      await _open(tester, server, size: size, textScale: scale);
      expect(find.byKey(const ValueKey('linked-server-$_other')), findsOneWidget);
      await _tap(tester, 'linked-server-add');
      await tester.enterText(find.byKey(const ValueKey('linked-server-address')), ' Desk.Example.org/ ');
      await _tap(tester, 'linked-server-save');
      expect(server.linked!.servers, ['https://desk.example.org', _other]);
      await _tap(tester, 'linked-server-remove-$_other');
      expect(find.text(l10n.otherServersRemoveAsk(_other)), findsOneWidget);
      await _tap(tester, 'linked-server-remove-confirm');
      expect(server.linked!.servers, ['https://desk.example.org']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without the second factor nothing is changed', (tester) async {
    final server = _Server();
    await _open(tester, server, aal2: false);
    await _tap(tester, 'linked-server-add');
    expect(find.byType(SecondFactorSheet), findsOneWidget);
    expect(find.byType(LinkedServerForm), findsNothing);
  });

  testWidgets('leaving the question keeps the server on the list', (tester) async {
    final answers = <bool>[];
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            key: const ValueKey('ask'),
            onPressed: () async => answers.add(await showRemoveLinkedServer(context, 'https://a.example')),
            child: const Text('x'),
          ),
        ),
      ),
    );
    await _tap(tester, 'ask');
    expect(find.text(l10n.otherServersRemoveAsk('https://a.example')), findsOneWidget);
    await _tap(tester, 'linked-server-remove-cancel');
    expect(answers, [false]);
  });

  testWidgets('what the server refuses is said, and the address typed stays', (tester) async {
    final server = _Server()
      ..refusal = const PostgrestException(message: 'no', code: DkCode.dks02, details: '{"reason": "own_server"}');
    await _open(tester, server);
    await _tap(tester, 'linked-server-add');
    await tester.enterText(find.byKey(const ValueKey('linked-server-address')), 'https://demo.deskilo.example');
    await _tap(tester, 'linked-server-save');
    expect(find.text(l10n.refusalLinkedServersOwn), findsOneWidget);
    server.refusal = null;
    await _tap(tester, 'linked-server-save');
    expect(server.linked!.servers, contains('https://demo.deskilo.example'));
  });

  testWidgets('an empty list and a missing own address are said in words', (tester) async {
    await _open(tester, _Server()..linked = const LinkedServers());
    expect(find.text(l10n.otherServersEmpty), findsOneWidget);
    expect(find.text(l10n.otherServerNoAddress), findsOneWidget);
  });
}
