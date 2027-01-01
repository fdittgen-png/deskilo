// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switches of the Features screen as an owner looks through them, at the
// desk and on a phone: a typed word finds a function by the start of a word and
// by its name first, a new studio has changed nothing, and a function without a
// page of its own (guest visits) is listed only as long as it is stored on, so
// it can be switched off.
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/business_start_plan.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/feature_tile.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _guests = WorkspaceFeature.guestParticipation;

final _en = AppLocalizationsEn();

const _desk = Size(1440, 900), _phone = Size(390, 844);

/// The kinds as the server lists them.
final _kinds = [
  for (final (i, e) in businessKindProfiles.entries.indexed) BusinessKind(code: e.key, sortOrder: i, profile: e.value),
];

/// The [switches] (or the overview) of a business that stores [flags], at [size]; a [kind] is one it said itself. Returns
/// the business the page writes to.
Future<FakeWorkspaceRepository> _pump(
  WidgetTester tester, {
  Size size = _desk,
  Map<String, bool> flags = const {},
  KnownBusinessKind? kind,
  bool switches = true,
}) async {
  final business = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  SharedPreferences.setMockInitialValues({});
  await pumpApp(
    tester,
    const FeaturesScreen(),
    size: size,
    overrides: [
      ...standardTestOverrides(workspace: business),
      if (kind != null) ...[
        businessKindsProvider.overrideWith((ref) => _kinds),
        saidBusinessKindsProvider.overrideWith((ref) => {kind}),
        businessProfileProvider.overrideWith((ref) => BusinessProfile(kind: kind.code)),
      ],
    ],
  );
  await tester.pumpAndSettle();
  // the desk opens on the table, a phone on the overview: the view asked for is chosen either way
  await tester.tap(find.byKey(ValueKey('features-view-${switches ? 'switches' : 'processes'}')));
  await tester.pumpAndSettle();
  return business;
}

/// The functions of the table's rows, from the top.
List<String> _rows(WidgetTester tester) {
  final rows = find.byWidgetPredicate(
    (w) => switch (w.key) {
      ValueKey<String>(:final value) => value.startsWith('records-row-'),
      _ => false,
    },
  );
  final placed = [
    for (final e in rows.evaluate())
      ((e.widget.key! as ValueKey<String>).value.substring('records-row-'.length), tester.getTopLeft(find.byWidget(e.widget)).dy),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final (name, _) in placed) name];
}

void main() {
  testWidgets('"VAT" at the desk lists the VAT functions first', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(EditableText), 'VAT');
    await tester.pumpAndSettle();
    final rows = _rows(tester);
    expect(rows.length, greaterThan(2));
    expect(rows.map((f) => f.toLowerCase()), everyElement(contains('vat')), reason: 'those named after VAT fill the top');
  });

  testWidgets('"invoice" on a phone lists the functions of that name first, wherever they show up', (tester) async {
    await _pump(tester, size: const Size(390, 6000));
    await tester.enterText(find.byType(EditableText), 'invoice');
    await tester.pumpAndSettle();
    final names = [for (final t in tester.widgetList<FeatureTile>(find.byType(FeatureTile))) t.name];
    final named = matches(RegExp(r'\binvoice', caseSensitive: false));
    final byName = names.where((n) => named.matches(n, {})).length;
    expect(byName, allOf(greaterThan(1), lessThan(names.length)));
    expect(names.take(byName), everyElement(named));
  });

  testWidgets('a new studio has changed nothing, at the desk and on a phone', (tester) async {
    final flags = {
      ...defaultFeatureFlagsForNewWorkspace(),
      ...planBusinessStart(
        const BusinessStartDraft(kind: KnownBusinessKind.studio),
        place: (country: 'DE', hasVat: true),
        kinds: _kinds,
        rates: const [],
      ).start.flags,
    };
    await _pump(tester, flags: flags, kind: KnownBusinessKind.studio);
    // the table offers no filter that has nothing behind it; the next test sees it with one
    expect(find.byKey(const ValueKey('records-filter')), findsOneWidget);
    expect(find.textContaining('Changed'), findsNothing);

    await _pump(tester, flags: flags, kind: KnownBusinessKind.studio, size: _phone);
    // the list writes the number only when there is one
    expect(find.descendant(of: find.byKey(const ValueKey('features-filter-changed')), matching: find.text('Changed')), findsOneWidget);
  });

  testWidgets('one switch moved in a studio is one', (tester) async {
    final flags = {
      ...defaultFeatureFlagsForNewWorkspace(),
      ...planBusinessStart(
        const BusinessStartDraft(kind: KnownBusinessKind.studio),
        place: (country: 'DE', hasVat: true),
        kinds: _kinds,
        rates: const [],
      ).start.flags,
    };
    final wasOn = flags[WorkspaceFeature.unitsOfMeasure.dbKey] ?? false;
    await _pump(tester, flags: {...flags, WorkspaceFeature.unitsOfMeasure.dbKey: !wasOn}, kind: KnownBusinessKind.studio);
    expect(find.text('Changed 1'), findsOneWidget);
  });

  for (final (width, size) in [('at the desk', _desk), ('on a phone', _phone)]) {
    testWidgets('guest visits are not among the switches of a business that has them off, $width', (tester) async {
      await _pump(tester, size: size);
      await tester.enterText(find.byType(EditableText), 'guest visits');
      await tester.pumpAndSettle();
      expect(find.text(_en.featureGuestParticipationTitle), findsNothing);
    });

    testWidgets('guest visits stored on are found, switched off, and then gone, $width', (tester) async {
      final business = await _pump(tester, size: size, flags: {_guests.dbKey: true});
      await tester.enterText(find.byType(EditableText), 'guest visits');
      await tester.pumpAndSettle();
      final title = find.text(_en.featureGuestParticipationTitle);
      expect(title, findsOneWidget);
      final row = size == _desk
          ? find.byKey(ValueKey('features-table-switch-${_guests.name}'))
          : find.ancestor(of: title, matching: find.byType(SwitchListTile));
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(business.flagWrites.single, {_guests.dbKey: false});
      expect(find.text(_en.featureGuestParticipationTitle), findsNothing);
    });
  }

  testWidgets('the overview shows and finds guest visits under the people only while they are stored on', (tester) async {
    for (final on in [true, false]) {
      await _pump(tester, flags: {_guests.dbKey: on}, switches: false, size: const Size(1440, 5000));
      await tester.tap(find.byKey(const ValueKey('process-header-workspaceAccess')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('process-feature-${_guests.name}')), on ? findsOneWidget : findsNothing);
      await tester.enterText(find.byType(EditableText), 'guest visits');
      await tester.pumpAndSettle();
      final hits = find.byWidgetPredicate(
        (w) => switch (w.key) {
          ValueKey<String>(:final value) => value.startsWith('process-overview-hit-tile-') && value.contains(_guests.name),
          _ => false,
        },
      );
      expect(hits, on ? findsOneWidget : findsNothing, reason: 'the search of the overview');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
