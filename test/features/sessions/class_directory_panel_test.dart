// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4993 -- the class directory reads one typed page: a read that failed shows the failure with Try again (never an
// empty directory) and Try again reads the page; a person books a class with places left and the page then offers its
// cancellation; a manager publishes a class to its members, while "all accounts" stays closed until the business and
// its teacher allow public classes. #5000 -- the three publication choices are the kit's committing controls: a refused
// publication shows its refusal under the switch, which shows the saved value again.
import 'package:deskilo/core/ui/form_commit_controls.dart';
import 'package:deskilo/features/sessions/presentation/class_directory_panel.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

/// A directory that answers each read with the next of [answers] (an error is thrown) and records what it was asked.
class _Directory implements ClassDirectory {
  _Directory(this.answers);

  /// Each a [ClassFeed] answered or an [Exception] thrown.
  final List<Object> answers;
  final calls = <String>[];

  /// Thrown by every publication when set.
  Exception? refuse;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async {
    final next = answers.length > 1 ? answers.removeAt(0) : answers.single;
    if (next is ClassFeed) return next;
    throw next as Exception;
  }

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {
    calls.add('publish $workspace $kind $id $value');
    if (refuse case final error?) throw error;
  }

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async => calls.add('reserve $workspace $id $cancel');
}

ClassListing _yoga({
  SessionBookingState state = SessionBookingState.unknown,
  bool public = false,
  ClassAudience audience = ClassAudience.off,
}) => ClassListing(
  id: 'c1',
  workspace: 'ws-1',
  service: 'Yoga',
  start: DateTime.utc(2026, 12, 14, 9),
  end: DateTime.utc(2026, 12, 14, 10),
  capacity: 12,
  left: 2,
  state: state,
  public: public,
  audience: audience,
  booking: state == SessionBookingState.booked ? 'b1' : null,
);

Future<void> _open(WidgetTester tester, _Directory directory, {String? workspace}) async {
  await pumpApp(
    tester,
    Scaffold(body: ClassDirectoryButton(workspace: workspace)),
    overrides: [...formatPinOverrides(), classDirectoryProvider.overrideWith((ref, _) => directory)],
    size: const Size(1200, 900),
  );
  await tester.tap(_key(workspace == null ? 'discover-classes' : 'publish-classes'));
  await _frames(tester);
}

/// Lets the task open and the read answer, without waiting for every animation to end.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a failed read shows the failure with Try again, and Try again reads the page', (tester) async {
    final directory = _Directory([Exception('offline'), ClassFeed(items: [_yoga()])]);
    await _open(tester, directory);

    expect(_key('read-failure'), findsOneWidget);
    expect(_key('published-class-c1'), findsNothing);

    await tester.tap(_key('class-directory-retry'));
    await _frames(tester);

    expect(_key('read-failure'), findsNothing);
    expect(_key('published-class-c1'), findsOneWidget);
  });

  testWidgets('a person books a class with places left, and is then offered its cancellation', (tester) async {
    final directory = _Directory([
      ClassFeed(items: [_yoga()]),
      ClassFeed(items: [_yoga(state: SessionBookingState.booked)]),
    ]);
    await _open(tester, directory);

    await tester.tap(_key('class-book-c1'));
    await _frames(tester);

    expect(directory.calls, ['reserve ws-1 c1 null']);
    expect(_key('class-cancel-c1'), findsOneWidget);
    expect(_key('class-book-c1'), findsNothing);
  });

  testWidgets('a manager publishes a class to members; all accounts waits for the public switch', (tester) async {
    final directory = _Directory([ClassFeed(configure: true, items: [_yoga()])]);
    await _open(tester, directory, workspace: 'ws-1');

    final registered = tester.widget<ChoiceChip>(_key('class-c1-registered'));
    expect(registered.onSelected, isNull, reason: 'a class may not be public before both consents');

    await tester.tap(_key('class-c1-members'));
    await _frames(tester);

    expect(directory.calls, ['publish ws-1 listing c1 members']);
  });

  testWidgets('the three publication choices are the kit committing controls; a refusal shows and reverts', (tester) async {
    final directory = _Directory([
      ClassFeed(
        configure: true,
        teachers: const [ClassTeacherOptIn(id: 't1', workspace: 'ws-1', name: 'Ana', enabled: false)],
        items: [_yoga()],
      ),
    ]);
    await _open(tester, directory, workspace: 'ws-1');

    expect(tester.widget(_key('workspace-public-classes')), isA<AppCommitSwitchRow>());
    expect(tester.widget(_key('class-teacher-t1')), isA<AppCommitSwitchRow>());
    expect(tester.widget(_key('class-audience-c1')), isA<AppCommitChoiceChips<ClassAudience>>());
    expect(find.byType(Switch), findsNWidgets(2));

    directory.refuse = Exception('offline');
    await tester.tap(_key('workspace-public-classes'));
    await _frames(tester);

    expect(directory.calls, ['publish ws-1 workspace null on']);
    expect(find.byKey(CommitKeys.failure), findsOneWidget);
    final row = find.descendant(of: _key('workspace-public-classes'), matching: find.byType(SwitchListTile));
    expect(tester.widget<SwitchListTile>(row).value, isFalse);
  });
}
