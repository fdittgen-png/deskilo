// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which classes a business shows in Me. A read that failed shows the failure with Try again, never an empty list. A manager
// publishes a class to its members, while "all accounts" stays closed until the business and its teacher allow public
// classes. Every choice is one of the kit's committing controls: a refused one shows why under it, which shows the saved
// value again. The classes narrow by class, teacher, level and day.
import 'package:deskilo/core/ui/form_commit_controls.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/presentation/class_publishing.dart';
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
  Future<void> reserve(String workspace, String id, String? cancel) async =>
      calls.add('reserve $workspace $id $cancel');

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) =>
      throw UnimplementedError('buying is read in class_directory_buy_test.dart');

  @override
  Future<ClassBuyOutcome> buy(
    String workspace,
    String session,
    String? product, {
    bool monthly = false,
    required String requestId,
    PersonalInfo? buyer,
  }) => throw UnimplementedError('buying is read in class_directory_buy_test.dart');

  @override
  Future<ClassPurchase> release(String workspace, String purchase) =>
      throw UnimplementedError('buying is read in class_directory_buy_test.dart');
}

ClassListing _yoga({bool public = false, ClassAudience audience = ClassAudience.off}) => ClassListing(
  id: 'c1',
  workspace: 'ws-1',
  service: 'Yoga',
  name: 'Studio Lumière',
  teacher: 'Ana',
  start: DateTime.utc(2026, 12, 14, 9),
  end: DateTime.utc(2026, 12, 14, 10),
  capacity: 12,
  left: 2,
  public: public,
  audience: audience,
  serviceId: 's-yoga',
  level: 'Beginner',
  practitioner: 'p-ana',
  timeZone: 'America/New_York',
);

ClassListing _pilates() => ClassListing(
  id: 'c2',
  workspace: 'ws-1',
  service: 'Pilates',
  name: 'Studio Lumière',
  teacher: 'Tom',
  start: DateTime.utc(2026, 12, 14, 18),
  end: DateTime.utc(2026, 12, 14, 19),
  capacity: 6,
  left: 1,
  serviceId: 's-pilates',
  level: 'Intermediate',
  practitioner: 'p-tom',
);

