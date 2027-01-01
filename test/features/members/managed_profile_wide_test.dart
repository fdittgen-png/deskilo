// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a managed member in the room its page really has: two columns at a desk, one on a phone, and nothing of
// what is being typed is lost when the window changes between the two.
import 'dart:async';

import 'package:deskilo/app/desk_members/first_plan_field.dart';
import 'package:deskilo/app/page_frame.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/core/people/same_person_port_provider.dart';
import 'package:deskilo/core/ui/inline_banner.dart';
import 'package:deskilo/core/ui/kit/form_scroll.dart';
import 'package:deskilo/features/members/presentation/screens/managed_profile_screen.dart';
import 'package:deskilo/features/members/presentation/widgets/managed_access_editor.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/managed_access.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/already_here_port.dart';
import '../../helpers/identity_form_tab.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _field(String name) => _key('personal-info-$name');

const _stored = PersonalInfo(
  firstName: 'Lena',
  lastName: 'Vogt',
  street: 'Hafenstr. 3',
  postalCode: '20457',
  city: 'Hamburg',
  countryCode: 'DE',
  email: 'lena@example.org',
);

/// A business whose answers the test holds back: the identity of a member, and the making of a new one.
class _Held extends FakeWorkspaceRepository {
  _Held()
    : super.withWorkspace(
        featureFlags: {
          for (final f in const [WorkspaceFeature.managedProfiles, WorkspaceFeature.managedProfileAccess]) f.name: true,
        },
      );

  Completer<void>? identity;
  Completer<void>? making;
  Exception? refusal;

  /// While true the member is made and the answer does not come.
  bool loses = false;
  final ids = <String>[];
  int made = 0;
  int changed = 0;

  @override
  Future<PersonalInfo> managedIdentityOf(String memberId) async {
    await identity?.future;
    if (refusal case final refused?) throw refused;
    return super.managedIdentityOf(memberId);
  }

  @override
  Future<String> createManagedMember(
    String workspaceId,
    PersonalInfo identity, {
    ManagedAccess access = ManagedAccess.unnarrowed,
    int share = 0,
    required String requestId,
  }) async {
    made++;
    ids.add(requestId);
    await making?.future;
    final id = await super.createManagedMember(workspaceId, identity, access: access, requestId: requestId);
    if (loses) throw TimeoutException('the answer is lost');
    return id;
  }

  @override
  Future<void> updateManagedIdentity(String memberId, PersonalInfo identity) {
    changed++;
    return super.updateManagedIdentity(memberId, identity);
  }
}

