// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two servers hold the same business, and each says something else about where it went: only the server a notice or a message comes from is
// asked, for the place, the code, the file and the answer, never the one that happens to be selected; a server the app does not reach is
// named as that, and its page offers nothing.
import 'dart:async';

import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/demo_old_records.dart';
import 'package:deskilo/core/backend/backend_endpoint.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/demo/data/connected_installations.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/storage/active_workspace_store.dart';
import 'package:deskilo/features/mcp/presentation/business_moved_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/old_records_file.dart';
import 'package:deskilo/features/mcp/presentation/widgets/old_records_yes_form.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/business_old_records.dart';
import 'package:deskilo/features/workspace/presentation/widgets/ended_access.dart';
import 'package:deskilo/features/workspace/providers/move_server_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The number of the server the person of the tests is signed in to.
const _homeId = 'inst-test';

/// A client that is only told apart from another one; nothing is sent through it.
SupabaseClient _client(String host) =>
    SupabaseClient('https://$host', 'fixture-key', authOptions: const AuthClientOptions(autoRefreshToken: false));

final _home = _client('home.example.com');
final _connected = _client('connected.example.com');

/// The held client of the connected server.
class _Pin implements PinnedClient {
  final _ended = Completer<ConnectionFailure>();

  @override
  SupabaseClient get client => _connected;
  @override
  String get source => 'https://connected.example.com';
  @override
  String get account => 'account-1';
  @override
  String get installationId => 'inst-connected';
  @override
  bool get isLive => true;
  @override
  Future<ConnectionFailure> get ended => _ended.future;
  @override
  void release() {}
}

/// The pool with one connected server beside the one the person is signed in to; [reached]: whether it answers.
class _Pool extends FakeConnectedInstallations {
  _Pool({this.reached = true});

  final bool reached;

  @override
  Future<List<ConnectedInstallation>> list() async => [
    const ConnectedInstallation(
      endpoint: BackendEndpoint('https://connected.example.com', 'fixture-key'),
      account: 'account-1',
      installationId: 'inst-connected',
    ),
  ];

  @override
  Future<PinnedClient> pin(String source) async =>
      reached ? _Pin() : throw ConnectionFailure(source, ConnectionFailureReason.unavailable);
}

/// A server that says the business went to [address] and notes whom it gave a code.
class _Says extends FakeBusinessMoveRepository {
  _Says(String address, {bool gone = false}) {
    this.gone = BusinessMoved(
      name: 'New',
      address: address,
      country: 'DE',
      movedAt: DateTime.utc(2026, 11, 29),
      business: 'Atelier of $address',
      gone: gone,
    );
  }

  /// The businesses a code was asked for.
  final List<String> codes = [];

  @override
  Future<String> code(String workspaceId) async {
    codes.add(workspaceId);
    return 'fixturecode';
  }
}

/// A device on which the business was opened last on the server the person is signed in to.
class _LastOpened implements ActiveWorkspaceStore {
  @override
  Future<String?> read(String account) async => 'ws-gone';

  @override
  Future<void> write(String account, String? workspaceId) async {}
}

/// Three answers for one business: of the server the person is signed in to, of the connected one, and of the selected one.
class _Servers {
  _Servers({bool gone = false, this.reached = true})
    : home = _Says('home.example.com', gone: gone),
      connected = _Says('connected.example.com', gone: gone),
      selected = _Says('selected.example.com', gone: gone);

  final _Says home;
  final _Says connected;
  final _Says selected;
  final bool reached;

  /// The question about the old records on the selected server, which nobody here may reach.
  final FakeOldRecordsRepository selectedRecords = FakeOldRecordsRepository(current: FakeOldRecordsRepository.asked(DateTime.utc(2026, 12, 29)));

