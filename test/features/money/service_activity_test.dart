// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a category says of itself as an activity: read from a row and from the answer of the save, and sent as the fields
// that changed. A list that could not be read is never sent, and a rename or a move names no field of the activity.
import 'package:deskilo/features/money/application/service_category_commands.dart';
import 'package:deskilo/features/money/data/in_memory_service_category_repository.dart';
import 'package:deskilo/features/money/data/service_activity_row.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps what each save was sent.
class _Recorded extends InMemoryServiceCategories {
  final List<Map<String, Object?>> activities = [];

  @override
  Future<ServiceCategory> save(
    String workspaceId, {
    String? id,
    required String label,
    int? sortOrder,
    Map<String, Object?> activity = const {},
    required String requestId,
  }) {
    activities.add(activity);
    return super.save(workspaceId, id: id, label: label, sortOrder: sortOrder, activity: activity, requestId: requestId);
  }
}

/// A category that says [activity] of itself.
ServiceCategory _saying(ServiceActivity activity) =>
    ServiceCategory(id: 'c', code: 'c', label: 'C', sortOrder: 0, retired: false, activity: activity);

void main() {
  test('any part of the sheet filled in makes a category an activity; lists that were not read do not', () {
    for (final (part, activity) in const [
      ('a kind', ServiceActivity(variant: 'languages')),
      ('a word', ServiceActivity(words: {'en': {'sessionPractitionersTitle': 'Tutors'}})),
      ('a rule', ServiceActivity(rules: {ActivityRule.waitingList: false})),
      ('a room', ServiceActivity(roomIds: {'r1'})),
      ('a teacher', ServiceActivity(practitionerIds: {'p1'})),
    ]) {
      expect(_saying(activity).isActivity, isTrue, reason: part);
    }
    expect(_saying(const ServiceActivity()).isActivity, isFalse);
    expect(_saying(const ServiceActivity(words: {'en': {}})).isActivity, isFalse);
    expect(_saying(const ServiceActivity(roomIds: null, practitionerIds: null)).isActivity, isFalse);
  });

  const held = ServiceActivity(
    variant: 'languages',
    words: {
      'en': {'sessionPractitionersTitle': 'Tutors'},
      'de': {'sessionPractitionersTitle': 'Dozenten'},
    },
    rules: {ActivityRule.cancelHours: 24, ActivityRule.waitingList: false},
    roomIds: {'r1'},
    practitionerIds: {'p1'},
  );

  test('a row of the table and the answer of the save read the same', () {
    final row = serviceActivityFromJson(const {
      'variant': 'languages',
      'words': {'en': {'sessionPractitionersTitle': 'Tutors'}},
      'session_cancel_hours': 24,
      'session_waiting_list': false,
    });
    final answer = serviceActivityFromJson(const {
      'variant': 'languages',
      'words': {'en': {'sessionPractitionersTitle': 'Tutors'}},
      'rules': {'cancel_hours': 24, 'waiting_list': false, 'max_places': null},
      'room_ids': ['r1'],
      'practitioner_ids': <String>[],
    });
    expect(row.rules, {ActivityRule.cancelHours: 24, ActivityRule.waitingList: false});
    expect(answer.rules, row.rules);
    expect(answer.words, row.words);
    expect((row.roomIds, row.practitionerIds), (null, null), reason: 'a row does not say them');
    expect(answer.roomIds, {'r1'});
    expect(answer.practitionerIds, isEmpty);
  });

  test('only what changed is sent, null for what is taken away', () {
    expect(held.changesTo(held), isEmpty);
    const next = ServiceActivity(
      words: {'de': {'sessionPractitionersTitle': 'Dozenten'}},
      rules: {ActivityRule.cancelHours: 48},
      roomIds: {'r1', 'r2'},
    );
    final changes = held.changesTo(next);
    expect(changes, {
      'variant': null,
      'words': {'en': {'sessionPractitionersTitle': null}},
      'rules': {'cancel_hours': 48, 'waiting_list': null},
      'room_ids': ['r1', 'r2'],
      'practitioner_ids': <String>[],
    });
    final after = serviceActivityAfter(held, changes);
    expect(after.variant, isNull);
    expect(after.words, next.words);
    expect(after.rules, next.rules);
    expect(after.roomIds, {'r1', 'r2'});
    expect(after.practitionerIds, isEmpty);
  });

  test('rooms and people that could not be read are not sent', () {
    final unread = held.withPlaces(roomIds: null, practitionerIds: null);
    expect(unread.changesTo(unread), isEmpty);
    expect(unread.changesTo(const ServiceActivity(variant: 'music')).keys, isNot(contains('room_ids')));
    expect(held.changesTo(unread), isEmpty);
  });

  test('a rename and a move name no field of the activity, and leave it as it is', () async {
    final repo = _Recorded();
    final commands = ServiceCategoryCommands(repo);
    await commands.save('ws', label: 'Yoga');
    await commands.save('ws', label: 'Lessons', activity: const ServiceActivity().changesTo(held));
    final before = (await repo.categories('ws')).last;
    repo.activities.clear();
    expect(await commands.save('ws', id: before.id, label: 'Language lessons'), isNull);
    expect(await commands.move('ws', await repo.categories('ws'), 1, 0), isNull);
    expect(repo.activities, everyElement(isEmpty));
    final after = (await repo.categories('ws')).first;
    expect(after.label, 'Language lessons');
    expect(held.changesTo(after.activity), isEmpty);
  });

  test('what the server refuses of an activity has its own reason', () async {
    final commands = ServiceCategoryCommands(InMemoryServiceCategories());
    expect(
      await commands.save('ws', label: 'A', activity: {'words': {'en': {'legendFree': 'Open'}}}),
      ServiceCategoryProblem.wordsMalformed,
    );
    expect(await commands.save('ws', label: 'A', activity: {'rules': {'cancel_hours': 721}}), ServiceCategoryProblem.rulesMalformed);
    expect(await commands.categories('ws'), isEmpty, reason: 'nothing is kept of a refused save');
  });
}
