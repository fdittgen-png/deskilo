// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The word of an old link to a joined record, and the page that joins two, stay inside the width of a phone, a tablet and a
// desktop, also with the longer words of German and a long name.
import 'package:deskilo/core/parties/joined_record_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'record_join_kit.dart';

const _longName = 'Anna-Katharina von Wittgenstein-Hohenberg zu Oberbrunn';

void main() {
  for (final language in const [Locale('en'), Locale('de')]) {
    for (final width in const [390.0, 768.0, 1440.0]) {
      final where = '${language.languageCode} at ${width.toInt()} px';

      testWidgets('the word about a joined record fits, $where', (tester) async {
        await pumpApp(
          tester,
          Scaffold(body: JoinedRecordView(name: _longName, onOpen: () {})),
          size: Size(width, 700),
          locale: language,
        );
        await tester.pumpAndSettle();
        expect(find.textContaining(_longName), findsOneWidget);
        final button = tester.getRect(find.byKey(const ValueKey('record-went-into-open')));
        expect(button.left >= 0 && button.right <= width, isTrue);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the page that joins two records fits, $where', (tester) async {
        final kit = JoinKit(
          name: _longName,
          moves: const {'passes': 2, 'bookings': 1},
          invoices: 14,
          customerFields: const {'city': 'Garmisch-Partenkirchen', 'email': 'anna-katharina.von.wittgenstein@example.org', 'vat_id': 'DE136695976'},
        );
        await kit.pump(tester, width: width, height: 900, locale: language);
        await tapAndSettle(tester, find.byKey(const ValueKey('record-join-open')));
        await tapAndSettle(tester, find.byKey(const ValueKey('record-join-choice-c-1')));
        for (final key in const ['record-join-field-city', 'record-join-field-email', 'record-join-stays-anna', 'record-join-confirm']) {
          final what = find.byKey(ValueKey(key));
          await tester.ensureVisible(what);
          final seen = tester.getRect(what);
          expect(seen.left >= 0 && seen.right <= width, isTrue, reason: '$key stands from ${seen.left} to ${seen.right}');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
