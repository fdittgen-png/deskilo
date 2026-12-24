// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4816 -- the Demo's bookable classes are made on the business's day and wall clock (demoAt, #2327), never the
// device's: a browser on another zone drew the 09:00 Yoga at 18:00 and the 18:00 Pilates at 03:00.
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => WorkspaceTime.install('Europe/Paris'));
  tearDownAll(WorkspaceTime.reset);

  test('each class starts at its hour of the business\'s day, whatever the device\'s zone', () async {
    final now = demoSeedNow;
    final day = demoDateOf(now);
    final sessions = await demoClassesOf(DemoFixture.build().money).book.upcoming(
      'ws-1',
      from: demoAt(day.year, day.month, day.day + 1),
      to: demoAt(day.year, day.month, day.day + 3),
    );
    DateTime first(String name) => sessions.firstWhere((s) => s.serviceName == name).startsAt;
    expect(first('Yoga flow'), demoAt(day.year, day.month, day.day + 1, 9));
    expect(first('Pilates'), demoAt(day.year, day.month, day.day + 1, 18));
    expect(first('Barre'), demoAt(day.year, day.month, day.day + 1, 12, 30));
  });
}
