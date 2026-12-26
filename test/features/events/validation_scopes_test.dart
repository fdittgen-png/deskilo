// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #732 — a validation rule names WHO validates: the admins (as before),
// listed persons of any role, or every member. The editor offers the
// scope and, for a listed rule, the persons; the stored policy carries
// it; the client's eligibility mirror agrees with respond_to_event.
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/validation_settings.dart' show admin, pumpValidationSettings;

Member plain(String id) => admin(id).copyWith(isAdmin: false);
Member owner(String id) => admin(id).copyWith(isOwner: true);

WorkspaceEvent _expenseBy(String actor) => WorkspaceEvent(
      id: 'evt-1',
      workspaceId: 'ws-1',
      type: EventType.expense,
      action: EventAction.submitted,
      actorMemberId: actor,
      subjectMemberId: actor,
      payload: const {'amount_cents': 1200},
      status: EventStatus.pending,
      createdAt: kTestNow,
    );

ValidationPolicy _policy(String scope, {List<String> ids = const []}) =>
    ValidationPolicy(
      id: 'p',
      workspaceId: 'ws-1',
      eventType: 'expense',
      requiredCount: 1,
      adminsMayValidate: true,
      eligibleAdminIds: ids,
      ownerRequired: false,
      validatorScope: scope,
    );

