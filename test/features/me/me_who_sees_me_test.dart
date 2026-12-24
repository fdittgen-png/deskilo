// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- Me › Who sees me: each audience picked on a part's dial is saved and the public card follows it; each
// viewer of the card sees what the server would show them; a change made meanwhile on another device shows the
// existing conflict notice and writes nothing. At 390 and 1440, light and dark, text at 1.0 and 1.3. Every fake is set
// here.
import 'package:deskilo/app/me_money_wiring.dart';
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/fake_billing_access.dart';
import 'package:deskilo/features/me/domain/business_capacities.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/domain/visibility.dart';
import 'package:deskilo/features/me/presentation/end_question.dart' show EndQuestion;
import 'package:deskilo/features/me/providers/me_providers.dart' show myReservationsSourcesFromMe;
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/no_my_sessions.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _phone = Size(390, 1600);
const _desk = Size(1440, 1600);

FakeMeRepository _me() => FakeMeRepository(
  accounts: {
    'user-1': FakeAccount(
      name: 'Ana Weber',
      profession: 'Potter',
      email: 'ana@example.com',
      spaces: {'ws-1'},
    ),
  },
  spaceLabels: {'ws-1': 'Atelier'},
);

Future<void> _pump(
  WidgetTester tester,
  FakeMeRepository me,
  Size size, {
  List<ConnectedInstallation> connected = const [],
  FakeAccountActivityRepository? activity,
  List<Override> also = const [],
  bool owner = false,
}) async {
  final workspace = FakeWorkspaceRepository(workspaces: []);
  workspace.myMember = workspace.myMember.copyWith(isOwner: owner);
  final router = await pumpMeApp(
    tester,
    workspace: workspace,
    me: me,
    size: size,
    connectedSources: connected,
    accountActivity: activity,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true), ...also],
  );
  await goTo(tester, router, '/me/account');
}

String _pillKey(VisibilityField field, VisibilityAudience audience) =>
    'me-audience-${field.wire}-${audience.name}';

Finder _pill(VisibilityField field, VisibilityAudience audience) =>
    _key(_pillKey(field, audience));

/// Ana as two businesses know her: a member who teaches at the Atelier (one engagement ended), and the reader of a
/// customer's invoices at the Brew Bar.
FakeMeRepository _known() =>
    _me()
      ..knowingBusinesses = () => [
        KnowingBusiness(
          workspaceId: 'ws-1',
          name: 'Atelier',
          capacities: [
            BusinessCapacity(
              BusinessCapacityKind.member,
              BusinessCapacityState.holds,
              since: DateTime(2025),
            ),
            BusinessCapacity(
              BusinessCapacityKind.practitioner,
              BusinessCapacityState.ended,
              since: DateTime(2025),
              until: DateTime(2025, 6),
            ),
            BusinessCapacity(
              BusinessCapacityKind.practitioner,
              BusinessCapacityState.holds,
              since: DateTime(2025, 6),
            ),
          ],
        ),
        KnowingBusiness(
          workspaceId: 'ws-9',
          name: 'Brew Bar',
          capacities: [
            BusinessCapacity(
              BusinessCapacityKind.billing,
              BusinessCapacityState.ended,
              since: DateTime(2026, 3),
              until: DateTime(2026, 4, 2),
            ),
          ],
        ),
      ];

/// Opens the detail of the business [id] and waits for the peek to stand.
Future<void> _open(WidgetTester tester, String id) async {
  await _tap(tester, _key('known-business-$id'));
  await tester.pump(const Duration(milliseconds: 600));
}

/// The texts of the detail, in order.
List<String> _detail(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: _key('known-business-peek'), matching: find.byType(Text)),
  ))
    ?text.data,
];

/// The bookings of the account: one place at the Atelier tomorrow, or a read that fails.
class _Booked implements MyReservationsRepository {
  bool failing = false;

  /// What was asked for, by name: an act must never write a booking.
  final List<String> writes = [];

  @override
  Future<MyReservationsLimits> limits() async => const MyReservationsLimits(
    windowDays: 7,
    maxDays: 60,
    concurrency: 4,
    timeout: Duration(seconds: 12),
  );

