// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5852 -- a form left open on the shared tablet: it closes by itself, what it books has the time of now, and a badge that
// was refused leaves everything chosen.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:deskilo/core/settings/active_settings.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/kiosk/domain/form_patience.dart';
import 'package:deskilo/features/kiosk/presentation/widgets/left_alone.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/kiosk_screen.dart';

class _Clock implements Clock {
  _Clock(this.instant);
  DateTime instant;
  @override
  DateTime now() => instant;
}

/// A server that answers when the test says so.
class _SlowServer extends FakeReservationRepository {
  final answer = Completer<void>();

  @override
  Future<KioskIdentity> kioskIdentify({required String workspaceId, required String badgeToken}) async {
    await answer.future;
    return super.kioskIdentify(workspaceId: workspaceId, badgeToken: badgeToken);
  }
}

final _en = AppLocalizationsEn();
final _question = find.byType(StillThere);
final _badge = find.byKey(const ValueKey('kiosk-badge-field'));
final _reserve = find.byKey(const ValueKey('kiosk-reserve'));

/// The two times of the shared tablet as the business set them.
SettingsSet _patience({required int quiet, required int answer}) {
  final values = {'kiosk.form_quiet_seconds': quiet, 'kiosk.form_answer_seconds': answer};
  return SettingsSet({
    for (final key in values.keys)
      key: SettingDefinition(
        key: key,
        type: SettingType.duration,
        defaultValue: 1,
        unit: 'seconds',
        group: 'booking',
        scopes: {SettingScope.workspace},
        editPermission: 'workspaceSettings',
      ),
  }, values);
}

DateTime _at(int hour, [int minute = 0]) =>
    WorkspaceTime.at(kTestNow.year, kTestNow.month, kTestNow.day, hour, minute);

Future<void> _open(WidgetTester tester) async {
  await tester.tapAt(seatCenter(tester));
  await tester.pumpAndSettle();
  expect(_badge, findsOneWidget);
}