void main() {
  group('isDecidedBy mirrors the scope', () {
    final event = _expenseBy('member-9');
    test('admins: the owner and admins, never a plain member', () {
      final p = _policy('admins');
      expect(event.isDecidedBy(owner('o'), policy: p), isTrue);
      expect(event.isDecidedBy(admin('a'), policy: p), isTrue);
      expect(event.isDecidedBy(plain('m'), policy: p), isFalse);
    });
    test('listed: exactly the listed persons, whatever their role', () {
      final p = _policy('listed', ids: ['m']);
      expect(event.isDecidedBy(plain('m'), policy: p), isTrue);
      expect(event.isDecidedBy(admin('a'), policy: p), isFalse);
      expect(event.isDecidedBy(owner('o'), policy: p), isTrue);
    });
    test('members: any active member — but never the actor', () {
      final p = _policy('members');
      expect(event.isDecidedBy(plain('m'), policy: p), isTrue);
      expect(event.isDecidedBy(plain('member-9'), policy: p), isFalse);
    });
  });

  testWidgets('the editor offers the scope; a listed rule picks persons of '
      'any role and stores them', (tester) async {
    final events = await pumpValidationSettings(
      tester,
      otherMembers: [admin('member-2'), plain('member-3')],
    );
    await tester.tap(find.text('Payment'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('validation-scope')), findsOneWidget);
    // Admin scope: only the admin (Ana) is offered.
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bo'), findsNothing);

    await tester.tap(find.text('Listed persons'));
    await tester.pumpAndSettle();
    // Listed scope: everyone active but the owner — Bo is a plain member.
    expect(find.byKey(const ValueKey('validation-person-member-3')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('validation-person-member-3')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final stored = events.policies.single;
    expect(stored.validatorScope, 'listed');
    expect(stored.eligibleAdminIds, ['member-3']);
  });

  testWidgets('all members needs no list', (tester) async {
    final events = await pumpValidationSettings(tester);
    await tester.tap(find.text('Payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All members'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('validation-person-member-2')),
        findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(events.policies.single.validatorScope, 'members');
    expect(events.policies.single.eligibleAdminIds, isEmpty);
  });

  // What is switched off is hidden, not deleted: a rule that is saved for another reason keeps it.
  group('a rule saved while a function is off keeps what is hidden', () {
    const noScopes = {'validationScopes': false};
    const noChain = {'validationChain': false};
    ValidationPolicy paymentRule({
      String scope = 'listed',
      List<String> ids = const ['member-2', 'member-3'],
      int count = 1,
      bool ownerSelf = false,
      bool sequential = false,
      int minAmount = 0,
    }) =>
        _policy(scope, ids: ids).copyWith(
          eventType: 'payment',
          requiredCount: count,
          ownerMaySelfValidate: ownerSelf,
          sequential: sequential,
          minAmountCents: minAmount,
        );

    /// Opens the editor of the one rule for payments, [rule].
    Future<FakeEventRepository> openRule(WidgetTester tester, ValidationPolicy rule, Map<String, dynamic> flags) async {
      final events = await pumpValidationSettings(
        tester,
        policies: [rule],
        otherMembers: [admin('member-2'), plain('member-3')],
        featureFlags: flags,
      );
      await tester.tap(find.text('Payment'));
      await tester.pumpAndSettle();
      return events;
    }

    /// Opens the rule for payments, asks for [more] validations and saves.
    Future<ValidationPolicy> raiseCountAndSave(WidgetTester tester, ValidationPolicy rule, Map<String, dynamic> flags,
        {int more = 1}) async {
      final events = await openRule(tester, rule, flags);
      for (var i = 0; i < more; i++) {
        await tester.tap(find.byKey(const ValueKey('policy-editor-sheet-a11y-increase')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('policy-editor-sheet-save')));
      await tester.pumpAndSettle();
      return events.policies.single;
    }

    testWidgets('the two persons a rule names', (tester) async {
      final stored = await raiseCountAndSave(tester, paymentRule(), noScopes);
      expect(stored.requiredCount, 2);
      expect(stored.validatorScope, 'listed');
      expect(stored.eligibleAdminIds, ['member-2', 'member-3']);
    });

    testWidgets('a person who left stays named, but is not counted', (tester) async {
      final rule = paymentRule(ids: ['member-3', 'member-9']);
      final stored = await raiseCountAndSave(tester, rule, noScopes);
      expect(stored.requiredCount, 2);
      expect(stored.eligibleAdminIds, ['member-3', 'member-9']);
    });

    testWidgets('more validations than the named persons can give are refused', (tester) async {
      // the owner, the one named person and the person concerned: three, not the four asked for
      final stored = await raiseCountAndSave(tester, paymentRule(ids: ['member-3']), noScopes, more: 3);
      expect(stored.requiredCount, 1, reason: 'nothing is saved');
      expect(find.text('Not enough eligible validators.'), findsOneWidget);
    });

    testWidgets('both named persons count, whatever their role', (tester) async {
      final stored = await raiseCountAndSave(tester, paymentRule(), noScopes, more: 3);
      expect(stored.requiredCount, 4);
    });

    testWidgets('every member, as the rule says', (tester) async {
      final stored = await raiseCountAndSave(tester, paymentRule(scope: 'members', ids: const []), noScopes);
      expect(stored.validatorScope, 'members');
      expect(stored.eligibleAdminIds, isEmpty);
    });

    testWidgets('the order, the exception of the owner and the amount', (tester) async {
      final rule = paymentRule(scope: 'admins', ids: const [], ownerSelf: true, sequential: true, minAmount: 5000);
      final stored = await raiseCountAndSave(tester, rule, noChain);
      expect(stored.requiredCount, 2);
      expect(stored.sequential, isTrue);
      expect(stored.ownerMaySelfValidate, isTrue);
      expect(stored.minAmountCents, 5000);
    });

    testWidgets('the editor says as text what is stored, without a field for it', (tester) async {
      await openRule(tester, paymentRule(ownerSelf: true, sequential: true, minAmount: 5000), {...noScopes, ...noChain});
      final said = find.byKey(const ValueKey('policy-kept-choices'));
      Finder line(String text) => find.descendant(of: said, matching: find.textContaining(text));
      expect(line('Ana, Bo'), findsOneWidget);
      expect(line('One after another'), findsOneWidget);
      expect(line('The owner may validate their own'), findsOneWidget);
      expect(line('50'), findsOneWidget);
      expect(find.byKey(const ValueKey('validation-scope')), findsNothing);
      expect(find.byKey(const ValueKey('policy-editor-sheet-validation-admins-may')), findsNothing,
          reason: 'the administrators do not decide this rule');
      expect(find.byKey(const Key('validation-sequential')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('policy-editor-sheet-cancel')));
      await tester.pumpAndSettle();
    });
  });
}
