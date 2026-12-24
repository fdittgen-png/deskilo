// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The holds and the policy of a record on the disposal page: the list with who, when and why, a page at a time; why one
// record is kept, one tap away; placing and releasing with a reason, a lost answer sent again as the same request, and a
// refusal said on the page that was read anew; the policies that fit a record to review; an older server, and a list that
// failed. At a phone's and a desk's width, with doubled text, with the keyboard open and in German.
import 'dart:io';

import 'package:deskilo/features/members/data/in_memory_client_record_disposal.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_disposal.dart';
import 'package:deskilo/features/members/presentation/widgets/client_record_hold_facts.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'client_record_disposal_kit.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

/// Writes [text] as the reason in the open sheet.
Future<void> _reason(DisposalPage page, String text) async {
  await page.tester.enterText(
      find.descendant(of: page.key('record-hold-reason'), matching: find.byType(EditableText)), text);
  await page.tester.pump();
}

/// Taps [key] in the open sheet or dialog.
Future<void> _press(DisposalPage page, String key) async {
  await page.tester.ensureVisible(page.key(key));
  await page.tester.pump();
  await page.tester.tap(page.key(key));
  await page.frames();
}

/// [text] within the widget with the key [key].
Finder _in(DisposalPage page, String key, String text) =>
    find.descendant(of: page.key(key), matching: find.textContaining(text));

/// A policy that can be named, with an id and a name.
DisposalPolicy _policy(String id, String name, {ClientRecordCategory category = ClientRecordCategory.operational,
        DisposalAction action = DisposalAction.anonymise, int months = 24}) =>
    DisposalPolicy(id: id, name: name, category: category, version: 1, effectiveFrom: DateTime(2020),
        periodMonths: months, action: action);