  @override
  Future<MyReservationsPage> page(MyReservationsSource source, MyReservationsQuery query) async {
    if (failing) throw StateError('down');
    final start = DateTime(kTestNow.year, kTestNow.month, kTestNow.day + 1, 9);
    return MyReservationsPage(
      source: source.installationId,
      items: [
        MyReservationItem(
          id: 'b1',
          workspaceId: 'ws-1',
          workspaceName: 'Atelier',
          placeKind: MyReservationPlaceKind.seat,
          placeId: 'seat-1',
          placeLabel: 'A1',
          startsAt: start,
          endsAt: start.add(const Duration(hours: 4)),
          status: ReservationStatus.reserved,
          checkedInAt: null,
          checkedOutAt: null,
        ),
      ],
      next: null,
      hasMore: false,
    );
  }

  @override
  Object? noSuchMethod(Invocation invocation) {
    writes.add('${invocation.memberName}');
    throw StateError('an act touched a booking');
  }
}

/// Ana at the Atelier in three capacities, member, teacher and reader of a customer's invoices, with a booked place and
/// an open invoice there. Each act changes the store its command writes, and the list is worked out from the stores.
class _Atelier {
  _Atelier() {
    grants.seedAccepted('ws-1', 'customer-1', 'AAAA');
    me
      ..billingSources = (() => [
        for (final (:workspaceId, :grant) in grants.acceptedBy('user-1'))
          if (grant.revokedAt == null) BillingAccessSource(grantId: grant.id, workspaceId: workspaceId),
      ])
      ..knowingBusinesses = () => [
        KnowingBusiness(
          workspaceId: 'ws-1',
          name: 'Atelier',
          capacities: [
            _capacity(BusinessCapacityKind.member, DateTime(2025), over: me.left.contains('ws-1')),
            // whoever leaves is no longer linked to their teacher's record: the server's list has it no more
            if (!me.left.contains('ws-1')) _capacity(BusinessCapacityKind.practitioner, DateTime(2025, 6)),
            for (final (workspaceId: _, :grant) in grants.acceptedBy('user-1'))
              _capacity(BusinessCapacityKind.billing, DateTime(2026, 3), over: grant.revokedAt != null),
          ],
        ),
      ];
  }

  final FakeMeRepository me = _me();
  final _Booked booked = _Booked();
  final FakeBillingAccessRepository grants = FakeBillingAccessRepository(
    customerOf: (_, _) => null,
    workspaceNameOf: (_) => 'Atelier',
    clock: () => kTestNow,
    account: 'user-1',
  );
  final FakeAccountActivityRepository activity = FakeAccountActivityRepository(
    derive: () => FinanceOverview(
      invoices: [
        FinanceInvoice(
          id: 'inv-1',
          workspaceId: 'ws-1',
          workspaceName: 'Atelier',
          number: 'F-1',
          issuedAt: DateTime.utc(2026),
          totalCents: 5000,
          paidCents: 0,
          currency: 'EUR',
          state: FinanceState.open,
        ),
      ],
    ),
  );

  /// One capacity since [since]; [over] once its act was done.
  static BusinessCapacity _capacity(BusinessCapacityKind kind, DateTime since, {bool over = false}) => BusinessCapacity(
    kind,
    over ? BusinessCapacityState.ended : BusinessCapacityState.holds,
    since: since,
    until: over ? DateTime(2026, 9, 9) : null,
  );

  /// Whether a grant of the account stands.
  bool get readsInvoices => grants.heldGrants.isNotEmpty;

  /// Opens the page and the detail of the Atelier.
  Future<void> open(WidgetTester tester, Size size, {bool owner = false}) async {
    await _pump(
      tester,
      me,
      size,
      activity: activity,
      owner: owner,
      also: [
        noMySessions,
        myReservationsSourcesFromMe,
        myReservationsRepositoryProvider.overrideWithValue(booked),
        personalBillingAccessRepositoryProvider.overrideWithValue(grants),
        ...meMoneyFromApp,
      ],
    );
    await _open(tester, 'ws-1');
  }
}

