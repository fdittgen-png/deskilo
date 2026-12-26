// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timer in the Demo: Bruno timed the banner yesterday and did not save it yet. It lasts as long as the visit, whoever the
// visitor looks through, and writes nothing on the device.
import 'dart:convert';

import '../../storage/device_store.dart';
import '../demo_fixture.dart' show DemoFixture;
import '../demo_persona.dart';
import '../seed/demo_member_time_seed.dart';

/// The stores of a visit, by business and member.
final _stores = Expando<Map<String, DeviceStore>>('demo time drafts');

/// What Bruno left on the device at [now], as the app keeps it there.
String _left(DateTime now) => jsonEncode({
  'v': 1,
  'drafts': [
    {
      'id': 'demo-draft-banner',
      'start': DateTime.utc(now.year, now.month, now.day - 1, 13, 10).toIso8601String(),
      'stop': DateTime.utc(now.year, now.month, now.day - 1, 13, 45).toIso8601String(),
      'project': demoOpenHouseId,
      'label': 'Banner for the entrance',
    },
  ],
});

/// Where the timer of [member] in [workspace] is kept during the visit of [fixture].
DeviceStore demoTimeDrafts(DemoFixture fixture, String workspace, String member) =>
    (_stores[fixture] ??= {}).putIfAbsent(
      '$workspace $member',
      () => MemoryDeviceStore(
        member == DemoPersona.member.memberId && workspace == 'ws-1' ? _left(fixture.seededAt) : null,
      ),
    );