void main() {
  final en = AppLocalizationsEn();
  final de = AppLocalizationsDe();

  for (final size in [_phone, _desk]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('the hold on the business stands first, and each says who, when and why', (tester) async {
        final page = DisposalPage(tester)..seed();
        await page.hold(null, 'An audit of the whole business', by: 'gone');
        await page.show(size);
        await page.reveal(page.key('record-hold-client-hold-000000'));
        final facts = tester.widgetList<HoldFacts>(find.byType(HoldFacts)).toList();
        expect([for (final f in facts) f.hold.id], ['client-hold-000001', 'client-hold-000000']);
        const business = 'record-hold-client-hold-000001', dan = 'record-hold-client-hold-000000';
        expect(_in(page, business, en.recordHoldOnBusiness), findsOneWidget);
        expect(_in(page, business, 'by somebody whose name is no longer known'), findsOneWidget);
        expect(_in(page, business, en.tillDaySessionReason('An audit of the whole business')), findsOneWidget);
        expect(_in(page, dan, 'Dan Rossi'), findsOneWidget);
        expect(_in(page, dan, 'Name of ines'), findsOneWidget);
        expect(_in(page, dan, '2026'), findsOneWidget);
        expect(_in(page, dan, en.tillDaySessionReason('A question about the bill')), findsOneWidget);
        expect(page.key('record-hold-place-business'), findsNothing, reason: 'there is one at most');
        expect(tester.takeException(), isNull);
      });

      // showHoldPlace
      testWidgets('a hold is placed on a record with its reason; a lost answer goes again as the same request', (tester) async {
        final page = DisposalPage(tester)..seed();
        page.holds.lose = 1;
        await page.show(size);
        await page.tap('record-hold-place-ada');
        expect(find.text(en.recordHoldPlaceSays), findsOneWidget);
        await _press(page, 'record-hold-place-send');
        expect(find.text(en.clientRecordExportReasonRequired), findsOneWidget);
        expect(page.holds.sent, isEmpty, reason: 'no reason is made up');
        await _reason(page, ' Asked for by her lawyer ');
        await _press(page, 'record-hold-place-send');
        expect(find.text(en.recordHoldNotReached), findsOneWidget);
        await _press(page, 'record-hold-place-send');
        expect(page.holds.sent, hasLength(2));
        expect(page.holds.sent.toSet(), hasLength(1), reason: 'the same request with the same reason');
        expect(page.key('record-hold-reason'), findsNothing);
        await page.reveal(page.key('record-hold-why-ada'));
        expect(page.ticked('ada'), isNull);
        expect(page.key('record-hold-notice'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a hold on the business says first that nothing goes, and then nothing can be chosen', (tester) async {
        final page = DisposalPage(tester)..seed();
        await page.show(size);
        await page.tap('record-hold-place-business');
        expect(find.text(en.recordHoldPlaceBusinessSays), findsOneWidget);
        await _reason(page, 'An audit');
        await _press(page, 'record-hold-place-send');
        expect(page.key('record-disposal-run'), findsNothing);
        await page.reveal(page.key('record-disposal-due-ada'));
        expect(_in(page, 'record-disposal-due-ada', en.recordDisposalHeld), findsOneWidget);
        // a record can have its own hold beside it
        expect(page.key('record-hold-place-ada'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      // showWhyHeld, showHoldRelease
      testWidgets('why a record is kept is one tap away, and the hold is released from there with a reason', (tester) async {
        final page = DisposalPage(tester)..seed();
        await page.show(size);
        await page.tap('record-hold-why-dan');
        expect(_in(page, 'record-hold-why', en.tillDaySessionReason('A question about the bill')), findsOneWidget);
        await tester.tap(find.descendant(
            of: page.key('record-hold-why'), matching: page.key('record-hold-release-client-hold-000000')));
        await page.frames();
        expect(find.text(en.recordHoldReleaseSays), findsOneWidget);
        expect(find.textContaining('Dan Rossi'), findsWidgets, reason: 'the sheet names what is released');
        await _press(page, 'record-hold-release-send');
        expect(page.holds.sent, isEmpty);
        await _reason(page, 'The bill is settled');
        await _press(page, 'record-hold-release-send');
        expect(page.holds.sent.single.$2, 'The bill is settled');
        await page.reveal(page.key('record-disposal-tick-dan'));
        expect(page.ticked('dan'), isFalse);
        await page.reveal(page.key('record-holds-none'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('of two who release at once the second is told that it was released already', (tester) async {
        final page = DisposalPage(tester)..seed();
        await page.show(size);
        await page.tap('record-hold-release-client-hold-000000');
        await _reason(page, 'The bill is settled');
        page.holds.meanwhile = () => page.holds.releaseQuietly('client-hold-000000');
        await _press(page, 'record-hold-release-send');
        expect(page.key('record-hold-reason'), findsNothing);
        expect(_in(page, 'record-hold-notice', en.recordHoldReleased), findsOneWidget);
        await page.reveal(page.key('record-holds-none'));
        expect(tester.takeException(), isNull);
      });

      // showPolicyNaming
      testWidgets('a policy is named for a record to review: those of its kind, with months and end, none chosen', (tester) async {
        final page = DisposalPage(tester)..seed();
        page.keeper.policies.addAll([
          _policy('notes', 'Advice notes'),
          _policy('long', 'Long advice', action: DisposalAction.archive, months: 1),
          _policy('private', 'Private matters', category: ClientRecordCategory.sensitive),
        ]);
        await page.show(size);
        await page.tap('record-policy-name-eve');
        expect(find.text(en.recordPolicySays), findsOneWidget);
        expect(_in(page, 'record-policy-notes', en.recordPolicyMonths(24)), findsOneWidget);
        expect(_in(page, 'record-policy-notes', en.recordPolicyEndAnonymise), findsOneWidget);
        expect(_in(page, 'record-policy-long', en.recordPolicyEndArchive), findsOneWidget);
        expect(page.key('record-policy-private'), findsNothing);
        await _press(page, 'record-policy-send');
        expect(find.text(en.recordPolicyNeeded), findsOneWidget);
        expect(page.holds.sent, isEmpty);
        await _press(page, 'record-policy-notes');
        await _press(page, 'record-policy-send');
        expect(page.holds.sent.single.$2, 'notes');
        expect(page.keeper.records['eve']!.policy!.id, 'notes');
        expect(page.keeper.done, isEmpty, reason: 'naming a policy disposes of nothing');
        await page.reveal(find.text(en.recordDisposalReviewNone));
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a second page is asked by the key as it came, also to find why a record is kept', (tester) async {
    final page = DisposalPage(tester);
    for (var i = 0; i < 51; i++) {
      final id = 'r${'$i'.padLeft(2, '0')}';
      page.keeper.keep(recordOf(id, 'Client $i', policy: policyOf(DisposalAction.erase)));
      await page.hold(id, 'Reason $i');
    }
    await page.show(_desk);
    final first = await page.holds.holds('ws-1');
    page.holds.asked.clear();
    page.holds.failMore = const SocketException('no connection');
    await page.tap('record-hold-why-r50');
    expect(_in(page, 'record-hold-why', en.tillDaySessionReason('Reason 50')), findsNothing);
    expect(_in(page, 'record-hold-why', en.recordHoldWhyGone), findsNothing, reason: 'nobody knows yet');
    await tester.tap(find.descendant(of: page.key('record-hold-why'), matching: find.text(en.commonRetry)));
    await page.frames();
    expect(_in(page, 'record-hold-why', en.tillDaySessionReason('Reason 50')), findsOneWidget);
    expect(page.holds.asked, [first.next, first.next]);
  });

  testWidgets('a record that changed meanwhile keeps its place to review, and the page says so', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.keeper.policies.add(_policy('notes', 'Advice notes'));
    await page.show(_phone);
    await page.tap('record-policy-name-eve');
    page.holds.meanwhile = () async => page.keeper.keep(recordOf('eve', 'Eve Novak', revision: 2));
    await _press(page, 'record-policy-notes');
    await _press(page, 'record-policy-send');
    expect(_in(page, 'record-hold-notice', en.recordPolicyChanged), findsOneWidget);
    await page.tap('record-policy-name-eve');
    await _press(page, 'record-policy-notes');
    await _press(page, 'record-policy-send');
    expect(page.keeper.records['eve']!.policy!.id, 'notes', reason: 'the page had read the new revision');
  });

  testWidgets('without a policy that fits, the page leads there whoever may set one, and says to others who can', (tester) async {
    final page = DisposalPage(tester)..seed();
    await page.show(_phone);
    await page.tap('record-policy-name-eve');
    expect(page.key('record-policy-none'), findsOneWidget);
    expect(find.text(en.recordPolicyNoneWho), findsOneWidget);
    expect(page.key('record-policy-open'), findsNothing);
    expect(page.key('record-policy-send'), findsNothing);

    final other = DisposalPage(tester)
      ..seed()
      ..rights = {WorkspacePermission.workspaceSettings};
    await tester.pumpWidget(const SizedBox());
    await other.show(_phone);
    await other.tap('record-policy-name-eve');
    expect(other.key('record-policy-open'), findsOneWidget);
    expect(find.text(en.recordPolicyNoneWho), findsNothing);
  });

  testWidgets('policies that were not read are a failure with its retry, never none', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.keeper.policies.add(_policy('notes', 'Advice notes'));
    page.holds.failPolicies = const SocketException('no connection');
    await page.show(_phone);
    await page.tap('record-policy-name-eve');
    expect(page.key('record-policy-none'), findsNothing);
    await tester.tap(find.text(en.commonRetry));
    await page.frames();
    expect(page.key('record-policy-notes'), findsOneWidget);
  });

  testWidgets('on an older server the disposal works, and one sentence says what the update brings', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.holds.old = true;
    await page.show(_phone);
    await page.reveal(page.key('record-holds-old-server'));
    expect(find.text(en.recordHoldsOldServer), findsOneWidget);
    expect(find.text(en.recordHoldPlace), findsNothing);
    expect(find.text(en.recordHoldWhy), findsNothing);
    expect(find.text(en.recordPolicyName), findsNothing);
    expect(page.key('record-hold-place-business'), findsNothing);
    await page.disposeOfAll();
    expect(page.keeper.done, hasLength(3));
  });

  testWidgets('holds that were not read are a failure with its retry, never none', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.holds.failHolds = const SocketException('no connection');
    await page.show(_phone);
    await page.reveal(page.key('record-holds-failed'));
    expect(page.key('record-holds-none'), findsNothing);
    expect(page.key('record-holds-old-server'), findsNothing);
    await tester.tap(find.descendant(of: page.key('record-holds-failed'), matching: find.text(en.commonRetry)));
    await page.frames();
    await page.reveal(page.key('record-hold-client-hold-000000'));
  });

  testWidgets('while the app is filmed neither the client nor who placed the hold is named', (tester) async {
    final page = DisposalPage(tester)..seed();
    await page.show(_phone, filmed: true);
    await page.reveal(page.key('record-hold-client-hold-000000'));
    expect(find.textContaining('Dan Rossi'), findsNothing);
    expect(find.textContaining('Name of ines'), findsNothing);
  });

  testWidgets('with doubled text the holds and the sheet are read and used on a phone', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.keeper.policies.add(_policy('notes', 'Advice notes'));
    await page.show(_phone, textScale: 2);
    await page.tap('record-policy-name-eve');
    await _press(page, 'record-policy-notes');
    await _press(page, 'record-policy-send');
    await page.tap('record-hold-release-client-hold-000000');
    await _reason(page, 'Settled');
    await _press(page, 'record-hold-release-send');
    await page.reveal(page.key('record-holds-none'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('in German with the keyboard open a hold is placed', (tester) async {
    final page = DisposalPage(tester)..seed();
    await page.show(_phone, locale: const Locale('de'));
    await page.tap('record-hold-place-ada');
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    addTearDown(tester.view.resetViewInsets);
    await page.frames();
    expect(find.text(de.recordHoldPlaceSays), findsOneWidget);
    await _reason(page, 'Von ihrer Anwältin verlangt');
    await _press(page, 'record-hold-place-send');
    expect(page.holds.sent.single.$2, 'Von ihrer Anwältin verlangt');
    tester.view.resetViewInsets();
    await page.reveal(page.key('record-hold-why-ada'));
    expect(find.text(de.recordHoldWhy), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
