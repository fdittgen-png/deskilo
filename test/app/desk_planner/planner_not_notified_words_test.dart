// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After Publish with the notices off, the planner says that nobody was told, in the word the business has for its
// people: a practice's are clients, a studio's are members.
import 'package:deskilo/app/desk_planner/desk_planner_edits.dart' show PlanChangeWords;
import 'package:deskilo/app/desk_planner/desk_planner_kept.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/l10n/lexicon.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/workspace/presentation/kind_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

void main() {
  tearDown(Lexicon.reset);

  for (final (kind, sentence) in const [
    ('practice', 'Clients are not notified: notices are off.'),
    ('salon', 'Clients are not notified: notices are off.'),
    ('studio', 'Members are not notified: notices are off.'),
  ]) {
    for (final width in const [390.0, 768.0, 1440.0]) {
      testWidgets('a $kind reads its own word, ${width.round()} wide', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Lexicon.installKindWords(kindWordsOf(kind));
        await tester.pumpWidget(
          ProviderScope(
            overrides: formatPinOverrides(),
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showKeptSessions(
                      context,
                      published: PlanPublished(
                        applied: 1,
                        kept: [(sessionId: 's1', startsAt: DateTime.utc(2026, 5, 14, 9), serviceId: 'massage')],
                        notified: false,
                      ),
                      calendar: WorkspaceCalendar(
                        timezone: 'Europe/Paris',
                        openWeekdays: const [1, 2, 3, 4, 5],
                        workHours: WorkHours.defaults,
                        closures: const [],
                      ),
                      words: PlanChangeWords(
                        l10n: context.l10n,
                        format: appFormatOf(context),
                        services: const {'massage': 'Massage'},
                        entries: const {},
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text(sentence), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