/// Taps [key] in the peek or its question, and waits for what follows to stand.
Future<void> _act(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Another installation the account is connected to.
ConnectedInstallation _elsewhere() => const ConnectedInstallation(
  endpoint: BackendEndpoint('https://other.example', 'sb_publishable_other'),
  account: 'remote-user',
  installationId: 'inst-other',
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tapIn(tester, 'me-account-list', finder);
}

/// Picks [audience] for [field]: chosen places ticks the Atelier; a widening is confirmed.
Future<void> _pick(
  WidgetTester tester,
  FakeMeRepository me,
  VisibilityField field,
  VisibilityAudience audience,
) async {
  await _tap(tester, _pill(field, audience));
  if (audience == VisibilityAudience.chosenSpaces) {
    await tester.tap(_key('visibility-space-${me.refOf('ws-1')}'));
    await tester.pump();
    await tester.tap(_key('visibility-save'));
    await tester.pumpAndSettle();
  }
  final confirm = _key('visibility-widen-confirm');
  if (confirm.evaluate().isNotEmpty) {
    await tester.tap(confirm);
    await tester.pumpAndSettle();
  }
}

Future<void> _viewAs(WidgetTester tester, PreviewAudience viewer) =>
    _tap(tester, _key('me-public-card-viewer-${viewer.name}'));

bool _cardShows(String part) => find
    .descendant(
      of: _key('visibility-preview'),
      matching: _key('visibility-preview-$part'),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  for (final (name, size, dark, scale) in [
    ('a phone, light, text 1.0', _phone, false, 1.0),
    ('a phone, dark, text 1.3', _phone, true, 1.3),
    ('a desk, light, text 1.0', _desk, false, 1.0),
    ('a desk, dark, text 1.3', _desk, true, 1.3),
  ]) {
    testWidgets(
      'on $name, every audience of About me is saved and the card follows it',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        tester.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final me = _me();
        await _pump(tester, me, size);
        expect(
          _key('visibility-wide'),
          size == _desk ? findsOneWidget : findsNothing,
        );
        // the card looks through the eyes of a member of my places
        expect(
          _cardShows('profession'),
          isFalse,
          reason: 'About is "only me" until chosen',
        );

        for (final (audience, seen) in [
          (VisibilityAudience.mySpaces, true),
          (VisibilityAudience.nobody, false),
          (VisibilityAudience.chosenSpaces, true),
          (VisibilityAudience.signedIn, true),
        ]) {
          await _pick(tester, me, VisibilityField.about, audience);
          final saved = me.accounts['user-1']!.visibility.of(
            VisibilityField.about,
          );
          expect(saved.audience, audience);
          expect(
            dialChosen(tester, _pillKey(VisibilityField.about, audience)),
            isTrue,
          );
          expect(
            _cardShows('profession'),
            seen,
            reason: '$audience: the card follows the saved value',
          );
        }
        expect(
          find.descendant(
            of: _key('visibility-field-about'),
            matching: find.text('Potter'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('contact details never offer "anyone signed in"', (tester) async {
    await _pump(tester, _me(), _phone);
    expect(
      _pill(VisibilityField.contactChannels, VisibilityAudience.signedIn),
      findsNothing,
    );
    expect(
      _pill(VisibilityField.contactChannels, VisibilityAudience.mySpaces),
      findsOneWidget,
    );
    expect(
      _pill(VisibilityField.presence, VisibilityAudience.signedIn),
      findsNothing,
    );
    expect(
      _pill(VisibilityField.identity, VisibilityAudience.signedIn),
      findsOneWidget,
    );
  });

  for (final size in [_phone, _desk]) {
    testWidgets(
      'at ${size.width.toInt()}, each viewer sees what the server shows them',
      (tester) async {
        final me = _me();
        me.accounts['user-1']!.visibility = MyVisibility.defaults.withField(
          VisibilityField.about,
          const FieldAudience(VisibilityAudience.signedIn),
        );
        me.published.add('user-1');
        await _pump(tester, me, size);

        for (final (viewer, name, profession, email) in [
          (PreviewAudience.mySpaces, true, true, false),
          (PreviewAudience.signedIn, false, true, false),
          (PreviewAudience.public, true, true, false),
          (PreviewAudience.nobody, true, true, true),
        ]) {
          await _viewAs(tester, viewer);
          expect(
            dialChosen(tester, 'me-public-card-viewer-${viewer.name}'),
            isTrue,
          );
          expect(_cardShows('name'), name, reason: '$viewer: name');
          expect(
            _cardShows('profession'),
            profession,
            reason: '$viewer: profession',
          );
          expect(_cardShows('email'), email, reason: '$viewer: e-mail');
        }
      },
    );
  }

  testWidgets(
    'a change made meanwhile on another device shows the conflict notice and writes nothing',
    (tester) async {
      final me = _me();
      await _pump(tester, me, _desk);
      me.accounts['user-1']!.visibility = me.accounts['user-1']!.visibility
          .withField(
            VisibilityField.about,
            const FieldAudience(VisibilityAudience.mySpaces),
          );
      await _pick(
        tester,
        me,
        VisibilityField.about,
        VisibilityAudience.signedIn,
      );
      expect(_key('visibility-conflict'), findsOneWidget);
      expect(find.text('Saved now: Members of my places'), findsOneWidget);
      expect(me.visibilityWrites, 0);
      await tester.tap(_key('visibility-conflict-keep'));
      await tester.pumpAndSettle();
      expect(
        dialChosen(
          tester,
          _pillKey(VisibilityField.about, VisibilityAudience.mySpaces),
        ),
        isTrue,
      );
      expect(
        _cardShows('profession'),
        isTrue,
        reason: 'the card shows what is saved now',
      );
    },
  );

  for (final (size, width) in [(_phone, '390'), (_desk, '1440')]) {
    testWidgets(
      'at $width: each business that knows me once, in words, and its detail in the peek',
      (tester) async {
        final me = _known();
        await _pump(tester, me, size);
        await tester.ensureVisible(_key('known-businesses'));
        await tester.pump();
        expect(find.text('Businesses that know me'), findsOneWidget);
        expect(find.text('Member · Practitioner'), findsOneWidget);
        expect(find.text('Invoice access, ended'), findsOneWidget);
        expect(me.businessesReads, 1, reason: 'one read for the whole page');

        await _open(tester, 'ws-1');
        final atelier = _detail(tester);
        expect(atelier, contains('Atelier'));
        expect(atelier, contains('Since Jan 1, 2025'));
        expect(atelier, contains('From Jan 1, 2025, ended on Jun 1, 2025'));
        expect(atelier, contains('Since Jun 1, 2025'));
        expect(atelier, contains('Name and photo'));
        expect(atelier, isNot(contains('Profession and bio')));
        await tester.tap(_key('known-business-peek-close'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));

        await _open(tester, 'ws-9');
        final brew = _detail(tester);
        expect(brew, contains('From Mar 1, 2026, ended on Apr 2, 2026'));
        expect(brew, contains('No part of your profile reaches it.'));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the detail of a business stands on a phone with text twice as large, every act within reach', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    await _pump(tester, _known(), _phone);
    await _open(tester, 'ws-1');
    expect(_key('known-business-leave'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('a part opened to my places reaches the business at once', (
    tester,
  ) async {
    final me = _known();
    await _pump(tester, me, _phone);
    await _pick(tester, me, VisibilityField.about, VisibilityAudience.mySpaces);
    await _open(tester, 'ws-1');
    expect(_detail(tester), contains('Profession and bio'));
  });

  testWidgets('a list that cannot be read says so and comes back', (
    tester,
  ) async {
    final me = _known()..businessesFailure = Exception('no answer');
    await _pump(tester, me, _phone);
    await tester.pump(const Duration(seconds: 2));
    expect(_key('known-businesses-unavailable'), findsOneWidget);
    expect(_key('known-businesses-none'), findsNothing);
    me.businessesFailure = null;
    await _tap(tester, _key('known-businesses-retry'));
    expect(_key('known-businesses-unavailable'), findsNothing);
    expect(_key('known-business-ws-1'), findsOneWidget);
  });

  testWidgets('known to no business: said so, with what the list leaves out', (
    tester,
  ) async {
    final me = _me()..knowingBusinesses = () => const [];
    await _pump(tester, me, _phone);
    expect(_key('known-businesses-none'), findsOneWidget);
    expect(_key('known-businesses-guests'), findsOneWidget);
    expect(_key('known-businesses-elsewhere'), findsNothing);
  });

  testWidgets('a connected installation answers for itself: not known here', (
    tester,
  ) async {
    await _pump(tester, _known(), _phone, connected: [_elsewhere()]);
    expect(_key('known-businesses-elsewhere'), findsOneWidget);
  });

  testWidgets('what a newer server names is kept in the list in plain words', (
    tester,
  ) async {
    final me = _me()
      ..knowingBusinesses = () => knowingBusinessesOf({
        'businesses': [
          {
            'workspace_id': 'ws-1',
            'name': null,
            'test_side': true,
            'parts': ['identity', 'future_part'],
            'capacities': [
              {'kind': 'tenant', 'state': 'resting', 'since': '2026-01-05', 'until': null},
            ],
          },
        ],
      });
    await _pump(tester, me, _phone);
    expect(find.text('A place on another server'), findsOneWidget);
    expect(find.text('Test business · Another capacity'), findsOneWidget);
    await _open(tester, 'ws-1');
    expect(_detail(tester), contains('Since Jan 5, 2026'));
    expect(
      _detail(tester),
      contains('A part this version of the app has no name for'),
    );
  });

  for (final (size, width) in [(_phone, '390'), (_desk, '1440')]) {
    testWidgets(
      'at $width: ending the invoice access names what is open, cancels neither, and leaves the rest',
      (tester) async {
        final atelier = _Atelier();
        await atelier.open(tester, size);

        await _act(tester, 'known-business-end-billing-0');
        expect(find.textContaining('1 booked place until'), findsOneWidget);
        expect(find.text('1 open invoice.'), findsOneWidget);
        expect(_key('me-open-stays'), findsOneWidget);
        await _act(tester, 'me-end-billing-cancel');
        expect(atelier.readsInvoices, isTrue, reason: 'cancelling ends nothing');

        await _act(tester, 'known-business-end-billing-0');
        await _act(tester, 'me-end-billing-confirm');
        expect(atelier.readsInvoices, isFalse);
        expect(_detail(tester), contains('From Mar 1, 2026, ended on Sep 9, 2026'));
        expect(_detail(tester), containsAll(['Since Jan 1, 2025', 'Since Jun 1, 2025']));
        expect(_key('known-business-end-billing-0'), findsNothing);
        expect(atelier.me.left, isEmpty);
        expect(atelier.me.visibilityWrites, 0);
        expect(atelier.booked.writes, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'at $width: leaving the membership from the detail asks the question of the spaces list and leaves the rest',
      (tester) async {
        final atelier = _Atelier();
        await atelier.open(tester, size);
        await _act(tester, 'known-business-leave');
        expect(find.text('Leave Atelier?'), findsOneWidget);
        expect(find.textContaining('1 booked place until'), findsOneWidget);
        expect(find.text('1 open invoice.'), findsOneWidget);
        expect(find.textContaining('your teacher\'s record stays with the business'), findsOneWidget);
        await _act(tester, 'me-leave-confirm');
        expect(atelier.me.left, ['ws-1']);
        expect(_detail(tester), contains('From Jan 1, 2025, ended on Sep 9, 2026'));
        expect(_detail(tester), contains('Since Mar 1, 2026'));
        expect(_detail(tester), isNot(contains('Since Jun 1, 2025')));
        expect(atelier.readsInvoices, isTrue);
        expect(atelier.booked.writes, isEmpty);
      },
    );

    testWidgets(
      'at $width: the business is taken out of the chosen places of one part, the others stay',
      (tester) async {
        final atelier = _Atelier();
        final me = atelier.me;
        me.spaceLabels['ws-2'] = 'Loft';
        final both = FieldAudience(VisibilityAudience.chosenSpaces, {me.refOf('ws-1'), me.refOf('ws-2')});
        me.accounts['user-1']!.visibility = MyVisibility.defaults
            .withField(VisibilityField.about, both)
            .withField(VisibilityField.presence, both);
        await atelier.open(tester, size);
        expect(_detail(tester), contains('Profession and bio'));

        await _act(tester, 'known-business-take-out-about');
        expect(find.textContaining('1 booked place until'), findsOneWidget);
        await _act(tester, 'me-take-out-confirm');
        final saved = me.accounts['user-1']!.visibility;
        expect(saved.of(VisibilityField.about).workspaces, {me.refOf('ws-2')});
        expect(saved.of(VisibilityField.about).audience, VisibilityAudience.chosenSpaces);
        expect(saved.of(VisibilityField.presence).workspaces, both.workspaces);
        expect(_key('known-business-take-out-about'), findsNothing);
        expect(_key('known-business-take-out-presence'), findsOneWidget);
        expect(me.left, isEmpty);
        expect(atelier.readsInvoices, isTrue);
      },
    );
  }

  testWidgets('the only chosen place taken out: nobody is left, and the question says so', (tester) async {
    final atelier = _Atelier();
    final me = atelier.me;
    me.accounts['user-1']!.visibility = MyVisibility.defaults.withField(
      VisibilityField.about,
      FieldAudience(VisibilityAudience.chosenSpaces, {me.refOf('ws-1')}),
    );
    await atelier.open(tester, _phone);
    await _act(tester, 'known-business-take-out-about');
    expect(find.textContaining('your choice for this part is “Nobody”'), findsOneWidget);
    await _act(tester, 'me-take-out-confirm');
    expect(me.accounts['user-1']!.visibility.of(VisibilityField.about).audience, VisibilityAudience.nobody);
  });

  testWidgets('an act that fails says so, keeps the capacity, and can be done again', (tester) async {
    final atelier = _Atelier();
    await atelier.open(tester, _phone);
    await _act(tester, 'known-business-end-billing-0');
    atelier.grants.failNext = Exception('no answer');
    await _act(tester, 'me-end-billing-confirm');
    expect(find.text('Could not end the invoice access. Please try again.').hitTestable(), findsOneWidget);
    expect(atelier.readsInvoices, isTrue);
    expect(_detail(tester), contains('Since Mar 1, 2026'));
    await _act(tester, 'known-business-end-billing-0');
    await _act(tester, 'me-end-billing-confirm');
    expect(atelier.readsInvoices, isFalse);
  });

  testWidgets('bookings and invoices that cannot be read are not known, never none', (tester) async {
    final atelier = _Atelier();
    atelier.booked.failing = true;
    atelier.activity.unavailable = true;
    await atelier.open(tester, _phone);
    await _act(tester, 'known-business-leave');
    expect(find.byType(EndQuestion), findsOneWidget);
    expect(find.text('Whether you have booked places there is not known.'), findsOneWidget);
    expect(find.text('Whether invoices are open there is not known.'), findsOneWidget);
    expect(find.textContaining('No booked place'), findsNothing);
    expect(find.textContaining('No open invoice'), findsNothing);
  });

  testWidgets('an owner hands the business over first: no way out is offered', (tester) async {
    final atelier = _Atelier();
    await atelier.open(tester, _phone, owner: true);
    expect(_detail(tester), contains('Owners hand the business over before leaving'));
    expect(_key('known-business-leave'), findsNothing);
    expect(_key('known-business-end-billing-0'), findsOneWidget);
  });

  testWidgets('a request to another installation still on its way is told apart from what ends here', (tester) async {
    final me = _known()
      ..workspaceRefs = const PersonalWorkspaceRefs(
        homeInstallationId: 'home',
        refs: [
          PersonalWorkspaceRef(
            networkId: 'other:ws-7',
            hostedHere: false,
            freshness: RefFreshness.verified,
            status: RefStatus.pending,
          ),
        ],
      );
    await _pump(tester, me, _phone);
    expect(_key('known-businesses-on-the-way'), findsOneWidget);
    await _open(tester, 'ws-1');
    expect(_key('known-business-ends-here'), findsOneWidget);
    expect(_key('known-business-keeps'), findsOneWidget);
  });

  testWidgets('an engagement and a waiting request carry no act and say who ends them', (tester) async {
    final me = _me()
      ..knowingBusinesses = () => const [
        KnowingBusiness(
          workspaceId: 'ws-1',
          name: 'Atelier',
          capacities: [
            BusinessCapacity(BusinessCapacityKind.request, BusinessCapacityState.holds),
            BusinessCapacity(BusinessCapacityKind.practitioner, BusinessCapacityState.holds),
          ],
        ),
      ];
    await _pump(tester, me, _phone);
    await _open(tester, 'ws-1');
    expect(_detail(tester), contains('The business ends this engagement, not you.'));
    expect(_detail(tester), contains('Your request waits for the answer of the business.'));
    expect(_key('known-business-leave'), findsNothing);
  });

  testWidgets('Name and photo says who always sees them, and only that part does', (tester) async {
    await _pump(tester, _me(), _phone);
    expect(
      find.descendant(
        of: _key('visibility-field-identity'),
        matching: find.text(
          'The businesses you belong to always see your name and photo. This choice is for everybody else.',
        ),
      ),
      findsOneWidget,
    );
    expect(_key('me-audience-note-identity'), findsOneWidget);
  });

  testWidgets('my busy times go to chosen businesses of this server or to nobody', (tester) async {
    await _pump(tester, _me(), _phone);
    for (final (audience, offered) in [
      (VisibilityAudience.nobody, findsOneWidget),
      (VisibilityAudience.chosenSpaces, findsOneWidget),
      (VisibilityAudience.mySpaces, findsNothing),
      (VisibilityAudience.signedIn, findsNothing),
    ]) {
      expect(_pill(VisibilityField.busyTimes, audience), offered, reason: audience.wire);
    }
    expect(find.descendant(of: _key('visibility-field-busy_times'), matching: find.textContaining('never “free”')),
        findsOneWidget);
    expect(FieldAudience.crossesInstallations(VisibilityField.busyTimes), isFalse);
    expect(FieldAudience.crossesInstallations(VisibilityField.about), isTrue);
  });
}
