// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person signed in to one server and connected to two more, played at the HTTP boundary: every server holds a business
// of the SAME id, and names its own members. What reached which server is what a test asks.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installation_providers.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/backend/context_clients.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/notifications/notification_providers.dart';
import 'package:deskilo/core/push/push_address_store.dart';
import 'package:deskilo/core/push/push_connector.dart';
import 'package:deskilo/core/push/push_opt_out.dart';
import 'package:deskilo/core/push/push_providers.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/connected_space_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'content_range.dart';
import 'fake_notification_service.dart';
import 'fixed_business_inputs.dart';
import 'installation_auth_storage.dart' show MemorySecrets;
import 'native_federation_flow.dart' show session, user;

/// The id of the business every played server holds.
const sameBusiness = 'ws-1';

/// One request as a server received it.
typedef Asked = ({String method, String path, Map<String, String> query, String body});

/// One server of the test, with its own account, its own member of [sameBusiness] and a list of what it was asked.
class PlayedServer {
  PlayedServer(this.name);
  final String name;

  /// Whether push is on in the business of this server.
  bool pushOn = true;

  /// Whether the server answers at all.
  bool down = false;

  /// The account of the person here, and the member it is in [sameBusiness].
  String get account => '$name-user';
  String get member => '$name-member';
  String get origin => 'https://$name.example';
  BackendEndpoint get endpoint => BackendEndpoint(origin, 'sb_publishable_${name}_target');

  final asked = <Asked>[];

  /// The requests to the table or function [name] of this server.
  List<Asked> of(String name) => [for (final a in asked) if (a.path.split('/').last == name) a];

  /// The device's registrations as this server holds them: member and endpoint.
  final endpoints = <(String, String)>{};

  /// Answers [r] the way a server of the app does, as far as the tests need it.
  Future<http.Response> handle(http.Request r) async {
    asked.add((method: r.method, path: r.url.path, query: r.url.queryParameters, body: r.body));
    if (down) throw http.ClientException('no answer');
    if (r.url.path == '/rest/v1/rpc/public_network_descriptor') {
      // a server that says nothing of itself is spoken to as this app's own kind
      return http.Response(
        jsonEncode({'code': PgCode.pgrstFunctionNotFound, 'message': 'not found'}),
        404,
        headers: {'content-type': 'application/json'},
        request: r,
      );
    }
    final body = switch (r.url.path) {
      '/auth/v1/token' => session(account),
      '/auth/v1/user' => user(account),
      '/rest/v1/installation_identity' => {'installation_id': 'inst-$name'},
      '/rest/v1/workspaces' => [
        {
          'id': sameBusiness,
          'name': 'Business of $name',
          'country_code': 'FR',
          'currency_code': 'EUR',
          'timezone': 'Europe/Paris',
          'invite_code': 'CODE1234',
          'feature_flags': {WorkspaceFeature.pushNotifications.dbKey: pushOn},
        },
      ],
      '/rest/v1/members' => [
        {'id': member, 'workspace_id': sameBusiness, 'user_id': account, 'is_admin': false, 'is_owner': false, 'status': 'active'},
      ],
      '/rest/v1/push_endpoints' => _registry(r),
      '/rest/v1/rpc/my_admin_visibility' || '/rest/v1/rpc/member_employment_status' => true,
      _ => <Object?>[],
    };
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json', if (body is List) ...contentRange(body.length)},
      request: r,
    );
  }

  /// Keeps and forgets registrations as the table does.
  List<Object?> _registry(http.Request r) {
    if (r.method == 'DELETE') {
      final gone = r.url.queryParameters['endpoint']!.substring('eq.'.length);
      endpoints.removeWhere((row) => row.$2 == gone);
    } else {
      for (final row in jsonDecode(r.body) as List) {
        endpoints.add(((row as Map)['member_id'] as String, row['endpoint'] as String));
      }
    }
    return const [];
  }
}

/// A transport that answers with [token] as soon as it is asked to register.
class PlayedPush implements PushConnector {
  String token = 'fcm:first';
  late void Function(String) _renewed;

  /// The transport gives the device another address.
  void renew(String next) => _renewed(token = next);

  @override
  Future<bool> initialize({
    required void Function(String url) onNewEndpoint,
    required void Function() onUnregistered,
    required void Function(Uint8List content) onMessage,
    void Function(Map<String, String> data, String? messageId)? onOpened,
  }) async {
    _renewed = onNewEndpoint;
    return true;
  }

  @override
  Future<bool> register({bool ask = false}) async {
    _renewed(token);
    return true;
  }

