// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two servers hold the same business, and each says something else about where it went: only the server a notice or a message comes from is
// asked, never the one that happens to be selected; a server the app does not reach is named as that.
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/core/backend/backend_endpoint.dart';
import 'package:deskilo/core/backend/connected_target.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/demo/data/connected_installations.dart';
import 'package:deskilo/core/storage/active_workspace_store.dart';
import 'package:deskilo/features/mcp/presentation/business_moved_screen.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/presentation/widgets/ended_access.dart';
import 'package:deskilo/features/workspace/providers/ended_access_provider.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A client that is only told apart from another one; nothing is sent through it.
SupabaseClient _client(String host) =>
    SupabaseClient('https://$host', 'fixture-key', authOptions: const AuthClientOptions(autoRefreshToken: false));

/// The number of the server the person of the tests is signed in to.
const _homeId = 'inst-test';

final _home = _client('home.example.com');
final _connected = _client('connected.example.com');

/// The pool with one connected server beside the one the person is signed in to.
class _Pool extends FakeConnectedInstallations {
  @override
  Future<List<ConnectedInstallation>> list() async => [
    const ConnectedInstallation(
      endpoint: BackendEndpoint('https://connected.example.com', 'fixture-key'),
      account: 'account-1',
      installationId: 'inst-connected',
    ),
  ];

  @override
  Future<T> use<T>(String source, Future<T> Function(SupabaseClient) action) => action(_connected);
}

/// The answer of a server that says the business went to [address].
FakeBusinessMoveRepository _says(String address) => FakeBusinessMoveRepository()
  ..gone = BusinessMoved(name: 'New', address: address, country: 'DE', movedAt: DateTime.utc(2026, 11, 29), business: 'Atelier of $address', gone: true);

/// A device on which the business was opened last on the server the person is signed in to.
class _LastOpened implements ActiveWorkspaceStore {
  @override
  Future<String?> read(String account) async => 'ws-gone';

  @override
  Future<void> write(String account, String? workspaceId) async {}
}

/// Two servers, with the connected one selected.
List<Override> _overrides() => [
  ...standardTestOverrides(
    workspace: FakeWorkspaceRepository.withWorkspace(),
    businessMove: _says('selected.example.com'),
    severalMoveServers: true,
    connectedInstallations: _Pool(),
    activeWorkspace: _LastOpened(),
  ),
  currentAccountIdProvider.overrideWithValue('account-1'),
  personalClientProvider.overrideWithValue(_home),
  moveRepositoryOnProvider.overrideWithValue((client) => _says(identical(client, _home) ? 'home.example.com' : 'connected.example.com')),
];

/// Asks the page about the business on [server].
Future<void> _open(WidgetTester tester, String server) async {
  await pumpApp(
    tester,
    BusinessMovedScreen(elsewhere: (server: server, business: 'ws-gone')),
    size: const Size(390, 844),
    locale: const Locale('en'),
    overrides: _overrides(),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the server a message comes from says where the business went, not the selected one', (tester) async {
    await _open(tester, _homeId);
    expect(find.textContaining('home.example.com'), findsWidgets);
    expect(find.textContaining('selected.example.com'), findsNothing);
    await _open(tester, 'inst-connected');
    expect(find.textContaining('connected.example.com'), findsWidgets);
    expect(find.textContaining('home.example.com'), findsNothing);
  });

  testWidgets('a server the app does not reach is said, and nobody else is asked', (tester) async {
    for (final server in ['inst-unknown', '']) {
      await _open(tester, server);
      expect(find.textContaining('is not connected to this app'), findsOneWidget);
      expect(find.textContaining('example.com'), findsNothing);
    }
  });

  testWidgets('the notice about the business opened last is of the server whose list it stood in', (tester) async {
    await pumpApp(tester, const Scaffold(body: EndedAccess()), locale: const Locale('en'), overrides: _overrides());
    await tester.pumpAndSettle();
    expect(find.textContaining('Atelier of home.example.com'), findsOneWidget);
    expect(find.textContaining('selected.example.com'), findsNothing);
  });
}