Future<void> _present(WidgetTester tester, String code) async {
  await tester.enterText(_badge, code);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// Lets the question stand for [seconds], counted one by one.
Future<void> _leave(WidgetTester tester, int seconds) async {
  for (var s = 0; s < seconds; s++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pump();
}

Future<void> _wait(WidgetTester tester, Duration time) async {
  await tester.pump(time);
  await tester.pumpAndSettle();
}

bool _chosen(WidgetTester tester, Finder chip) =>
    tester.getSemantics(chip).flagsCollection.isSelected == Tristate.isTrue;

void main() {
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));
  tearDownAll(WorkspaceTime.reset);

  final quiet = FormPatience.defaults.quiet;
  final answer = FormPatience.defaults.answer;

  group('the time', () {
    testWidgets('a form opened at 9 books from the time the badge is shown', (tester) async {
      final clock = _Clock(_at(9));
      final server = await pumpKiosk(tester, clock: clock, granularity: BookingGranularity.halfDay);
      await _open(tester);
      clock.instant = _at(10, 10);
      await _present(tester, 'badge-1');
      expect(server.kioskActs.single.startsAt, _at(10, 10));
      await _wait(tester, const Duration(seconds: 5));
    });

    testWidgets('a time that is over gives way to the next one, which the badge is asked for again', (tester) async {
      final clock = _Clock(_at(9));
      final server = await pumpKiosk(tester, clock: clock, granularity: BookingGranularity.halfDay);
      await _open(tester);
      clock.instant = _at(14, 5);
      await _present(tester, 'badge-1');
      expect(server.kioskActs, isEmpty);
      expect(find.text(_en.spaceActTimeMoved), findsOneWidget);
      await _present(tester, 'badge-1');
      final act = server.kioskActs.single;
      expect(act.startsAt, _at(14, 5));
      expect(act.endsAt!.isAfter(_at(14, 5)), isTrue);
      await _wait(tester, const Duration(seconds: 5));
    });

    testWidgets('the open form goes on with the clock by itself', (tester) async {
      final clock = _Clock(_at(9));
      await pumpKiosk(tester, clock: clock, granularity: BookingGranularity.halfDay);
      await _open(tester);
      String shown() => tester.widget<Text>(find.byKey(const ValueKey('kiosk-period-range'))).data!;
      final before = shown();
      clock.instant = _at(9, 40);
      await tester.tap(find.byKey(const ValueKey('kiosk-period-range')), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 30));
      await tester.tap(find.byKey(const ValueKey('kiosk-period-range')), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 31));
      expect(shown(), isNot(before));
      expect(find.text(_en.spaceActTimeMoved), findsNothing, reason: 'the morning is still the morning');
    });
  });

  group('left alone', () {
    testWidgets('the form asks after a minute and closes when nobody answers', (tester) async {
      await pumpKiosk(tester, clock: _Clock(_at(10)));
      await _open(tester);
      await tester.tap(_reserve);
      await tester.enterText(_badge, 'half a co');
      await _wait(tester, quiet - const Duration(seconds: 1));
      expect(_question, findsNothing);
      await _wait(tester, const Duration(seconds: 2));
      expect(_question, findsOneWidget);
      await _leave(tester, answer.inSeconds);
      await tester.pumpAndSettle();
      expect(_question, findsNothing);
      expect(_badge, findsNothing);
      await _open(tester);
      expect(tester.widget<EditableText>(find.descendant(of: _badge, matching: find.byType(EditableText))).controller.text, '');
      expect(tester.widget<ChoiceChip>(_reserve).selected, isFalse);
    });

    testWidgets('it waits as long as the business set', (tester) async {
      await pumpKiosk(tester, clock: _Clock(_at(10)), extra: [
        activeSettingsProvider.overrideWithValue(_patience(quiet: 120, answer: 30)),
      ]);
      await _open(tester);
      await _wait(tester, const Duration(seconds: 119));
      expect(_question, findsNothing);
      await _wait(tester, const Duration(seconds: 2));
      expect(find.text(_en.kioskStillThereBody(30)), findsOneWidget);
      await _leave(tester, 29);
      expect(_question, findsOneWidget);
      await _leave(tester, 1);
      await _wait(tester, Duration.zero);
      expect(_badge, findsNothing);
    });

    test('each time has its default while the settings are not read and on a server that does not know them', () {
      for (final settings in [null, SettingsSet.defaults(const [])]) {
        final patience = FormPatience.of(settings);
        expect((patience.quiet, patience.answer), (const Duration(seconds: 60), const Duration(seconds: 15)));
      }
    });

    testWidgets('a touch and a key start the count again', (tester) async {
      await pumpKiosk(tester, clock: _Clock(_at(10)));
      await _open(tester);
      final most = quiet - const Duration(seconds: 5);
      await _wait(tester, most);
      await tester.tap(_reserve);
      await _wait(tester, most);
      expect(_question, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await _wait(tester, most);
      expect(_question, findsNothing);
      await _wait(tester, const Duration(seconds: 10));
      expect(_question, findsOneWidget);
    });

    testWidgets('somebody who is still there keeps what was chosen, and more time when they ask for it', (tester) async {
      await pumpKiosk(tester, clock: _Clock(_at(10)));
      await _open(tester);
      await tester.tap(_reserve);
      await _wait(tester, quiet);
      await _tap(tester, 'kiosk-still-there-yes');
      expect(tester.widget<ChoiceChip>(_reserve).selected, isTrue);
      await _wait(tester, quiet);
      await _tap(tester, 'kiosk-still-there-more');
      await _wait(tester, quiet * 4);
      expect(_question, findsNothing);
      await _wait(tester, quiet);
      expect(_question, findsOneWidget);
    });

    testWidgets('a picker over the form goes with it', (tester) async {
      await pumpKiosk(tester, clock: _Clock(_at(10)), granularity: BookingGranularity.minutes15);
      await _open(tester);
      await _tap(tester, 'kiosk-period-end');
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await _wait(tester, quiet);
      expect(_question, findsOneWidget);
      await _leave(tester, answer.inSeconds + 1);
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsNothing);
      expect(_badge, findsNothing);
      expect(find.byKey(const ValueKey('kiosk-plan-canvas')), findsOneWidget);
    });

    testWidgets('nobody is asked while the answer to a badge is on its way', (tester) async {
      final server = _SlowServer();
      await pumpKiosk(tester, clock: _Clock(_at(10)), repo: server);
      await _open(tester);
      await tester.enterText(_badge, 'badge-1');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(quiet * 2);
      await tester.pump(const Duration(seconds: 1));
      expect(_question, findsNothing);
      server.answer.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('kiosk-success-card')), findsOneWidget);
      await _wait(tester, const Duration(seconds: 5));
    });

    testWidgets('a screen reader reads the question out, and leaves the time to answer it', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final semantics = tester.ensureSemantics();
      await pumpKiosk(tester, clock: _Clock(_at(10)));
      await _open(tester);
      await _wait(tester, quiet);
      expect(find.bySemanticsLabel(_en.kioskStillThereTitle), findsOneWidget);
      await _leave(tester, answer.inSeconds * 2);
      expect(_question, findsOneWidget);
      expect(find.bySemanticsLabel(_en.kioskStillThereBody(quiet.inSeconds)), findsOneWidget, reason: 'said once');
      await _tap(tester, 'kiosk-still-there-yes');
      semantics.dispose();
    });
  });

  group('a badge that failed', () {
    testWidgets('the form is there again with the choices and the reason, not with the code', (tester) async {
      final semantics = tester.ensureSemantics();
      final server = await pumpKiosk(tester, clock: _Clock(_at(10)));
      await _open(tester);
      await tester.tap(_reserve);
      await _present(tester, 'bad-badge');
      expect(find.descendant(of: find.byKey(const ValueKey('kiosk-badge-refused')), matching: find.text('Badge not recognized.')), findsOneWidget);
      expect(_chosen(tester, _reserve), isTrue);
      expect(find.text('bad-badge'), findsNothing);
      await _present(tester, 'badge-1');
      expect(server.kioskActs.single.badgeToken, 'badge-1');
      expect(find.byKey(const ValueKey('kiosk-success-card')), findsOneWidget);
      await _wait(tester, const Duration(seconds: 5));
      semantics.dispose();
    });

    testWidgets('a form closed before the answer came still says what became of the badge', (tester) async {
      final server = _SlowServer();
      await pumpKiosk(tester, clock: _Clock(_at(10)), repo: server);
      await _open(tester);
      await tester.enterText(_badge, 'bad-badge');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(seconds: 1));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_reserve, findsNothing);
      server.answer.complete();
      await tester.pumpAndSettle();
      expect(find.text('Badge not recognized.'), findsOneWidget);
    });
  });
}
