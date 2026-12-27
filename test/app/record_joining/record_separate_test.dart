// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After two records were joined: what moved is said once, the record that stays opens and carries a line for the joining,
// and the two are separated again unless something that moved was used.
import 'package:deskilo/app/record_joining/record_joining_section.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'record_join_kit.dart';

final _en = AppLocalizationsEn();
final _separate = find.byKey(const ValueKey('record-separate-joining-q'));
final _confirm = find.byKey(const ValueKey('record-separate-confirm'));

/// A business where the customer c-1 went into Anna already; the line of it opens the way back (showRecordSeparate).
Future<JoinKit> _joined({Set<WorkspacePermission>? rights}) async {
  final kit = JoinKit(rights: rights);
  final way = (await kit.joinings.preview('ws-1', one: 'anna', other: 'c-1')).oneStays;
  await kit.joinings.join('ws-1', stays: 'anna', goes: 'c-1', revision: way.revision, requestId: 'q');
  return kit;
}

void main() {
  testWidgets('what moved is said once, and the record that stays has a line for the joining', (tester) async {
    await JoinKit(moves: const {'passes': 2}).pump(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-open')));
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-choice-c-1')));
    await tester.tap(find.byKey(const ValueKey('record-join-confirm')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.textContaining('2 passes move.'), findsOneWidget);
    expect(find.text(_en.recordJoinedLine('Anna Berg, No. 12')), findsOneWidget);
    expect(find.textContaining('by Flo'), findsOneWidget);
  });

  testWidgets('from the record that goes, the record that stays opens', (tester) async {
    final kit = JoinKit();
    final went = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: RecordJoiningSection(
              who: (workspaceId: 'ws-1', personId: 'c-1'),
              customer: BillingParty(
                subjectId: 'c-1',
                revision: 1,
                draft: BillingPartyDraft(firstName: 'Anna', lastName: 'Berg'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/member/:id',
          builder: (_, state) {
            went.add(state.pathParameters['id']!);
            return const Scaffold();
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await kit.pump(tester, router: router);
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-open')));
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-choice-anna')));
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-confirm')));
    expect(kit.joinings.asked.single.stays, 'anna', reason: 'the way that is not refused is proposed');
    expect(went.toSet(), {'anna'});
  });

  testWidgets('two joined records are separated again', (tester) async {
    final kit = await _joined();
    await kit.pump(tester);
    await tapAndSettle(tester, _separate);
    await tapAndSettle(tester, _confirm);
    expect(await kit.joinings.open('ws-1'), isEmpty);
    expect(_separate, findsNothing);
  });

  testWidgets('what was used since keeps the two together, and it is named', (tester) async {
    final kit = await _joined();
    kit.joinings.usedSince['joining-q'] = ['session_entitlements', 'customer_addresses'];
    await kit.pump(tester);
    await tapAndSettle(tester, _separate);
    await tapAndSettle(tester, _confirm);
    expect(find.text(_en.recordSeparateUsed('a pass and an address')), findsOneWidget);
    expect(await kit.joinings.open('ws-1'), hasLength(1));
  });

  testWidgets('a separation without an answer is tried again and done once', (tester) async {
    final kit = await _joined();
    kit.failAfterSeparate = const TransportFailure('offline');
    await kit.pump(tester);
    await tapAndSettle(tester, _separate);
    await tapAndSettle(tester, _confirm);
    expect(find.text(_en.recordJoinNoAnswer), findsOneWidget);
    kit.failAfterSeparate = null;
    await tapAndSettle(tester, _confirm);
    expect(_confirm, findsNothing);
    expect(await kit.joinings.open('ws-1'), isEmpty);
  });

  testWidgets('who manages the members alone reads the line and separates nothing', (tester) async {
    final kit = await _joined(rights: const {WorkspacePermission.manageMembers});
    await kit.pump(tester);
    // the customers are not theirs to read, so the record is named by its number alone
    expect(find.text(_en.recordJoinedLine('No. 12')), findsOneWidget);
    expect(_separate, findsNothing);
    final help = find.descendant(of: find.byKey(const ValueKey('record-joining')), matching: find.byType(HelpDot));
    expect(tester.widget<HelpDot>(help).anchor, 'user.members.two-records', reason: 'a reader finds the guide too');
  });
}
