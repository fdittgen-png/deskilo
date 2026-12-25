// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A meeting open on two devices and changed on both: the second one is told
// so, keeps what was typed, and reads the meeting again before it changes it.
// What shows the meeting under the form follows, whatever becomes of the form.
import 'package:deskilo/core/demo/data/demo_me_meetings.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/application/me_meeting_commands.dart';
import 'package:deskilo/features/me/domain/me_meeting.dart';
import 'package:deskilo/features/me/presentation/me_meeting_form.dart';
import 'package:deskilo/features/me/presentation/me_meeting_sheet.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _message = ValueKey('form-sheet-error');
const _readAgain = ValueKey('me-meeting-read-again');
const _title = ValueKey('me-meeting-title');
const _save = ValueKey('me-meeting-save');
const _meeting = 'demo-meeting-1';

/// The Demo's meetings; the requests its saves named, and a refusal or a lost
/// answer where a test asks for one.
class _Meetings extends DemoMeMeetings {
  _Meetings() : super(DemoFixture.build());

  final requestIds = <String>[];

  /// The next save arrives, and its answer is lost.
  bool loseNext = false;

  /// The next read gets no answer.
  bool failRead = false;

  @override
  Future<MeMeetingSaveAnswer> save(MeMeetingDraft draft) async {
    requestIds.add(draft.requestId);
    final answer = await super.save(draft);
    if (loseNext) {
      loseNext = false;
      throw StateError('answer lost');
    }
    return answer;
  }

  @override
  Future<MeMeeting> read(String id) async {
    if (failRead) {
      failRead = false;
      throw StateError('no answer');
    }
    return super.read(id);
  }

  /// The other device changes the meeting, from what stands.
  Future<void> elsewhere({required String title, Duration later = Duration.zero}) async {
    final m = await super.read(_meeting);
    await super.save(
      MeMeetingDraft(
        requestId: 'elsewhere-$title',
        id: m.id,
        revision: m.revision,
        title: title,
        startsAt: m.startsAt.add(later),
        endsAt: m.endsAt.add(later),
        place: m.place,
        guests: [for (final g in m.guests) g.id],
      ),
    );
  }
}

