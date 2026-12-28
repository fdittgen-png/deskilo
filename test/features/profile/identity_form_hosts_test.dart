// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every page and task that shows the one identity form, in the room it really has: the desk's pages and the buyer's task
// put short fields side by side where their labels are whole, and the page of Me keeps the column it has.
import 'package:deskilo/app/page_frame.dart';
import 'package:deskilo/features/money/domain/guest_pass.dart';
import 'package:deskilo/features/money/presentation/screens/guest_passes_screen.dart';
import 'package:deskilo/features/money/providers/guest_pass_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/profile/presentation/screens/personal_info_screen.dart';
import 'package:deskilo/features/sessions/presentation/class_buyer_form.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/identity_form_tab.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _field(String name) => _key('personal-info-$name');

/// The guest passes of a business with one pass and one place; it keeps what is sold.
class _Passes implements GuestPassRepository {
  final sold = <Map<String, dynamic>>[];

  @override
  Future<List<GuestPassOffer>> offers(String workspaceId) async => const [
    GuestPassOffer(id: 'day', name: 'Day pass', unit: GuestPassUnit.day, priceCents: 2400),
  ];

  @override
  Future<List<GuestPassRecord>> passesSold(String workspaceId) async => const [];

  @override
  Future<List<GuestPassPlace>> places(String workspaceId) async => const [(seatId: 'seat-1', label: 'Ground · A1')];

  @override
  Future<GuestPassSale> sell(
    String workspaceId, {
    required GuestPassDraft draft,
    required Map<String, dynamic> guest,
    required String requestId,
  }) async {
    sold.add(guest);
    return const GuestPassSale(passId: 'p', memberId: 'g', reservationIds: ['r'], units: 1, amountCents: 2400, invoiceId: 'i');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(loadRealFonts);

  /// The page [route] draws, in the measure that route declares.
  Future<void> openPage(WidgetTester tester, String route, Widget page, Size size, {_Passes? passes}) async {
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => framePage(route, page, inside: true))],
    );
    addTearDown(router.dispose);
    await pumpApp(
      tester,
      null,
      router: router,
      size: size,
      overrides: [
        ...standardTestOverrides(),
        if (passes != null) ...[
          guestPassRepositoryProvider.overrideWithValue(passes),
          myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices}),
        ],
      ],
    );
    await tester.pumpAndSettle();
  }

  /// The task that asks a buyer who they are, opened over a page; [answers] keeps what it closes with.
  Future<void> openBuyer(WidgetTester tester, Size size, List<PersonalInfo?> answers) async {
    final page = Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => answers.add(await askClassBuyer(context, PersonalInfo.empty)),
          child: const Text('go'),
        ),
      ),
    );
    await openPage(tester, '/me', page, size);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  bool sameLine(WidgetTester tester, String a, String b) =>
      tester.getTopLeft(_field(a)).dy == tester.getTopLeft(_field(b)).dy;

  /// Leaves the field being typed in, whose caret would draw the page back, scrolls to [key] and taps it.
  Future<void> press(WidgetTester tester, String key) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(_key(key));
    await tester.pumpAndSettle();
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  }

  // read from the page before the other hosts asked for pairs: left, top, width of each field
  for (final (size, width, tops) in const [
    (Size(390, 844), 358.0, (first: 242.0, last: 310.0, city: 542.0, email: 854.0, legal: 990.0, preview: 1082.0, save: 1260.0)),
    (Size(1440, 900), 720.0, (first: 206.0, last: 274.0, city: 506.0, email: 818.0, legal: 954.0, preview: 1046.0, save: 1208.0)),
  ]) {
    testWidgets('the page of Me is the column it was at ${size.width.round()}', (tester) async {
      await openPage(tester, '/me/account/personal', const PersonalInfoScreen(mine: true), size);
      expect(tester.takeException(), isNull);
      Rect rect(String name) => tester.getRect(_field(name));
      for (final (name, top) in [
        ('first-name', tops.first),
        ('last-name', tops.last),
        ('email', tops.email),
        ('legal-id', tops.legal),
        ('preview', tops.preview),
        ('save', tops.save),
      ]) {
        expect((rect(name).left, rect(name).top.roundToDouble(), rect(name).width), (16, top, width), reason: name);
      }
      expect(rect('postal-code').width, 140);
      expect((rect('city').left, rect('city').top.roundToDouble()), (168, tops.city));
    });
  }

  for (final (size, paired) in const [(Size(390, 844), false), (Size(768, 1024), true), (Size(1440, 900), true)]) {
    final width = size.width.round();

    testWidgets('personal details in the settings at $width: typed text survives, one Save', (tester) async {
      await openPage(tester, '/settings/personal-info', const PersonalInfoScreen(), size);
      expect(tester.takeException(), isNull);
      expect(sameLine(tester, 'first-name', 'last-name'), paired);
      expect(sameLine(tester, 'vat-id', 'legal-id'), paired);
      await tester.enterText(_field('last-name'), 'Berg');
      tester.view.physicalSize = paired ? const Size(390, 844) : const Size(1440, 900);
      await tester.pumpAndSettle();
      expect(sameLine(tester, 'first-name', 'last-name'), !paired);
      expect(find.descendant(of: _field('last-name'), matching: find.text('Berg')), findsOneWidget);
      await press(tester, 'personal-info-save');
      expect(tester.takeException(), isNull);
    });

    testWidgets('personal details in the settings at $width: Tab walks the fields as they are asked', (tester) async {
      await openPage(tester, '/settings/personal-info', const PersonalInfoScreen(), size);
      expect((await tabThroughIdentity(tester)).where((name) => !name.startsWith('birthday')), [...identityTabOrder, 'save']);
    });

    testWidgets('the buyer of a class at $width: what is missing is said, then the task closes', (tester) async {
      final answers = <PersonalInfo?>[];
      await openBuyer(tester, size, answers);
      expect(tester.takeException(), isNull);
      expect(sameLine(tester, 'first-name', 'last-name'), paired);
      await press(tester, 'personal-info-save');
      expect(_key('class-buyer-missing'), findsOneWidget);
      expect(answers, isEmpty);
      for (final (name, text) in const [
        ('first-name', 'Ann'),
        ('last-name', 'Lee'),
        ('street', 'Hafenstr. 3'),
        ('postal-code', '20457'),
        ('city', 'Hamburg'),
        ('email', 'ann@example.org'),
        ('country', 'DE'),
      ]) {
        await tester.enterText(_field(name), text);
      }
      await press(tester, 'personal-info-save');
      expect(answers.single?.lastName, 'Lee');
    });

    testWidgets('a guest pass at $width: the whole form scrolls, and Save sells it', (tester) async {
      final passes = _Passes();
      await openPage(tester, '/money/guest-passes', const GuestPassesScreen(), size, passes: passes);
      await press(tester, 'guest-pass-sell');
      expect(tester.takeException(), isNull, reason: 'the form is longer than the window and scrolls');
      expect(sameLine(tester, 'first-name', 'last-name'), paired);
      expect(tester.getSize(_field('street')).width, lessThanOrEqualTo(640));
      await tester.enterText(_field('first-name'), 'Gina');
      await tester.enterText(_field('last-name'), 'Guest');
      await press(tester, 'guest-pass-seat');
      await tester.tap(find.text('Ground · A1').last);
      await tester.pumpAndSettle();
      await press(tester, 'personal-info-save');
      expect(passes.sold.single['last_name'], 'Guest');
    });
  }
}
