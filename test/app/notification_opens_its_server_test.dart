// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A tapped notification opens the business it is about, on the server that sent it, also when another business is open and
// when two servers hold a business of the same id. One that names no server opens the person's businesses instead.
import 'package:deskilo/app/notification_tap_routing.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/notifications/notification_taps.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/two_servers.dart';

/// What a server sends with a request that waits; without [server] as one that does not say who it is.
Map<String, String> _message(PlayedServer? server) => {
  'v': '1',
  'kind': 'pending_request',
  if (server != null) ...{'src': 'w', 'inst': 'inst-${server.name}', 'ws': sameBusiness, 'ref_kind': 'event', 'ref_id': 'e-1'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TwoServers s;
  late GoRouter router;
  var taps = 0;

  /// Taps the notification [server] sent.
  Future<void> tap(PlayedServer? server) async {
    s.container.read(notificationTapsProvider).add(NotificationTap(id: 'tap-${taps++}', data: _message(server)));
    await s.settle();
  }

  /// The server of the business that is open, null for the own one.
  String? open() => s.container.read(selectedWorkspaceHostProvider)?.source;
  String page() => router.routeInformationProvider.value.uri.path;

  setUp(() async {
    router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())]);
    addTearDown(router.dispose);
    s = await TwoServers.start(router: router);
    s.container.read(notificationTapRoutingProvider);
  });

  test('each tap opens the business on the server that sent it', () async {
    await tap(s.two);
    expect((open(), page()), (s.two.origin, '/pending'));
    await tap(s.one);
    expect((open(), page()), (s.one.origin, '/pending'));
    await tap(s.root);
    expect((open(), page()), (null, '/pending'));
  });

  test('a notification that names no server opens the businesses and leaves the open one', () async {
    await s.open(s.one);
    await tap(null);
    expect((open(), page()), (s.one.origin, kMeHome));
  });
}