Future<void> _open(WidgetTester tester, _Directory directory, {Size size = const Size(1200, 900)}) async {
  await pumpApp(
    tester,
    const Scaffold(body: ClassPublishingButton(workspace: 'ws-1')),
    overrides: [...formatPinOverrides(), classDirectoryProvider.overrideWith((ref, _) => directory)],
    size: size,
  );
  await tester.tap(_key('publish-classes'));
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
    await _open(
      tester,
      _Directory([
        Exception('offline'),
        ClassFeed(items: [_yoga()]),
      ]),
    );
    expect(_key('read-failure'), findsOneWidget);
    expect(_key('published-class-c1'), findsNothing);
    await tester.tap(_key('class-directory-retry'));
    await _frames(tester);
    expect(_key('read-failure'), findsNothing);
    expect(_key('published-class-c1'), findsOneWidget);
  });

  testWidgets('the service, the teacher and the level narrow the classes; nothing matching says so', (tester) async {
    final directory = _Directory([
      ClassFeed(items: [_yoga(), _pilates()]),
    ]);
    await _open(tester, directory, size: const Size(390, 1200));
    expect(_key('published-class-c1'), findsOneWidget);
    expect(_key('published-class-c2'), findsOneWidget);

    await tester.tap(_key('class-filter-service-s-pilates'));
    await _frames(tester);
    expect(_key('published-class-c1'), findsNothing);
    expect(_key('published-class-c2'), findsOneWidget);

    await tester.tap(_key('class-filter-level-Beginner'));
    await _frames(tester);
    expect(_key('class-filter-none'), findsOneWidget);

    await tester.tap(_key('class-filter-service-all'));
    await _frames(tester);
    expect(_key('published-class-c1'), findsOneWidget, reason: 'the beginner yoga class again');
    expect(_key('published-class-c2'), findsNothing);

    await tester.tap(_key('class-filter-practitioner-p-tom'));
    await _frames(tester);
    expect(_key('class-filter-none'), findsOneWidget, reason: 'Tom gives no beginner class');
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: a day chosen shows its classes alone, with the other filters, and all days '
        'again', (tester) async {
      final barre = ClassListing(
        id: 'c3',
        workspace: 'ws-1',
        service: 'Barre',
        start: DateTime.utc(2026, 12, 15, 9),
        end: DateTime.utc(2026, 12, 15, 10),
        capacity: 4,
        left: 2,
        serviceId: 's-barre',
      );
      await _open(
        tester,
        _Directory([
          ClassFeed(items: [_yoga(), _pilates(), barre]),
        ]),
        size: size,
      );
      final monday = _key('class-date-${DateTime(2026, 12, 14)}');
      final tuesday = _key('class-date-${DateTime(2026, 12, 15)}');
      expect(
        find.descendant(of: monday, matching: find.text('2')),
        findsOneWidget,
        reason: 'two classes on Monday',
      );

      // the chips scroll sideways on a phone
      Future<void> choose(Finder chip) async {
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await _frames(tester);
      }

      await choose(tuesday);
      expect(_key('published-class-c3'), findsOneWidget);
      expect(_key('published-class-c1'), findsNothing);

      await choose(monday);
      expect(_key('published-class-c3'), findsNothing);
      await tester.tap(_key('class-filter-service-s-pilates'));
      await _frames(tester);
      expect(_key('published-class-c1'), findsNothing, reason: 'the day and the service narrow together');
      expect(_key('published-class-c2'), findsOneWidget);
      await tester.tap(_key('class-filter-service-all'));
      await _frames(tester);

      await choose(_key('class-date-null'));
      expect(_key('published-class-c1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('classes of one day offer no day to choose', (tester) async {
    await _open(
      tester,
      _Directory([
        ClassFeed(items: [_yoga(), _pilates()]),
      ]),
    );
    expect(_key('class-date-null'), findsNothing);
  });

  testWidgets('a manager publishes a class to members; all accounts waits for the public switch', (tester) async {
    final directory = _Directory([
      ClassFeed(configure: true, items: [_yoga()]),
    ]);
    await _open(tester, directory);

    final registered = tester.widget<ChoiceChip>(_key('class-c1-registered'));
    expect(registered.onSelected, isNull, reason: 'a class may not be public before both consents');

    await tester.tap(_key('class-c1-members'));
    await _frames(tester);

    expect(directory.calls, ['publish ws-1 listing c1 members']);
  });

  testWidgets('the three publication choices are the kit committing controls; a refusal shows and reverts', (
    tester,
  ) async {
    final directory = _Directory([
      ClassFeed(
        configure: true,
        teachers: const [ClassTeacherOptIn(id: 't1', workspace: 'ws-1', name: 'Ana', enabled: false)],
        items: [_yoga()],
      ),
    ]);
    await _open(tester, directory);

    expect(tester.widget(_key('workspace-public-classes')), isA<AppCommitSwitchRow>());
    expect(tester.widget(_key('class-teacher-t1')), isA<AppCommitSwitchRow>());
    expect(tester.widget(_key('class-audience-c1')), isA<AppCommitChoiceChips<ClassAudience>>());
    expect(find.byType(Switch), findsNWidgets(2));

    directory.refuse = Exception('offline');
    await tester.tap(_key('workspace-public-classes'));
    await _frames(tester);

    expect(directory.calls, ['publish ws-1 workspace null on']);
    expect(_key('kit-commit-failure'), findsOneWidget);
    final row = find.descendant(of: _key('workspace-public-classes'), matching: find.byType(SwitchListTile));
    expect(tester.widget<SwitchListTile>(row).value, isFalse);
  });
}
