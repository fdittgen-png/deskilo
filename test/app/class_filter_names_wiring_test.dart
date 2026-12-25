// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a filter on the figures of the classes offers, read through the app's own wiring from its repositories: the
// services given as sessions, the rooms and the teachers there are now. Nothing retired, nothing that is only sold.
import 'package:deskilo/app/session_wiring.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/bi_class_names.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';

const _ws = 'ws-1';

/// A service named [id], sold as [session] says.
ServiceItem _service(String id, ServiceSessionFacts session, {bool active = true}) => ServiceItem(
  id: id,
  workspaceId: _ws,
  name: 'Service $id',
  priceCents: 1000,
  active: active,
  session: session,
);

/// The catalogue of the business, inactive services among them.
final _catalogue = [
  _service('yoga', const ServiceSessionFacts(offeredAs: ServiceOffer.klass)),
  _service('massage', const ServiceSessionFacts(offeredAs: ServiceOffer.appointment)),
  _service('course', const ServiceSessionFacts(offeredAs: ServiceOffer.course)),
  _service('coffee', ServiceSessionFacts.none),
  // once given as a class: it keeps its places and its level, and is only sold now
  _service('mat', const ServiceSessionFacts(usualCapacity: 12, level: 'Beginners')),
  _service('old', const ServiceSessionFacts(offeredAs: ServiceOffer.klass), active: false),
];

/// The rooms and the teachers of the business, some retired; no room is read while [down].
class _Resources extends InMemorySessionResources {
  _Resources({this.down = false})
    : super(
        offered: (_, _) async => true,
        rooms: const {
          _ws: [SessionRoom(id: 'blue', name: 'Blue room'), SessionRoom(id: 'attic', name: 'Attic', retired: true)],
          'ws-2': [SessionRoom(id: 'other', name: 'Another business')],
        },
        practitioners: const {
          _ws: [
            SessionPractitioner(id: 'ana', displayName: 'Ana Lopes'),
            SessionPractitioner(id: 'ben', displayName: 'Ben Roy', retired: true),
          ],
        },
      );

  final bool down;

  @override
  Future<List<SessionRoom>> rooms(String workspaceId) async =>
      down ? throw StateError('down') : super.rooms(workspaceId);
}

/// The app's names over its repositories, for a reader with [rights].
ProviderContainer _app({Set<WorkspacePermission>? rights, bool down = false}) {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      ...standardTestOverrides(
        money: DemoMoney()
          ..services.clear()
          ..services.addAll(_catalogue),
        sessionResources: _Resources(down: down),
      ),
      myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
      classFilterNamesFromApp,
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// The names [app] offers for a filter by [of].
Future<Map<String, String>> _names(ProviderContainer app, SessionKpiDimension of) {
  final names = biClassNamesProvider((workspaceId: _ws, of: of));
  app.listen(names, (_, _) {});
  return app.read(names.future);
}

void main() {
  test('the services are those given as sessions now, whichever way', () async {
    expect(await _names(_app(), SessionKpiDimension.service), {
      'yoga': 'Service yoga',
      'massage': 'Service massage',
      'course': 'Service course',
    });
  });

  test('no retired room and no retired teacher is offered', () async {
    final app = _app();
    expect(await _names(app, SessionKpiDimension.room), {'blue': 'Blue room'});
    expect(await _names(app, SessionKpiDimension.practitioner), {'ana': 'Ana Lopes'});
  });

  test('without the right to people no teacher is named, and the rest is', () async {
    final app = _app(rights: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster});
    expect(await _names(app, SessionKpiDimension.practitioner), isEmpty);
    expect(await _names(app, SessionKpiDimension.room), hasLength(1));
  });

  test('rooms that cannot be read is a failure, not an empty list', () async {
    await expectLater(_names(_app(down: true), SessionKpiDimension.room), throwsStateError);
  });
}
