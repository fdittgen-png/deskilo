// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- Me › Who sees me: each audience picked on a part's dial is saved and the public card follows it; each
// viewer of the card sees what the server would show them; a change made meanwhile on another device shows the
// existing conflict notice and writes nothing. At 390 and 1440, light and dark, text at 1.0 and 1.3. Every fake is set
// here.
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/features/me/domain/business_capacities.dart';
import 'package:deskilo/features/me/domain/visibility.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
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
}) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    me: me,
    size: size,
    connectedSources: connected,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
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
            'parts': ['identity', 'busy_times'],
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
}