/// Opens the form over [meeting] (null: a new one) and answers what it closed
/// with.
Future<List<bool>> _open(
  WidgetTester tester,
  _Meetings meetings,
  MeMeeting? meeting, {
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  final closed = <bool>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => closed.add(
            await showMeMeetingForm(
              context,
              MeMeetingCommands(meetings),
              now: () => demoSeedNow,
              toChange: meeting == null ? null : (meeting: meeting, readAgain: () {}),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
    size: const Size(390, 844),
    locale: locale,
    textScale: textScale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return closed;
}

/// Writes [title] and saves.
Future<void> _change(WidgetTester tester, String title) async {
  await tester.enterText(find.byKey(_title), title);
  await tester.tap(find.byKey(_save));
  await tester.pumpAndSettle();
}

/// The words the title field holds.
String _typed(WidgetTester tester) => tester
    .widget<EditableText>(find.descendant(of: find.byKey(_title), matching: find.byType(EditableText)))
    .controller
    .text;

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('$locale: the second device is told, reads again and saves its change', (tester) async {
      final l10n = lookupAppLocalizations(locale);
      final meetings = _Meetings();
      final opened = await meetings.read(_meeting);
      final closed = await _open(tester, meetings, opened, locale: locale, textScale: 2);
      await meetings.elsewhere(title: 'By phone', later: const Duration(days: 1));

      await _change(tester, 'At the desk');
      expect(find.descendant(of: find.byKey(_message), matching: find.text(l10n.meMeetingChangedMeanwhile)), findsOneWidget);
      expect(find.widgetWithText(TextButton, l10n.meMeetingReadAgain), findsOneWidget);
      expect(tester.getSize(find.byKey(_readAgain)).height, greaterThanOrEqualTo(48));
      expect(tester.getRect(find.byKey(_save)).bottom, lessThanOrEqualTo(844), reason: 'the buttons stay in view');
      expect(_typed(tester), 'At the desk', reason: 'what was typed stays until the person reads again');
      expect((await meetings.read(_meeting)).title, 'By phone');
      expect(tester.takeException(), isNull);

      // in text of twice the size the message scrolls, its button at its end
      await tester.ensureVisible(find.byKey(_readAgain));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_readAgain));
      await tester.pumpAndSettle();
      expect(find.byKey(_message), findsNothing);
      expect(_typed(tester), 'By phone');

      await _change(tester, 'At the desk');
      expect(closed, [true]);
      final stands = await meetings.read(_meeting);
      expect(stands.title, 'At the desk');
      expect(stands.startsAt, opened.startsAt.add(const Duration(days: 1)), reason: 'the other change stands too');
    });
  }

  testWidgets('a save pressed again after a lost answer, corrected or not, is one meeting', (tester) async {
    final meetings = _Meetings();
    Iterable<String> mine() => meetings
        .calendarMeetings(DateTime(2000), DateTime(2100))
        .where((m) => m.state == 'organiser' && m.id != _meeting)
        .map((m) => m.title);
    final closed = await _open(tester, meetings, null);
    meetings.loseNext = true;
    await _change(tester, 'Reveiw');
    expect(find.byKey(_message), findsOneWidget);
    expect(find.byKey(_readAgain), findsNothing, reason: 'nobody else changed it');
    await _change(tester, 'Review');
    expect(closed, [true]);
    expect(meetings.requestIds.toSet(), hasLength(1));
    expect(mine(), ['Review']);
  });

  testWidgets('each opened form has a request of its own', (tester) async {
    final meetings = _Meetings();
    await _open(tester, meetings, null);
    await _change(tester, 'Review');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _change(tester, 'Review');
    expect(meetings.requestIds.toSet(), hasLength(2));
  });

  testWidgets('read again without an answer says so and can be pressed again', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final meetings = _Meetings();
    await _open(tester, meetings, await meetings.read(_meeting));
    await meetings.elsewhere(title: 'By phone');
    await _change(tester, 'At the desk');
    meetings.failRead = true;
    await tester.tap(find.byKey(_readAgain));
    await tester.pumpAndSettle();
    expect(find.text(l10n.meMeetingActionFailed), findsOneWidget);
    expect(_typed(tester), 'At the desk');
    await tester.tap(find.byKey(_readAgain));
    await tester.pumpAndSettle();
    expect(_typed(tester), 'By phone');
  });

  for (final (name, calledOff, stands) in const [
    ('changed', false, 'By phone'),
    ('called off', true, 'Called off'),
  ]) {
    testWidgets('the panel under the form shows the meeting that was $name elsewhere, once it was read again and the form '
        'is left without saving', (tester) async {
      final meetings = _Meetings();
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) =>
                TextButton(onPressed: () => showMeMeetingSheet(context, _meeting), child: const Text('open')),
          ),
        ),
        size: const Size(390, 844),
        overrides: [
          ...standardTestOverrides(clock: FixedClock(demoSeedNow)),
          meMeetingRepositoryProvider.overrideWithValue(meetings),
        ],
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('me-meeting-change')));
      await tester.pumpAndSettle();
      await meetings.elsewhere(title: 'By phone');
      await _change(tester, 'At the desk');
      if (calledOff) await meetings.cancel(_meeting);
      await tester.tap(find.byKey(_readAgain));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('form-sheet-cancel')));
      await tester.pumpAndSettle();
      if (find.byKey(const ValueKey('unsaved-changes-discard')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('unsaved-changes-discard')));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(_title), findsNothing, reason: 'the form is closed');
      final panel = find.byKey(const ValueKey('me-meeting'));
      expect(find.descendant(of: panel, matching: find.text(stands)), findsOneWidget);
    });
  }

  testWidgets('read again of a meeting called off meanwhile says that it is gone', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final meetings = _Meetings();
    await _open(tester, meetings, await meetings.read(_meeting));
    await meetings.elsewhere(title: 'By phone');
    await _change(tester, 'At the desk');
    await meetings.cancel(_meeting);
    await tester.tap(find.byKey(_readAgain));
    await tester.pumpAndSettle();
    expect(find.text(l10n.meMeetingGone), findsOneWidget);
    expect(find.byKey(_readAgain), findsNothing);
  });

  testWidgets('a new meeting whose answer was lost and that another device changed is read in the calendar', (
    tester,
  ) async {
    final meetings = _Meetings();
    final closed = await _open(tester, meetings, null);
    meetings.loseNext = true;
    await _change(tester, 'Review');
    final made = await meetings.read('demo-meeting-3');
    await meetings.save(
      MeMeetingDraft(
        requestId: 'elsewhere',
        id: made.id,
        revision: made.revision,
        title: 'By phone',
        startsAt: made.startsAt,
        endsAt: made.endsAt,
      ),
    );
    await _change(tester, 'Review 2');
    await tester.tap(find.byKey(_readAgain));
    await tester.pumpAndSettle();
    expect(closed, [true], reason: 'the caller reads the calendar again, where the meeting is');
    expect((await meetings.read(made.id)).title, 'By phone');
  });
}