  @override
  Future<void> renewAddress() async => renew('$token again');
}

/// The device's answer to "no push here", kept in memory.
class _OptOut implements PushOptOutStore {
  bool _out = false;
  @override
  Future<bool> read() async => _out;
  @override
  Future<void> write({required bool optedOut}) async => _out = optedOut;
}

/// Settings nobody asks about here.
class _NoSettings implements SettingsSource {
  @override
  Future<SettingsSet> load(String? workspaceId) async => SettingsSet({}, {});
  @override
  Future<List<SettingVersion>> history(String? workspaceId, String key) async => const [];
}

/// The saved choice is out of scope: no default, no store.
class _Ids extends ActiveWorkspaceId {
  @override
  Future<String?> build() async => null;
}

/// The app of a person signed in to [root] with connections to [connected].
class TwoServers {
  TwoServers._(this.root, this.connected, this.pool, this.container, this.push, this._account);
  final PlayedServer root;
  final List<PlayedServer> connected;
  final ConnectedInstallations pool;
  final ProviderContainer container;
  final PlayedPush push;
  final StreamController<String?> _account;

  PlayedServer get one => connected.first;
  PlayedServer get two => connected.last;
  List<PlayedServer> get all => [root, ...connected];

  /// Signs in at [root], connects [connected] and forgets what that asked.
  static Future<TwoServers> start({List<String> connected = const ['one', 'two'], void Function(List<PlayedServer>)? before, GoRouter? router}) async {
    final root = PlayedServer('root');
    final others = [for (final name in ['one', 'two']) PlayedServer(name)];
    final all = [root, ...others];
    before?.call(all);
    http.Client wire() => MockClient((r) => all.firstWhere((s) => s.name == r.url.host.split('.').first).handle(r));
    final client = SupabaseClient(
      root.origin,
      'sb_publishable_root',
      httpClient: wire(),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.setInitialSession(jsonEncode(session(root.account)));
    final pool = ConnectedInstallations(client, MemorySecrets(), transport: wire);
    for (final server in others) {
      if (connected.contains(server.name)) await pool.connect(server.endpoint, 'user@example.test', 'password');
    }
    final push = PlayedPush();
    final account = StreamController<String?>.broadcast();
    Stream<String?> signedIn() async* {
      yield root.account;
      yield* account.stream;
    }
    final container = ProviderContainer(
      overrides: [
        ...fixedBusinessInputs(),
        sessionStateProvider.overrideWith((ref) => signedIn()),
        authStateProvider.overrideWith((ref) => signedIn()),
        bootedBackendUrlProvider.overrideWithValue(root.origin),
        contextClientsProvider.overrideWithValue(ContextClients(client)),
        connectedInstallationsProvider.overrideWithValue(pool),
        installationIdReaderProvider.overrideWithValue((client) async => 'inst-root'),
        settingsSourceProvider.overrideWithValue(_NoSettings()),
        activeWorkspaceIdProvider.overrideWith(_Ids.new),
        pushConnectorProvider.overrideWithValue(push),
        pushOptOutStoreProvider.overrideWithValue(_OptOut()),
        pushAddressStoreProvider.overrideWithValue(InMemoryPushAddressStore()),
        if (router != null) routerProvider.overrideWithValue(router),
        notificationServiceProvider.overrideWithValue(FakeNotificationService()),
      ],
    );
    addTearDown(() {
      container.dispose();
      pool.close();
      unawaited(client.dispose());
      unawaited(account.close());
    });
    container
      ..listen(sessionStateProvider, (_, _) {})
      ..listen(authStateProvider, (_, _) {})
      ..listen(workspaceContextProvider, (_, _) {}, onError: (_, _) {});
    await container.read(sessionStateProvider.future);
    await container.read(authStateProvider.future);
    final servers = TwoServers._(root, others, pool, container, push, account)..forget();
    return servers;
  }

  /// Forgets what the servers were asked so far.
  void forget() {
    for (final server in all) {
      server.asked.clear();
    }
  }

  /// Opens the business of [server] and waits until its operations run there.
  Future<void> open(PlayedServer server) async {
    await container.read(connectedSpaceEntryProvider.notifier).enter(server.origin, sameBusiness);
    await container.read(workspaceContextProvider.future);
  }

  /// Another account ([account]), or nobody, is signed in from now on.
  void signIn(String? account) => _account.add(account);

  /// Lets every answer that is under way arrive.
  Future<void> settle() => pumpEventQueue(times: 200);
}