  List<Override> get overrides => [
    ...standardTestOverrides(
      workspace: FakeWorkspaceRepository.withWorkspace(),
      businessMove: selected,
      oldRecords: selectedRecords,
      severalMoveServers: true,
      connectedInstallations: _Pool(reached: reached),
      activeWorkspace: _LastOpened(),
    ),
    currentAccountIdProvider.overrideWithValue('account-1'),
    personalClientProvider.overrideWithValue(_home),
    moveAsksSecondFactorProvider.overrideWithValue(false),
    fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
    typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async => SavedFile(fileName)),
    moveServerOnProvider.overrideWithValue(
      (client) => MoveServer(move: identical(client, _home) ? home : connected, oldRecords: FakeOldRecordsRepository()),
    ),
  ];
}

/// Shows [page] over [servers].
Future<void> _show(WidgetTester tester, _Servers servers, Widget page) async {
  await pumpApp(tester, page, size: const Size(390, 844), locale: const Locale('en'), overrides: servers.overrides);
  await tester.pumpAndSettle();
}

/// The page about the business on [server].
Widget _page(String server) => BusinessMovedScreen(elsewhere: (server: server, business: 'ws-gone'));

/// Taps the widget of [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the server a message comes from says where the business went, not the selected one', (tester) async {
    final servers = _Servers(gone: true);
    await _show(tester, servers, _page(_homeId));
    expect(find.textContaining('home.example.com'), findsWidgets);
    expect(find.textContaining('selected.example.com'), findsNothing);
    await _show(tester, servers, _page('inst-connected'));
    expect(find.textContaining('connected.example.com'), findsWidgets);
    expect(find.textContaining('home.example.com'), findsNothing);
  });

  testWidgets('the code comes from the named server, and no other is asked', (tester) async {
    final servers = _Servers();
    await _show(tester, servers, _page('inst-connected'));
    await _tap(tester, 'business-moved-code-show');
    expect(servers.connected.codes, ['ws-gone']);
    expect([...servers.selected.codes, ...servers.home.codes], isEmpty);
    expect(find.byKey(const ValueKey('business-moved-data')), findsNothing, reason: 'the own data there are those of another server');
  });

  for (final (server, reached) in [('inst-unknown', true), ('', true), ('inst-connected', false)]) {
    testWidgets('server "$server", reached: $reached: no code and no button that another one would answer', (tester) async {
      final servers = _Servers(reached: reached);
      await _show(tester, servers, _page(server));
      // a number the app does not know is said as that; a server without an answer can be asked again
      expect(reached ? find.textContaining('is not connected to this app') : find.byKey(const ValueKey('business-moved-retry')), findsOneWidget);
      expect(find.textContaining('example.com'), findsNothing);
      for (final key in ['code-show', 'go', 'copy', 'data', 'look', 'owner', 'old-records']) {
        expect(find.byKey(ValueKey('business-moved-$key')), findsNothing, reason: key);
      }
      expect(servers.selected.codes, isEmpty);
    });
  }

  testWidgets('the answer and the file of the owner go to the server that was read, whatever is selected', (tester) async {
    final servers = _Servers();
    final asked = FakeOldRecordsRepository.asked(DateTime.utc(2026, 12, 29));
    final read = FakeOldRecordsRepository(current: asked);
    final server = ServerRead<OldRecords?>(MoveServer(move: servers.connected, oldRecords: read), 'ws-gone', asked);
    await _show(tester, servers, Scaffold(body: SingleChildScrollView(child: OldRecordsFileStep(server, asked))));
    await _tap(tester, 'old-records-file-save');
    expect((read.current.fileReady, servers.selectedRecords.current.fileReady), (true, false));
    await _show(tester, servers, Scaffold(body: OldRecordsYesForm(server, business: 'Atelier Nord')));
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('old-records-name')), matching: find.byType(EditableText)), 'Atelier Nord');
    await _tap(tester, 'old-records-yes-send');
    expect(read.answers, ['yes: Atelier Nord']);
    expect(servers.selectedRecords.answers, isEmpty);
  });

  testWidgets('the notice about the business opened last is of the server whose list it stood in', (tester) async {
    await _show(tester, _Servers(gone: true), const Scaffold(body: EndedAccess()));
    expect(find.textContaining('Atelier of home.example.com'), findsOneWidget);
    expect(find.textContaining('selected.example.com'), findsNothing);
  });
}
