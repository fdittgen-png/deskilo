// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course with evenings to come goes on with the person who stays when two records are joined in the Demo, with its places on
// the lists of the desk, and comes back when the two are separated.
import 'package:deskilo/app/record_joining/record_joining_providers.dart';
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/demo/data/demo_session_courses.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_studio_course.dart';
import 'package:deskilo/core/demo/seed/demo_studio_former_customer.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/providers/session_course_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

const _ws = demoStudioSpaceId;

/// Who left the studio and still buys from it: the record that goes.
const _goes = demoStudioFormerCustomerId;

void main() {
  late ProviderContainer look;
  late DemoRecordJoinings joinings;
  late DemoSessionCourses courses;
  late String stays;

  /// What joining the former customer into the member [id] would do now.
  Future<RecordJoinWay> way(String id) async => (await joinings.preview(_ws, one: id, other: _goes)).oneStays;

  setUp(() async {
    final visit = DemoVisit();
    look = await visit.startOver();
    await visit.openSpace(_ws);
    joinings = look.read(recordJoiningsProvider) as DemoRecordJoinings;
    courses = look.read(sessionCoursePortProvider) as DemoSessionCourses;
    await courses.book(
      _ws,
      requestId: 'course-1',
      courseSeriesId: demoStudioCourseSeriesId,
      memberId: _goes,
      agreedMinor: demoStudioCoursePriceMinor,
    );
    for (final member in await look.read(workspaceRepositoryProvider).fetchMembers(_ws)) {
      if ((await way(member.id)).refused.isNotEmpty) continue;
      stays = member.id;
      return;
    }
    fail('nobody of the studio can be joined with the customer who left');
  });

  /// The course as [memberId] has it; null for whoever is not in it.
  Future<CourseEnrolment?> held(String memberId) async =>
      (await courses.courses(_ws, memberId: memberId)).single.enrolment;

  /// On how many evenings the desk's lists name [memberId], and under which names.
  (int, Set<String>) listed(String memberId) {
    final places = [for (final r in courses.rosters) ...r.places.where((p) => p.memberId == memberId)];
    return (places.length, {for (final p in places) p.person});
  }

  /// Joins the former customer into the member.
  Future<RecordJoined> join() async =>
      joinings.join(_ws, stays: stays, goes: _goes, revision: (await way(stays)).revision, requestId: 'r-1');

  test('a course with evenings to come goes to the record that stays and comes back', () async {
    final course = (await held(_goes))!;
    final (evenings, names) = listed(_goes);
    expect(evenings, greaterThan(1));
    expect(listed(stays).$1, 0);
    final moves = (await way(stays)).effect.moves;
    expect((moves['courses'], moves['bookings']), (1, evenings));

    final done = await join();
    expect(await held(_goes), isNull);
    expect(((await held(stays))!.id, (await held(stays))!.openMinor), (course.id, course.openMinor));
    final name = (await look.read(memberNamesProvider.future))[stays];
    expect(listed(stays).$1, evenings);
    expect(listed(stays).$2, {name});
    expect(listed(_goes).$1, 0);

    await joinings.separate(_ws, joiningId: done.id, requestId: 's-1');
    expect(await held(stays), isNull);
    expect((await held(_goes))!.id, course.id);
    expect(listed(_goes).$1, evenings);
    expect(listed(_goes).$2, names);
    expect(listed(stays).$1, 0);
  });

  test('a course that was given up stays with its record', () async {
    await courses.cancel(_ws, requestId: 'cancel-1', enrolmentId: (await held(_goes))!.id);
    expect((await way(stays)).effect.moves, isNot(contains('courses')));
  });

  test('a course that was paid since it moved keeps the two together', () async {
    await join();
    await courses.settle(
      _ws,
      requestId: 'settle-1',
      bookingId: courses.rosters.expand((r) => r.places).firstWhere((p) => p.memberId == stays).bookingId,
      how: SettleHow.invoice,
    );
    await expectLater(
      joinings.separate(_ws, joiningId: 'joining-r-1', requestId: 's-1'),
      throwsA(isA<Refusal>().having((e) => recordJoinRefusalOf(e)?.used, 'used', ['session_enrolments'])),
    );
    expect((await held(stays))!.paidBy, isNotNull);
  });
}
