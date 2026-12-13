// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4829 -- the word a calendar address calls busy times by follows the language the app is shown in: an address made
// while the app spoke French is renamed once the app speaks English, the address itself kept; one already in the
// language, or no address at all, is left alone. Each language's word fits the server's check (1-40 characters), and
// the feed sheet says the word the other calendar will show.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_me_calendar_feed.dart';
import 'package:deskilo/features/me/application/me_calendar_feed_commands.dart';
import 'package:deskilo/features/me/domain/me_calendar_feed.dart';
import 'package:deskilo/features/me/presentation/me_calendar_feed_sheet.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'me_app.dart';

const _languages = ['en', 'de', 'fr', 'es', 'it'];

String _busyWord(String language) =>
    (jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync())
            as Map<String, Object?>)['meCalendarFeedBusyWord']!
        as String;

void main() {
  test('an address made in French is renamed in English; its address and detail stay', () async {
    final repo = DemoMeCalendarFeedRepository();
    final commands = MeCalendarFeedCommands(repo);
    final made = await commands.make(
      MeCalendarFeedDetail.busy,
      busyWord: _busyWord('fr'),
    );

    expect(await commands.follow(busyWord: _busyWord('en')), isTrue);
    final now = await repo.read();
    expect(now.busyLabel, 'Busy');
    expect(now.detail, MeCalendarFeedDetail.busy);
    expect(
      now.madeAt,
      made.madeAt,
      reason: 'renaming the busy times is not a new address',
    );
  });

  test(
    'an address already in the language, or none at all, is left alone',
    () async {
      final repo = DemoMeCalendarFeedRepository();
      final commands = MeCalendarFeedCommands(repo);
      expect(
        await commands.follow(busyWord: 'Busy'),
        isFalse,
        reason: 'no address',
      );
      await commands.make(MeCalendarFeedDetail.busy, busyWord: 'Busy');
      expect(await commands.follow(busyWord: 'Busy'), isFalse);
      await commands.remove();
      expect(await commands.follow(busyWord: 'Occupé'), isFalse);
      expect((await repo.read()).active, isFalse);
    },
  );

  test('every language\'s busy word fits the server\'s check of 1 to 40 characters', () {
    for (final language in _languages) {
      final word = _busyWord(language);
      expect(word.trim().length, inInclusiveRange(1, 40), reason: language);
    }
  });

  testWidgets(
    'the feed sheet says what the other calendar calls the busy times',
    (tester) async {
      await pumpApp(
        tester,
        const Material(child: MeCalendarFeedSheet()),
        overrides: [
          meCalendarFeedRepositoryProvider.overrideWithValue(
            DemoMeCalendarFeedRepository(),
          ),
          meCalendarFeedBackendProvider.overrideWithValue(
            'https://abc.supabase.co',
          ),
        ],
      );
      await tester.pumpAndSettle();
      final shown = tester
          .widget<Text>(
            find.byKey(const ValueKey('me-calendar-feed-busy-word')),
          )
          .data!;
      expect(shown, contains('“Busy”'));
    },
  );

  testWidgets(
    'opening Me in English renames the address a French session made',
    (tester) async {
      final repo = DemoMeCalendarFeedRepository();
      await MeCalendarFeedCommands(repo)
          .make(MeCalendarFeedDetail.busy, busyWord: _busyWord('fr'));
      final router = await pumpMeApp(
        tester,
        workspace: FakeWorkspaceRepository(workspaces: []),
        size: const Size(1440, 900),
        extraOverrides: [
          personalShellEnabledProvider.overrideWithValue(true),
          meCalendarFeedRepositoryProvider.overrideWithValue(repo),
        ],
      );
      await goTo(tester, router, '/me');
      expect((await repo.read()).busyLabel, 'Busy');
    },
  );
}
