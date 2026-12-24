// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The client records of the Demo's practice, by role: the practitioner opens the record of a client with its notes and
// a consent withdrawn, and sees neither who read nor the export; a client of the practice meets no tab; the owner sees
// who read, exports the record, disposes of a record that is due, names the policy of another and releases a hold.
import 'package:deskilo/app/desk_members/demo_client_records.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_practice_seed.dart' show demoPracticeClientName;
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/members/domain/client_record_reads.dart';
import 'package:deskilo/features/members/providers/client_record_disposal_providers.dart';
import 'package:deskilo/features/members/providers/client_record_hold_providers.dart';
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

    testWidgets('the owner disposes of what is due, names a policy and releases a hold at $width', (tester) async {
      final (_, container, router) = await openDemoSpaceAsOwner(tester, space: 'practice', size: size);
      router.go(Routes.membersRecordDisposal);
      await _frames(tester);
      final list = find.descendant(of: _key('record-disposal'), matching: find.byType(Scrollable)).first;
      Future<void> reveal(String key) async {
        tester.state<ScrollableState>(list).position.jumpTo(0);
        await tester.pump();
        await tester.scrollUntilVisible(_key(key), 200, scrollable: list);
      }

      Future<void> tap(String key) async {
        if (_key(key).evaluate().isEmpty) await reveal(key);
        await _tap(tester, key);
      }

      String record(int n) => '$demoPracticeSpaceId-client-record-$n';
      Finder names(String key, String client) =>
          find.descendant(of: _key(key), matching: find.textContaining(demoPracticeClientName(client)!));
      expect(find.text(en.recordDisposalDue(2)), findsOneWidget);
      expect(names('record-disposal-due-${record(2)}', demoDueClient), findsOneWidget);

      // the record that is due goes, and is gone in the client's tab as well
      await tap('record-disposal-tick-${record(2)}');
      await tap('record-disposal-run');
      await tap('record-disposal-confirm');
      expect(find.text(en.recordDisposalTotals(1, 0, 0)), findsOneWidget);
      await tap('record-disposal-close');
      final records = container.read(clientRecordRepositoryProvider);
      expect(await records.recordsOf(demoPracticeSpaceId, demoDueClient), isEmpty);

      // the record without a policy gets the one of its kind
      await reveal('record-disposal-review-${record(4)}');
      expect(names('record-disposal-review-${record(4)}', demoReviewClient), findsOneWidget);
      await tap('record-policy-name-${record(4)}');
      expect(_key('record-policy-practice-sensitive-record-policy'), findsNothing);
      await tap('record-policy-practice-client-record-policy');
      await tap('record-policy-send');
      await tester.scrollUntilVisible(find.text(en.recordDisposalReviewNone), 200, scrollable: list);
      expect((await records.recordsOf(demoPracticeSpaceId, demoReviewClient)).single.reviewNeeded, isFalse);

      // the hold says why it stands, and is released with a reason
      await reveal('record-disposal-due-${record(3)}');
      expect(names('record-disposal-due-${record(3)}', demoHeldClient), findsOneWidget);
      await tap('record-hold-why-${record(3)}');
      expect(find.descendant(of: _key('record-hold-why'), matching: find.textContaining('last bill')), findsOneWidget);
      expect(find.descendant(of: _key('record-hold-why'), matching: find.textContaining(DemoPersona.owner.person.name)),
          findsOneWidget);
      await tester.tap(find.descendant(of: _key('record-hold-why'), matching: find.text(en.recordHoldRelease)));
      await _frames(tester);
      await tester.enterText(
          find.descendant(of: _key('record-hold-reason'), matching: find.byType(EditableText)), 'The bill is paid');
      await _tap(tester, 'record-hold-release-send');
      await reveal('record-disposal-tick-${record(3)}');
      expect(tester.widget<Checkbox>(_key('record-disposal-tick-${record(3)}')).onChanged, isNotNull);
    });

    testWidgets('the practitioner meets neither the disposal nor a hold at $width', (tester) async {
      final (_, container, router) = await openDemoSpaceAsOwner(tester, space: 'practice', size: size, persona: 'admin');
      router.go(Routes.membersRecordDisposal);
      await _frames(tester);
      expect(_key('record-disposal'), findsNothing);
      await expectLater(container.read(clientRecordHoldsRepositoryProvider).holds(demoPracticeSpaceId), throwsA(anything));
      await expectLater(container.read(clientRecordDisposalRepositoryProvider).preview(demoPracticeSpaceId), throwsA(anything));
    });
  }
}
