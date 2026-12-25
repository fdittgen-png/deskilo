// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes of a business under the activity they are for: the order of the groups, a pass for several activities, for
// everything or for a category that is none, a retired activity, and the cases in which nothing stands over the list.
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/sessions/domain/passes_by_activity.dart';
import 'package:flutter_test/flutter_test.dart';

/// A category called [id]; an activity with the kind [variant].
ServiceCategory _category(String id, {String? variant, bool retired = false}) => ServiceCategory(
  id: id,
  code: id,
  label: id,
  sortOrder: 0,
  retired: retired,
  activity: ServiceActivity(variant: variant),
);

final _languages = _category('Languages', variant: 'languages');
final _yoga = _category('Yoga', variant: 'studio');
final _hire = _category('Hire');
final _extras = _category('Extras');

/// A pass by its name and the categories it is limited to.
typedef _Pass = (String name, Set<String>? limits);

/// The groups of [passes] as text: what stands over each, and the names under it.
List<String> _groups(List<_Pass> passes, List<ServiceCategory>? categories) => [
  for (final group in passesByActivity(passes, categories, (pass) => pass.$2))
    '${switch (group.heading) {
      PassHeading.named => group.categories.map((c) => c.label).join('+'),
      final other => other.name,
    }}: ${group.passes.map((pass) => pass.$1).join(', ')}',
];

void main() {
  const forYoga = ('Yoga ten', {'Yoga'}), forLanguages = ('French ten', {'Languages'});
  const forBoth = ('Both', {'Yoga', 'Languages'}), forAll = ('Everything', <String>{});

  test('the activities in the order of the categories, then several, then all; the passes keep their order', () {
    expect(
      _groups(const [forAll, forBoth, forYoga, ('Yoga one', {'Yoga'}), forLanguages], [_languages, _hire, _yoga]),
      [
        'Languages: French ten',
        'Yoga: Yoga ten, Yoga one',
        'severalActivities: Both',
        'allActivities: Everything',
      ],
    );
  });

  test('a pass limited to categories of which one is an activity stands under it; to none, under its category', () {
    expect(
      _groups(const [('Mixed', {'Hire', 'Yoga'}), ('Room', {'Hire'}), forLanguages, forAll], [_hire, _yoga, _languages]),
      ['Hire: Room', 'Yoga: Mixed', 'Languages: French ten', 'allActivities: Everything'],
    );
    expect(
      _groups(const [('Room', {'Hire', 'Extras'}), ('Hall', {'Hire'}), forYoga], [_hire, _extras, _yoga]),
      ['Hire+Extras: Room', 'Hire: Hall', 'Yoga: Yoga ten'],
      reason: 'it is for both of them, and says so',
    );
  });

  test('a retired activity keeps its heading while a pass is limited to it, and is forgotten after', () {
    final retired = _category('Languages', variant: 'languages', retired: true);
    expect(_groups(const [forLanguages, forAll], [retired]), ['Languages: French ten', 'allActivities: Everything']);
    expect(_groups(const [('Room', {'Hire'}), forAll], [retired, _hire]), ['none: Room, Everything']);
  });

  test('an activity that only names its rooms has a heading like any other', () {
    const pottery = ServiceCategory(
      id: 'Pottery',
      code: 'pottery',
      label: 'Pottery',
      sortOrder: 0,
      retired: false,
      activity: ServiceActivity(roomIds: {'kiln'}),
    );
    expect(_groups(const [('Clay', {'Pottery'}), forAll], const [pottery]), ['Pottery: Clay', 'allActivities: Everything']);
  });

  test('nothing stands over the list without activities, without categories, or over a single group', () {
    const passes = [forAll, ('Room', {'Hire'})];
    expect(_groups(passes, [_hire, _extras]), ['none: Everything, Room']);
    expect(_groups(passes, null), ['none: Everything, Room']);
    expect(_groups(const [forYoga, ('Yoga one', {'Yoga'})], [_yoga, _languages]), ['none: Yoga ten, Yoga one']);
    expect(_groups(const [forAll], [_yoga]), ['none: Everything']);
    expect(_groups(const [], [_yoga]), isEmpty);
  });

  test('a pass whose limits are not known, or name no category there is, stands first and under nothing', () {
    expect(
      _groups(const [forYoga, ('New', null), ('Old', {'gone'}), forAll], [_yoga]),
      ['none: New, Old', 'Yoga: Yoga ten', 'allActivities: Everything'],
    );
  });
}
