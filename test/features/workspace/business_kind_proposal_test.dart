// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3550 — a kind's profile becomes a proposal: what switches on, what
// switches off (with the subtree a parent takes), and the flags to write.
import 'package:deskilo/features/workspace/domain/business_kind_proposal.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a new workspace stores: every unchosen flag at its default.
Set<WorkspaceFeature> get _fresh => resolveEnabledFeatures(const {});

void main() {
  test('coworking proposes nothing: its profile is today\'s defaults', () {
    final p = proposalFor(profile: const {}, raw: _fresh);
    expect(p.isEmpty, isTrue);
    expect(p.flags, isEmpty);
  });

  test('a kind without places switches the places off with their subtree', () {
    final raw = {
      ..._fresh,
      WorkspaceFeature.kioskMode,
      WorkspaceFeature.nfcBadges,
    };
    final p = proposalFor(profile: const {'placeBooking': false}, raw: raw);
    expect(p.switchesOff, contains(WorkspaceFeature.placeBooking));
    // The dependants go with their parent, and are listed so nothing
    // disappears unannounced; the wall tablet is not one of them, since it
    // also checks people in to sessions.
    expect(p.switchesOff, contains(WorkspaceFeature.planDecor));
    expect(
      p.switchesOff,
      isNot(
        anyOf(
          contains(WorkspaceFeature.kioskMode),
          contains(WorkspaceFeature.nfcBadges),
        ),
      ),
    );
    expect(p.switchesOn, isEmpty);
    // Only the profile's own key is written: the children keep their
    // stored choice and come back with their parent.
    expect(p.flags, {'placeBooking': false});
  });

  test('switching a child on brings the parents it needs', () {
    final raw = _fresh.difference({
      WorkspaceFeature.moneyTab,
      WorkspaceFeature.invoicing,
    });
    final p = proposalFor(profile: const {'invoicing': true}, raw: raw);
    expect(p.flags, {'invoicing': true, 'moneyTab': true});
    expect(
      p.switchesOn,
      containsAll([WorkspaceFeature.moneyTab, WorkspaceFeature.invoicing]),
    );
  });

  test('a profile that matches the workspace proposes nothing', () {
    final p = proposalFor(profile: const {'placeBooking': true}, raw: _fresh);
    expect(p.isEmpty, isTrue);
  });

  test('#3730 — an unknown key is never written, and the proposal is not '
      'applicable', () {
    final p = proposalFor(profile: const {'noSuchFlag': true}, raw: _fresh);
    expect(p.flags, isEmpty);
    expect(p.unknownKeys, ['noSuchFlag']);
    expect(p.applicable, isFalse);
    expect(p.isEmpty, isFalse);
  });

  // #4619 — what the kinds propose, and the way back
  const studio = {'placeBooking': false, 'moneyTab': true, 'services': true, 'invoicing': true};
  const coworking = {'placeBooking': true};
  Set<WorkspaceFeature> apply(Set<WorkspaceFeature> raw, Map<String, bool> flags) => {
    for (final f in raw)
      if (flags[f.dbKey] != false) f,
    for (final e in flags.entries)
      if (e.value) WorkspaceFeature.values.byName(e.key),
  };

  test('#4619 coworking, a studio, coworking again: the places come back as they were', () {
    final before = effectiveFeatures(_fresh);
    expect(before, contains(WorkspaceFeature.placeBooking));
    final asStudio = apply(_fresh, proposalFor(profile: studio, raw: _fresh).flags);
    expect(effectiveFeatures(asStudio), isNot(contains(WorkspaceFeature.placeBooking)));
    final back = proposalFor(profile: coworking, raw: asStudio);
    expect(back.switchesOn, contains(WorkspaceFeature.placeBooking), reason: 'switching back proposes the places');
    final after = effectiveFeatures(apply(asStudio, back.flags));
    for (final f in before) {
      expect(after, contains(f), reason: '${f.name} is effective again');
    }
  });

  test('#4619 a feature kept is never written off', () {
    final p = proposalFor(profile: studio, raw: _fresh, kept: {WorkspaceFeature.placeBooking});
    expect(p.flags.containsKey('placeBooking'), isFalse);
    expect(p.switchesOff, isNot(contains(WorkspaceFeature.placeBooking)));
  });

  test('#4619 a further kind that needs a feature keeps it on: the kinds\' on-requests are joined', () {
    final joined = combinedProfile(studio, [coworking]);
    expect(joined['placeBooking'], isTrue);
    expect(joined['invoicing'], isTrue);
    expect(combinedProfile(coworking, [studio])['placeBooking'], isTrue, reason: 'a further kind\'s off changes nothing');
  });

  group('a till is proposed where the country has one', () {
    const till = [WorkspaceFeature.counterReceipts, WorkspaceFeature.counterTillSessions];
    const shop = {'placeBooking': false, 'invoicing': true, 'standaloneInvoicing': true, 'counterReceipts': true, 'counterTillSessions': true};

    test('in Portugal it is named as not available, and neither shown as switched on nor written', () {
      final p = proposalFor(profile: shop, raw: _fresh, country: 'PT');
      expect(p.notInCountry, till);
      expect(p.switchesOn, isNot(anyOf(contains(till.first), contains(till.last))));
      expect(p.flags.keys, isNot(anyOf(contains('counterReceipts'), contains('counterTillSessions'))));
      expect(p.flags['standaloneInvoicing'], isTrue, reason: 'only the till is left out');
      expect(p.applicable, isTrue, reason: 'the rest can be confirmed');
    });

    test('in France, and where the country is not known, it is switched on', () {
      for (final country in ['FR', 'fr ', '', null]) {
        final p = proposalFor(profile: shop, raw: _fresh, country: country);
        expect(p.notInCountry, isEmpty, reason: '$country');
        expect(p.switchesOn, containsAll(till), reason: '$country');
        expect(p.flags['counterTillSessions'], isTrue, reason: '$country');
      }
    });

    test('a kind that switches the till off is written in every country', () {
      final p = proposalFor(profile: const {'counterReceipts': false}, raw: {..._fresh, ...till}, country: 'PT');
      expect(p.notInCountry, isEmpty);
      expect(p.flags['counterReceipts'], isFalse);
    });
  });
}
