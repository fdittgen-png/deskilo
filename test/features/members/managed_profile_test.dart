// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #887 — a managed profile from the admin's side: created with THE
// identity form, shown as managed on its page, handed over through a
// bound invitation (the sheet prefilled from the identity), and the
// handover revocable.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/money/domain/subscription_levels.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';

/// #1561 — an identity read the test holds open, so the edit form is
/// driven in the state the app really opens in: the screen mounted, the
/// identity still in flight. Settling the read first — what every other
/// test here does — is exactly what hid the defect.
class _GatedIdentity extends FakeWorkspaceRepository {
  _GatedIdentity() : super.withWorkspace();

  Completer<void> gate = Completer<void>();
  Exception? failWith;
  int reads = 0;

  @override
  Future<PersonalInfo> managedIdentityOf(String memberId) async {
    reads++;
    await gate.future;
    if (failWith case final failure?) throw failure;
    return super.managedIdentityOf(memberId);
  }
}

Future<FakeWorkspaceRepository> _pumpMembers(WidgetTester tester,
    {FakeWorkspaceRepository? repository,
    DemoMoney? money,
    FakeEventRepository? events}) async {
  final workspace = repository ?? FakeWorkspaceRepository.withWorkspace();
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
          workspace: workspace, money: money, events: events),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.settings_outlined));
  await tester.pumpAndSettle();
  await showWorkspaceSettings(tester);
  // #1307 — Members & plans sits in Administration, below This workspace.
  await tester.scrollUntilVisible(find.text('Members & plans'), 200,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(find.text('Members & plans'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Members & plans'));
  await tester.pumpAndSettle();
  return workspace;
}

Future<void> _type(WidgetTester tester, String field, String text) async {
  await tester.enterText(find.byKey(ValueKey('personal-info-$field')), text);
  await tester.pump();
}

/// Opens the form that adds a managed profile, from the members' More menu.
Future<void> _openAdd(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('members-more')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.byKey(const ValueKey('members-add-managed')));
  await tester.pumpAndSettle();
}

/// Names the person and saves the form.
Future<void> _saveAs(WidgetTester tester, String first, String last) async {
  await _type(tester, 'first-name', first);
  await _type(tester, 'last-name', last);
  final save = find.byKey(const ValueKey('personal-info-save'));
  await tester.ensureVisible(save);
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  group('the plan of a person the desk adds', () {
    final plan = find.byKey(const ValueKey('managed-plan'));

    testWidgets('is none, and stays none when nobody chooses one',
        (tester) async {
      final workspace = await _pumpMembers(tester);
      await _openAdd(tester);
      expect(find.descendant(of: plan, matching: find.text('No plan')),
          findsOneWidget);
      await _saveAs(tester, 'Lena', 'Vogt');
      expect(workspace.otherMembers.last.subscriptionPct, 0);
    });

    testWidgets('is chosen from the levels with their price a month',
        (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] =
          workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
      await _pumpMembers(tester,
          repository: workspace,
          money: DemoMoney()
            ..vatRates = const [
              VatRate(id: 'r', label: 'Standard', percent: 19, isDefault: true),
            ]);
      await _openAdd(tester);
      await tester.ensureVisible(plan);
      await tester.tap(plan);
      await tester.pumpAndSettle();
      final half = find.text('50% · €150.00 a month incl. VAT');
      expect(half, findsWidgets);
      expect(tester.getTopLeft(find.text('No plan').last).dy,
          lessThan(tester.getTopLeft(half.last).dy),
          reason: 'no plan comes first');
      await tester.tap(half.last);
      await tester.pumpAndSettle();
      await _saveAs(tester, 'Lena', 'Vogt');
      expect(workspace.otherMembers.last.subscriptionPct, 50);
    });

    for (final (:rule, :share, :said) in const [
      (rule: false, share: 50, said: 'Managed profile created'),
      (
        rule: true,
        share: 0,
        said: 'Managed profile created. The plan of 50% waits for approval.',
      ),
    ]) {
      testWidgets(
          'a plan picked at creation follows the rule for plan changes: '
          '${rule ? 'it waits' : 'it holds at once'}', (tester) async {
        final workspace = FakeWorkspaceRepository.withWorkspace();
        final events = FakeEventRepository();
        final money = DemoMoney();
        wireDecisionEffects(
          events,
          reservations: FakeReservationRepository(),
          workspaces: workspace,
          money: money,
          now: () => kTestNow,
        );
        if (rule) {
          events.policies.add(ValidationPolicy.defaults(
            'ws-1',
            EventType.subscriptionChange.dbName,
          ));
        }
        await _pumpMembers(tester,
            repository: workspace, money: money, events: events);
        await _openAdd(tester);
        await tester.ensureVisible(plan);
        await tester.tap(plan);
        await tester.pumpAndSettle();
        await tester.tap(find.text('50% · €150.00 a month').last);
        await tester.pumpAndSettle();
        await _saveAs(tester, 'Lena', 'Vogt');
        expect(find.text(said), findsOneWidget);
        expect(workspace.otherMembers.last.subscriptionPct, share);
        expect(events.events.where((e) => e.isPending), hasLength(rule ? 1 : 0));
      });
    }

    testWidgets('names no VAT where none is charged', (tester) async {
      await _pumpMembers(tester);
      await _openAdd(tester);
      await tester.ensureVisible(plan);
      await tester.tap(plan);
      await tester.pumpAndSettle();
      expect(find.text('50% · €150.00 a month'), findsWidgets);
    });

    for (final (:places, :levels, :read, :share) in const [
      (places: false, levels: [25, 50, 75, 100], read: ['€50.00 a month'], share: 100),
      (places: true, levels: [100], read: ['€50.00 a month'], share: 100),
      (places: true, levels: [50, 100], read: ['50% · €50.00 a month', '100% · €50.00 a month'], share: 50),
    ]) {
      testWidgets('with one fee for everybody, ${levels.length} levels ${places ? 'and' : 'without'} places, it reads ${read.first}', (tester) async {
        final workspace = await _pumpMembers(tester,
            repository: FakeWorkspaceRepository.withWorkspace(featureFlags: {WorkspaceFeature.placeBooking.dbKey: places}),
            money: DemoMoney()
              ..subscriptionLevels = SubscriptionLevels(enabledPresets: levels)
              ..feeBands.replaceRange(0, 3, const [FeeBand(id: 'b', workspaceId: 'ws-1', fromPct: 0, toPct: 100, feeCents: 5000, overageFeeCents: 0)]));
        await _openAdd(tester);
        await tester.ensureVisible(plan);
        await tester.tap(plan);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        for (final text in read) {
          expect(find.text(text), findsOneWidget);
        }
        expect(find.textContaining('a month'), findsNWidgets(read.length));
        await tester.tap(find.text(read.first));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await _saveAs(tester, 'Lena', 'Vogt');
        expect(workspace.otherMembers.last.subscriptionPct, share);
      });
    }

    testWidgets('is not asked in a business without places', (tester) async {
      final workspace = await _pumpMembers(tester,
          repository: FakeWorkspaceRepository.withWorkspace(
              featureFlags: {WorkspaceFeature.placeBooking.dbKey: false}));
      await _openAdd(tester);
      expect(plan, findsNothing);
      await _saveAs(tester, 'Lena', 'Vogt');
      expect(workspace.otherMembers.last.subscriptionPct, 0);
    });

    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('fits a ${width.toInt()} wide page', (tester) async {
        await _pumpMembers(tester);
        await _openAdd(tester);
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        await tester.ensureVisible(plan);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(plan.hitTestable(), findsOneWidget);
      });
    }
  });

  testWidgets(
      'the admin creates a managed profile, lands on its page, hands it over',
      (tester) async {
    final workspace = await _pumpMembers(tester);

    // #4795 -- a managed profile is added from the page's More
    await tester.tap(find.byKey(const ValueKey('members-more')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('members-add-managed')));
    await tester.pumpAndSettle();
    expect(find.textContaining('has no account yet'), findsOneWidget,
        reason: 'the form says whose data this is');

    await _type(tester, 'first-name', 'Gaspard');
    await _type(tester, 'last-name', 'Moreau');
    await _type(tester, 'company', 'SASU Exemple');
    await _type(tester, 'street', '12 rue des Exemples');
    await _type(tester, 'postal-code', '34500');
    await _type(tester, 'city', 'Béziers');
    await tester.tap(find.byKey(const ValueKey('personal-info-save')));
    await tester.pumpAndSettle();

    final created = workspace.otherMembers.last;
    expect(created.isManaged, isTrue);
    expect(created.managedIdentity.company, 'SASU Exemple');
    expect(find.text('Managed profile created'), findsOneWidget);
    // Let that snack expire: the messenger queues the next behind it.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Straight on the member page: named from the identity, marked.
    // #912 — a client with a company is named by the company.
    expect(find.text('SASU Exemple'), findsWidgets);
    expect(find.text('Managed'), findsOneWidget);
    expect(find.byKey(const ValueKey('member-page-message')), findsNothing,
        reason: 'nobody reads a message to a managed member');

    // The page's ListView is not the only Scrollable (chips scroll too).
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('member-page-managed-edit')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    // #912 — the company is the tile's title; the block beneath it
    // carries the address, no longer repeating the company.
    expect(
        find.text('Gaspard MOREAU, 12 rue des Exemples, 34500 BÉZIERS'),
        findsOneWidget,
        reason: 'the identity tile shows the postal block');

    // Revoking calls the repository and confirms.
    await tester.tap(find.byKey(const ValueKey('member-page-revoke-handover')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(workspace.revokedHandovers, [created.id]);
    expect(find.text('Handover revoked'), findsOneWidget);
    await tester.pumpAndSettle();

    // Handing over opens the invite sheet prefilled from the identity;
    // the code it mints is bound to the member.
    await tester.tap(find.byKey(const ValueKey('member-page-hand-over')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Gaspard'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Moreau'), findsOneWidget);
  });

  group('#1561 — the edit form never saves an identity it never loaded', () {
    const stored = PersonalInfo(
      firstName: 'Anne',
      lastName: 'Dupont',
      street: '12 rue des Lilas',
      postalCode: '34120',
      city: 'Pézenas',
      email: 'anne@example.org',
    );

    /// Opens the managed member's edit form with [workspace]'s identity
    /// read still in flight.
    Future<void> openEdit(
      WidgetTester tester,
      _GatedIdentity workspace,
      String name,
    ) async {
      await _pumpMembers(tester, repository: workspace);
      await tester.scrollUntilVisible(find.text(name), 120,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('member-page-managed-edit')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('member-page-managed-edit')));
      // NOT pumpAndSettle: the loading view's spinner never settles.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('a pending read shows no form, and the late identity is the '
        'one that gets edited', (tester) async {
      final workspace = _GatedIdentity();
      await workspace.createManagedMember('ws-1', stored, requestId: 'made-1');
      await openEdit(tester, workspace, 'Anne DUPONT');

      // In flight: nothing to type into, nothing to save. Before the fix
      // the form was mounted on PersonalInfo.empty right here.
      expect(find.byKey(const ValueKey('personal-info-first-name')),
          findsNothing);
      expect(find.byKey(const ValueKey('personal-info-save')), findsNothing,
          reason: 'Save may not be offered for a value never loaded');

      workspace.gate.complete();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Anne'), findsOneWidget,
          reason: 'the identity that arrived seeds the fields');

      await _type(tester, 'phone-number', '+33 6 12 34 56 78');
      await tester.tap(find.byKey(const ValueKey('personal-info-save')));
      await tester.pumpAndSettle();

      // One field changed; `update_managed_identity` replaces the whole
      // row, so every other field must still be in what was sent.
      final saved = workspace.otherMembers.single.managedIdentity;
      expect(saved.phone, '+33 6 12 34 56 78');
      expect(saved.firstName, 'Anne');
      expect(saved.lastName, 'Dupont');
      expect(saved.street, '12 rue des Lilas');
      expect(saved.postalCode, '34120');
      expect(saved.city, 'Pézenas');
      expect(saved.email, 'anne@example.org');
    });

    testWidgets('a transport failure says so and offers the read again, '
        'instead of reading as an empty identity', (tester) async {
      final workspace = _GatedIdentity()..failWith = Exception('offline');
      await workspace.createManagedMember('ws-1', stored, requestId: 'made-2');
      await openEdit(tester, workspace, 'Anne DUPONT');
      workspace.gate.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('personal-info-save')), findsNothing);
      // #4414: a failed read is the shared read failure, with Try again.
      expect(find.byType(ReadFailureBanner), findsOneWidget);

      // Try again re-reads; this time the server answers.
      workspace
        ..failWith = null
        ..gate = Completer<void>()
        ..gate.complete();
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Anne'), findsOneWidget);
      expect(workspace.reads, greaterThan(1));
    });

    testWidgets('a refusal reads as a refusal, not as a blank form',
        (tester) async {
      final workspace = _GatedIdentity()
        ..failWith = const PostgrestException(
            message: 'not allowed to read this profile', code: DkCode.dkn01);
      await workspace.createManagedMember('ws-1', stored, requestId: 'made-3');
      await openEdit(tester, workspace, 'Anne DUPONT');
      workspace.gate.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('personal-info-save')), findsNothing);
      expect(find.textContaining('do not have the permission'), findsOneWidget);
      expect(find.text('Try again'), findsNothing,
          reason: 'a refusal is an answer; retrying it changes nothing');
    });
  });

  testWidgets('a bound invitation carries the member it hands over',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    final id = await workspace.createManagedMember(
        'ws-1', const PersonalInfo(firstName: 'Anne', lastName: 'Dupont'), requestId: 'made-4');
    final code = await workspace.createInvitation('ws-1',
        isAdmin: false, memberId: id);
    expect(workspace.mintedInvitations.single.memberId, id);
    expect(code, isNotEmpty);
    await workspace.revokeHandover(id);
    expect(workspace.mintedInvitations, isEmpty);
  });
}
