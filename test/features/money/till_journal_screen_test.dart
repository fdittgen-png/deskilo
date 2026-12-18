// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 C3 -- the French till journal screen: it says what the journal is and that it is not certified; last month is
// closed from it and listed, signed; a kept archive is verified here and said to hold, and said apart to be fiscal
// evidence; a file that is no archive is said to be none. At 390 and 1440.
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_till_journal.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_journal_screen.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/till_journal_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 12, 3);

/// #4795 slice 8 -- verifying a kept archive is under the bar's More.
Future<void> _verify(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('journal-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('journal-verify')));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets(
        'last month closes, is listed signed, and its archive verifies here',
        (tester) async {
          final journal = DemoTillJournal(_today);
          Uint8List? picked;
          await pumpApp(
            tester,
            const TillJournalScreen(workspaceId: 'ws-1'),
            size: size,
            overrides: [
              ...standardTestOverrides(),
              tillJournalPortProvider.overrideWithValue(journal),
              businessDayProvider.overrideWithValue(_today),
              filePickerProvider.overrideWithValue(
                (_) async => picked == null ? null : XFile.fromData(picked),
              ),
            ],
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('journal-not-certified')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('journal-no-close')),
            findsOneWidget,
          );

          await tester.tap(find.byKey(const ValueKey('journal-close-month')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('journal-close-2026-11')),
            findsOneWidget,
          );
          expect(find.text(_en.tillJournalSigned), findsOneWidget);
          // #4820 -- the month is named as a reader names it, and once closed it is not offered again
          expect(find.text('November 2026'), findsOneWidget);
          expect(find.text(_en.tillJournalCloseMonth('November 2026')), findsOneWidget);
          expect(find.text(_en.tillJournalCloseMonth('2026-11')), findsNothing);
          expect(
            tester.widget<FilledButton>(find.byKey(const ValueKey('journal-close-month'))).onPressed,
            isNull,
          );

          final close = (await journal.closes('ws-1')).single;
          picked = (await journal.archive('ws-1', close.entryId)).toBytes();
          await _verify(tester);
          expect(
            find.text(_en.tillJournalArchiveHolds('2026-11')),
            findsOneWidget,
          );
          // #4930 -- the fiscal evidence is said apart, with the business's listed keys trusted
          expect(find.text(_en.tillJournalEvidenceHolds), findsOneWidget);

          picked = Uint8List.fromList('not a zip'.codeUnits);
          await _verify(tester);
          expect(find.text(_en.tillJournalArchiveUnreadable), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    });
  }
}
