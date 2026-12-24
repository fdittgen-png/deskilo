// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The client records of the Demo's practice, by role: the practitioner opens the record of a client with its notes and
// a consent withdrawn, and sees neither who read nor the export; a client of the practice meets no tab; the owner sees
// who read, and exports the record.
import 'package:deskilo/app/desk_members/demo_client_records.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/members/domain/client_record_reads.dart';
import 'package:deskilo/features/members/providers/client_record_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Enough frames for a page or a sheet.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the client's page in the practice as [persona], at the client record's tab where there is one.
Future<ProviderContainer> _client(WidgetTester tester, String persona, Size size) async {
  final (_, container, router) = await openDemoSpaceAsOwner(tester, space: 'practice', size: size, persona: persona);
  router.go('/members/$demoRecordClient');
  await _frames(tester);
  if (_key('member-tab-client-record').evaluate().isNotEmpty) {
    await tester.ensureVisible(_key('member-tab-client-record'));
    await _frames(tester);
    await tester.tap(_key('member-tab-client-record'));
    await _frames(tester);
  }
  return container;
}

/// Scrolls the client's tab to the line [key].
Future<void> _reveal(WidgetTester tester, String key) => tester.scrollUntilVisible(_key(key), 200,
    scrollable: find.descendant(of: _key('client-records'), matching: find.byType(Scrollable)).first);

/// Taps [key] after bringing it into view.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await _frames(tester);
}

void main() {
  final en = AppLocalizationsEn();
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    final width = size.width.toInt();

    testWidgets('the practitioner opens the client\'s records, the sensitive one too, at $width', (tester) async {
      await _client(tester, 'admin', size);
      expect(find.text('Advice sessions'), findsOneWidget);
      expect(find.textContaining(en.clientRecordSensitive), findsOneWidget);
      expect(find.textContaining(en.clientRecordReviewNeeded), findsNothing);
      expect(_key('client-record-reads-open'), findsNothing);
      expect(_key('client-record-export-open'), findsNothing);
      await tester.ensureVisible(find.text('Personal arrangements'));
      await tester.pump();
      await tester.tap(find.text('Personal arrangements'));
      await _frames(tester);
      expect(find.text('Would rather not be called at work.'), findsOneWidget);
    });

    testWidgets('a client of the practice meets no client record at $width', (tester) async {
      final container = await _client(tester, 'member', size);
      expect(_key('member-tab-client-record'), findsNothing);
      await expectLater(container.read(clientRecordRepositoryProvider).recordsOf(demoPracticeSpaceId, demoRecordClient),
          throwsA(anything));
    });

    testWidgets('the owner sees who read and exports the record at $width', (tester) async {
      final container = await _client(tester, 'owner', size);
      await _reveal(tester, 'client-consent-Newsletter-2');
      expect(find.textContaining(en.clientConsentWithdrawn), findsOneWidget);
      await _reveal(tester, 'client-record-reads-open');
      await _tap(tester, 'client-record-reads-open');
      Finder row(String text) =>
          find.descendant(of: _key('client-record-reads'), matching: find.textContaining(text));
      expect(row(DemoPersona.admin.person.name), findsWidgets);
      expect(row(DemoPersona.owner.person.name), findsWidgets, reason: 'the owner opened the tab');
      expect(row(en.clientRecordGroundAuthor), findsWidgets, reason: 'the practitioner read what they wrote');
      await tester.ensureVisible(row(DemoPersona.admin.person.name).first);
      await tester.pump();
      await tester.tap(row(DemoPersona.admin.person.name).first);
      await _frames(tester);
      expect(find.text(en.clientRecordReadsOfReader(DemoPersona.admin.person.name)), findsOneWidget);
      expect(row(en.clientRecordReadsClientUnnamed), findsNothing, reason: 'the owner knows the client by name');
      Navigator.of(tester.element(_key('client-record-reads').last)).pop();
      await _frames(tester);
      Navigator.of(tester.element(_key('client-record-reads'))).pop();
      await _frames(tester);

      await _reveal(tester, 'client-record-export-open');
      await _tap(tester, 'client-record-export-open');
      await tester.enterText(
          find.descendant(of: _key('client-record-export-reason'), matching: find.byType(EditableText)), 'Asked for it');
      await _tap(tester, 'client-record-export-send');
      final reads = await container
          .read(clientRecordRepositoryProvider)
          .reads(demoPracticeSpaceId, ClientRecordReadsBy.client, demoRecordClient);
      expect(reads.items.first.kind, ClientRecordReadKind.export);
      expect(reads.items.first.readerName, DemoPersona.owner.person.name);
      expect(reads.items.first.revisions, 3, reason: 'every revision of every note');
    });
  }
}