void main() {
  late RecordedSamePerson port;
  late FakeWorkspaceRepository space;

  /// The page in the measure its route declares: of somebody new, or of [memberId] who is stored already. [panel] is the
  /// room it is given inside a wider window.
  Future<void> open(
    WidgetTester tester, {
    String? memberId,
    PersonalInfo stored = _stored,
    Size size = const Size(1366, 768),
    double? panel,
    Locale? locale,
    double? textScale,
    TextDirection? direction,
    FakeWorkspaceRepository? repository,
    bool settle = true,
  }) async {
    port = RecordedSamePerson();
    space = repository ?? FakeWorkspaceRepository.withWorkspace();
    if (memberId != null) space.addManagedMember(memberId, space.workspaces.first.id, stored);
    final page = ManagedProfileScreen(
      memberId: memberId,
      planField: (share, onChanged) => FirstPlanField(share: share, onChanged: onChanged),
    );
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(
          path: '/new',
          builder: (context, _) => Directionality(
            textDirection: direction ?? Directionality.of(context),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              // the order of Tab is the one the app gives every page
              child: FocusTraversalGroup(
                policy: PageTraversalPolicy(),
                child: SizedBox(width: panel, child: framePage('/members/managed', page, inside: true)),
              ),
            ),
          ),
        ),
        GoRoute(path: '/member/:id', builder: (_, state) => Scaffold(body: Text('at ${state.uri}'))),
      ],
    );
    addTearDown(router.dispose);
    await pumpApp(
      tester,
      null,
      router: router,
      size: size,
      locale: locale,
      textScale: textScale,
      overrides: [
        ...standardTestOverrides(workspace: space),
        samePersonPortProvider.overrideWithValue(port),
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.managedProfiles, WorkspaceFeature.managedProfileAccess}),
      ],
    );
    // a read the test holds back never settles
    settle ? await tester.pumpAndSettle() : await tester.pump(const Duration(milliseconds: 50));
  }

  /// Gives the window another size, as a person does who drags its edge.
  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  /// Scrolls to Save, as a person does who has filled the form.
  Future<void> revealSave(WidgetTester tester) async {
    await tester.ensureVisible(_field('save'));
    await tester.pumpAndSettle();
  }

  bool sameLine(WidgetTester tester, String a, String b) =>
      tester.getTopLeft(_field(a)).dy == tester.getTopLeft(_field(b)).dy;

  /// Whether the phone number stands beside its country, not under it.
  bool besideCountry(WidgetTester tester) =>
      tester.getRect(_field('phone-number')).left > tester.getRect(_field('phone-country')).right;

  /// How far the page scrolls.
  double extent(WidgetTester tester) => tester
      .state<ScrollableState>(find.ancestor(of: _field('street'), matching: find.byType(Scrollable)).last)
      .position
      .maxScrollExtent;

  EditableTextState editable(WidgetTester tester, String name) =>
      tester.state<EditableTextState>(find.descendant(of: _field(name), matching: find.byType(EditableText)));

  setUpAll(loadRealFonts);

  testWidgets('at a desk width first and last name share a line, and what is typed survives a resize', (tester) async {
    await open(tester);
    expect(sameLine(tester, 'first-name', 'last-name'), isTrue);
    await tester.enterText(_field('last-name'), 'Martinsen');
    final typing = editable(tester, 'last-name');
    typing.widget.controller.selection = const TextSelection.collapsed(offset: 3);
    tester.widget<FirstPlanField>(find.byType(FirstPlanField)).onChanged(50);
    await tester.pump();
    for (final (size, paired) in const [(Size(390, 844), false), (Size(768, 1024), true), (Size(1440, 900), true)]) {
      await resize(tester, size);
      expect(sameLine(tester, 'first-name', 'last-name'), paired, reason: '$size');
      expect(editable(tester, 'last-name'), same(typing), reason: 'the field is moved, not built anew');
      expect(typing.widget.controller.text, 'Martinsen');
      expect(typing.widget.controller.selection.baseOffset, 3);
      expect(typing.widget.focusNode.hasFocus, isTrue);
      expect(tester.widget<FirstPlanField>(find.byType(FirstPlanField)).share, 50);
    }
    expect(port.asked, isEmpty, reason: 'no field was left, so nothing was asked');
  });

  for (final (what, size, panel, beside, paired) in const [
    ('a phone', Size(390, 844), null, false, false),
    ('a tablet held upright', Size(768, 1024), null, false, true),
    ('a small desk', Size(1366, 768), null, true, true),
    ('a large desk', Size(1920, 1080), null, true, true),
    ('a narrow panel in a wide window', Size(1920, 1080), 380.0, false, false),
  ]) {
    for (final locale in const [Locale('en'), Locale('de'), Locale('fr')]) {
      testWidgets('$what, ${locale.languageCode}: every control is whole and Save is reached', (tester) async {
        for (final id in [null, 'x-1']) {
          await tester.pumpWidget(const SizedBox());
          await open(tester, memberId: id, size: size, panel: panel, locale: locale);
          expect(tester.takeException(), isNull);
          final room = Rect.fromLTWH(0, 0, panel ?? size.width, size.height);
          for (final name in ['first-name', 'last-name', 'city', 'email', 'phone-number', 'legal-id', 'preview']) {
            final rect = tester.getRect(_field(name));
            expect(rect.left >= room.left && rect.right <= room.right, isTrue, reason: '$name at $rect');
          }
          expect(sameLine(tester, 'first-name', 'last-name'), paired);
          expect(sameLine(tester, 'vat-id', 'legal-id'), paired, reason: 'both labels are whole on one line');
          expect(sameLine(tester, 'postal-code', 'city'), isTrue, reason: 'both labels fit a phone too');
          expect(besideCountry(tester), paired, reason: 'the number stands beside the country it is read in');
          expect(tester.getRect(_field('email')).top, greaterThan(tester.getRect(_field('phone-number')).bottom));
          expect(tester.getSize(_field('email')).width, tester.getSize(_field('street')).width);
          expect(
            tester.getRect(_field('preview')).left > tester.getRect(_field('legal-id')).right,
            beside,
            reason: 'the preview stands beside the fields where the room holds both',
          );
          await revealSave(tester);
          expect(room.contains(tester.getRect(_field('save')).center), isTrue);
          expect(_field('save').hitTestable(), findsOneWidget);
        }
      });
    }
  }

  // the ceilings are what the same fixture scrolled when every field had a line of its own in a column of 640
  for (final (size, ceilingNew, ceilingEdit) in const [(Size(1366, 768), 474.0, 426.0), (Size(1440, 900), 342.0, 294.0)]) {
    testWidgets('at ${size.width.round()} the page scrolls less than the one column did', (tester) async {
      for (final (id, ceiling) in [(null, ceilingNew), ('x-1', ceilingEdit)]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, memberId: id, size: size);
        final access = find.byType(ManagedAccessEditor);
        final below = access.evaluate().isEmpty ? 0 : tester.getSize(access).height + 28;
        expect(extent(tester) - below, lessThan(ceiling / 2));
      }
    });
  }

  testWidgets('text at twice its size stacks what no longer fits and cuts nothing', (tester) async {
    for (final size in const [Size(390, 844), Size(1366, 768)]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, size: size, textScale: 2, locale: const Locale('de'));
      expect(tester.takeException(), isNull);
      expect(sameLine(tester, 'vat-id', 'legal-id'), isFalse);
      await revealSave(tester);
      expect(_field('save').hitTestable(), findsOneWidget);
    }
  });

  testWidgets('read from right to left, the first name and the fields stand at the right', (tester) async {
    await open(tester, direction: TextDirection.rtl);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(_field('first-name')).left, greaterThan(tester.getRect(_field('last-name')).right));
    expect(tester.getRect(_field('preview')).right, lessThan(tester.getRect(_field('legal-id')).left));
  });

  testWidgets('with the keyboard open on a phone the field being filled and Save are above it', (tester) async {
    await open(tester, size: const Size(390, 844));
    await tester.ensureVisible(_field('email'));
    await tester.tap(_field('email'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(_field('email')).bottom, lessThanOrEqualTo(844 - 336));
    await revealSave(tester);
    expect(tester.getRect(_field('save')).bottom, lessThanOrEqualTo(844 - 336));
  });

  for (final size in const [Size(1366, 768), Size(390, 844)]) {
    testWidgets('at ${size.width.round()} Tab walks the fields as they are asked, then the plan, then Save', (tester) async {
      await open(tester, size: size);
      expect(await tabThroughIdentity(tester), [...identityTabOrder, 'plan', 'save']);
    });
  }

  testWidgets('who was found is said once, under what it was found by and as wide as the form, however the window changed meanwhile', (tester) async {
    await open(tester);
    port.hits = const [PersonHit(kind: PersonHitKind.customer, id: 'c-1', name: 'Sophie Martin', reason: 'email')];
    final late = port.holdNext = Completer<SamePersonAnswer>();
    await leaveField(tester, 'personal-info-email', 'sophie@example.org');
    await resize(tester, const Size(390, 844));
    late.complete((hits: port.hits, more: false));
    await tester.pumpAndSettle();
    await resize(tester, const Size(1366, 768));
    expect(port.asked, hasLength(1));
    final found = tester.getRect(_key('already-here-c-1'));
    expect(found.left, tester.getRect(_field('email')).left);
    expect(found.right, tester.getRect(_field('email')).right);
    expect(found.top, greaterThanOrEqualTo(tester.getRect(_field('email')).bottom));
  });

  testWidgets('a refused number keeps its reason through a resize and does not move the country beside it', (tester) async {
    await open(tester);
    await tester.enterText(_field('phone-number'), '12');
    await tester.pump();
    final before = tester.getTopLeft(_field('phone-number')) - tester.getTopLeft(_field('phone-country'));
    final reason = find.descendant(of: _field('phone-number'), matching: find.textContaining('country'));
    final quiet = reason.evaluate().length;
    await revealSave(tester);
    await pressKey(tester, 'personal-info-save');
    expect(reason.evaluate().length, greaterThan(quiet));
    expect(tester.getTopLeft(_field('phone-number')) - tester.getTopLeft(_field('phone-country')), before);
    await resize(tester, const Size(390, 844));
    expect(reason.evaluate().length, greaterThan(quiet));
    expect(space.otherMembers.where((m) => m.isManaged), isEmpty);
  });

  testWidgets('a window that changes during a save sends the form once, and the member opens', (tester) async {
    final held = _Held()..making = Completer<void>();
    await open(tester, repository: held);
    await tester.enterText(_field('last-name'), 'Vogt');
    await revealSave(tester);
    await tester.tap(_field('save'));
    await tester.tap(_field('save'));
    await resize(tester, const Size(390, 844));
    expect(editable(tester, 'last-name').widget.controller.text, 'Vogt');
    expect(tester.widget<FilledButton>(_field('save')).onPressed, isNull);
    held.making!.complete();
    await tester.pumpAndSettle();
    expect(held.made, 1);
    expect(find.textContaining('at /member/'), findsOneWidget);
  });

  for (final reopens in [false, true]) {
    testWidgets('saved again after a lost answer${reopens ? ' in the form opened anew' : ''} the member is there once', (
      tester,
    ) async {
      final held = _Held()..loses = true;
      await open(tester, repository: held);
      final before = held.otherMembers.length;
      await tester.enterText(_field('last-name'), 'Vogt');
      await revealSave(tester);
      await tester.tap(_field('save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('it is recorded only once'), findsOneWidget);
      held.loses = false;
      if (reopens) {
        final router = GoRouter.of(tester.element(find.byType(ManagedProfileScreen)))..go('/member/none');
        await tester.pumpAndSettle();
        expect(find.byType(ManagedProfileScreen), findsNothing);
        router.go('/new');
        await tester.pumpAndSettle();
        await tester.enterText(_field('last-name'), 'Vogt');
      }
      // the message lies over the button until it goes
      ScaffoldMessenger.of(tester.element(find.byType(ManagedProfileScreen))).clearSnackBars();
      await revealSave(tester);
      await tester.tap(_field('save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('at /member/managed-'), findsOneWidget);
      expect(held.ids, hasLength(2));
      expect(held.ids.toSet(), hasLength(1));
      expect(held.otherMembers, hasLength(before + 1));
    });
  }

  testWidgets('country, region and address of a stored member are saved as they were after a resize', (tester) async {
    const abroad = PersonalInfo(firstName: 'Ann', lastName: 'Lee', street: '1 Main St', postalCode: '10001', city: 'New York', subdivision: 'NY', countryCode: 'US');
    final held = _Held();
    await open(tester, memberId: 'x-1', stored: abroad, repository: held);
    expect(_key('personal-info-region-US'), findsOneWidget);
    await tester.enterText(_field('city'), 'Albany');
    await resize(tester, const Size(390, 844));
    await resize(tester, const Size(1920, 1080));
    await revealSave(tester);
    await pressKey(tester, 'personal-info-save');
    expect(held.changed, 1);
    expect(held.managedIdentities['x-1'], abroad.copyWith(city: 'Albany').normalized());
  });

  testWidgets('a late read and a refused one never put an empty form over a stored identity', (tester) async {
    final held = _Held()..identity = Completer<void>();
    await open(tester, memberId: 'x-1', repository: held, settle: false);
    expect(_field('save'), findsNothing);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(_field('save'), findsNothing);
    held.identity!.complete();
    await tester.pumpAndSettle();
    expect(editable(tester, 'city').widget.controller.text, 'Hamburg');

    // the right is taken away while the form is open: the page says so and offers nothing to save
    held.refusal = const PostgrestException(message: 'not permitted', code: PgCode.insufficientPrivilege);
    ProviderScope.containerOf(tester.element(find.byType(ManagedProfileScreen))).invalidate(managedIdentityProvider('x-1'));
    await tester.pumpAndSettle();
    expect(_field('save'), findsNothing);
    expect(find.byType(InlineBanner), findsOneWidget);
    expect(held.changed, 0);
    expect(held.managedIdentities['x-1'], _stored.normalized());
  });

  testWidgets('who may administer the member stands under Save, as wide as the form, and saves by itself', (tester) async {
    final held = _Held();
    await open(tester, memberId: 'x-1', repository: held);
    await tester.enterText(_field('city'), 'Kiel');
    final access = find.byType(ManagedAccessEditor);
    expect(tester.getRect(access).top, greaterThan(tester.getRect(_field('save')).bottom));
    expect(tester.getRect(access).left, tester.getRect(_field('save')).left);
    expect(tester.getRect(access).right, tester.getRect(_field('preview')).right);
    // a field just typed in draws the page back to its caret
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await pressKey(tester, 'managed-access-admins');
    expect(held.lastManagedAccess, isNotNull);
    expect(held.changed, 0, reason: 'the form is not saved with it');
    expect(editable(tester, 'city').widget.controller.text, 'Kiel');
  });
}
