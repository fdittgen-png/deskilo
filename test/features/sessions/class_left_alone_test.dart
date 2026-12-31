// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class whose usual places or kind of room changed: how many planned times keep the old ones, who of them stays since
// more people are booked than fit, and what the yes brings along. Read and published in the timetable the Demo keeps.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/class_left_alone.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'class_left_alone_kit.dart';

void main() {
  setUpAll(tzdata.initializeTimeZones);
  const fewer = ClassChange(serviceId: 'yoga', placesBefore: 12, placesNow: 8);

  test('a change says something only for places or a room that planned times can follow', () {
    ClassChange? of({int? before = 12, int? now = 12, String kind = 'Studio'}) =>
        ClassChange.between('yoga', placesBefore: before, placesNow: now, roomKindBefore: 'Studio', roomKindNow: kind);
    expect(of(), isNull);
    expect(of(kind: ' studio '), isNull);
    expect(of(kind: ''), isNull);
    expect(of(now: null), isNull);
    expect(of(before: null), isNull);
    expect(of(now: 8)?.placesNow, 8);
    expect(of(kind: 'Hall')?.roomKindNow, 'Hall');
  });

  test('fewer places: all times are counted, the one with more bookings is named and stays, the others follow', () async {
    final studio = ClassStudio();
    final (:left, rooms: _) = await studio.commands.read(leftAloneWs, fewer, studio.calendar);
    expect(left.times, hasLength(4));
    expect([for (final s in left.staying) s.recurrenceDate], [leftAloneThursdays[1]]);
    expect(await studio.places(), [12, 12, 12, 12], reason: 'reading changes nothing');

    final done = await studio.commands.follow(leftAloneWs, fewer, studio.calendar);
    expect((done.followed, done.refusal, done.lost, done.stands), (3, null, false, false));
    expect(await studio.drafts.draft(leftAloneWs), isNull);
    final after = (await studio.commands.read(leftAloneWs, fewer, studio.calendar)).left;
    expect([for (final s in after.times) s.recurrenceDate], [leftAloneThursdays[1]]);

    // the same press again finds nothing to publish
    expect((await studio.commands.follow(leftAloneWs, fewer, studio.calendar)).followed, 0);
    expect(studio.drafts.publications, 1);
  });

  test('another kind of room: the times go to the room chosen, with the people booked', () async {
    final studio = ClassStudio();
    const hall = ClassChange(serviceId: 'yoga', roomKindNow: 'Hall');
    final (:left, :rooms) = await studio.commands.read(leftAloneWs, hall, studio.calendar);
    expect((left.times.length, left.staying.length, left.changes.length), (4, 0, 0), reason: 'no room chosen yet');
    expect([for (final r in rooms) r.id], ['hall']);

    expect((await studio.commands.follow(leftAloneWs, hall, studio.calendar, roomId: 'hall')).followed, 4);
    expect((await studio.timetable.entries(leftAloneWs)).single.roomId, 'hall');
    expect((await studio.commands.read(leftAloneWs, hall, studio.calendar)).left.times, isEmpty);
  });

  test('places and room together: a time with more bookings keeps both', () async {
    final studio = ClassStudio();
    const both = ClassChange(serviceId: 'yoga', placesBefore: 12, placesNow: 8, roomKindNow: 'Hall');
    expect((await studio.commands.follow(leftAloneWs, both, studio.calendar, roomId: 'hall')).followed, 3);
    final left = (await studio.commands.read(leftAloneWs, both, studio.calendar)).left.times;
    expect([for (final s in left) (s.recurrenceDate, s.capacity, s.roomId)], [(leftAloneThursdays[1], 12, 'studio')]);
  });

  test('refused since somebody changed the timetable: nothing changes, and the planner keeps the draft it had', () async {
    final studio = ClassStudio();
    final entry = (await studio.timetable.entries(leftAloneWs)).single;
    final mine = await studio.drafts.save(leftAloneWs, [
      EntryPlanned(entry.draft.copyWith(capacity: 5), entryId: entry.id, expectedRevision: entry.revision),
    ]);
    studio.drafts.before = () =>
        studio.timetable.saveEntry(leftAloneWs, entry.draft, id: entry.id, expectedRevision: entry.revision).then((_) {});
    final refused = await studio.commands.follow(leftAloneWs, fewer, studio.calendar);
    expect((refused.followed, refused.refusal?.code, refused.lost, refused.stands), (0, DkCode.dko05, false, false));
    expect(await studio.places(), [12, 12, 12, 12]);
    expect((await studio.drafts.draft(leftAloneWs))?.id, mine.id);

    expect((await studio.commands.follow(leftAloneWs, fewer, studio.calendar)).followed, 3, reason: 'read anew, it goes through');
  });

  test('an answer lost on the way: the same press asks for the same publication', () async {
    final studio = ClassStudio();
    studio.drafts.losesAnswer = true;
    final lost = await studio.commands.follow(leftAloneWs, fewer, studio.calendar);
    expect((lost.lost, lost.stands), (true, true));
    final revision = (await studio.timetable.entries(leftAloneWs)).single.revision;
    expect((await studio.commands.follow(leftAloneWs, fewer, studio.calendar)).followed, 3);
    expect((await studio.timetable.entries(leftAloneWs)).single.revision, revision, reason: 'nothing is changed twice');
  });
}
