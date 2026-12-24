// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one yes to a kind writes, box by box: the whole proposal untouched, what falls and what is brought along, and the
// function that asks a question of its own.
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_kind_choice.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

/// The kinds with the profiles the server gives them.
final _kinds = [
  for (final (i, e) in businessKindProfiles.entries.indexed) BusinessKind(code: e.key, sortOrder: i, profile: e.value),
];

/// A coworking space that is about to become [kind].
Future<BusinessKindChoice> _choice(
  String kind, {
  Map<String, bool> flags = const {},
  bool Function(WorkspaceFeature)? asks,
}) async {
  final workspace = (await FakeWorkspaceRepository.withWorkspace(featureFlags: flags).fetchMyWorkspaces()).single;
  return BusinessKindChoice(
    _kinds,
    workspace,
    kind: 'coworking',
    more: const [],
    shopType: 'other',
    needsConsent: asks ?? (_) => false,
  )..choose(kind);
}

/// What works once the switches of [choice] are written.
Set<WorkspaceFeature> _after(BusinessKindChoice choice) {
  final byKey = WorkspaceFeature.values.asNameMap();
  final next = {...choice.raw};
  for (final e in choice.flags.entries) {
    e.value ? next.add(byKey[e.key]!) : next.remove(byKey[e.key]);
  }
  return effectiveFeatures(next, country: choice.workspace.countryCode);
}

void main() {
  test('with every box ticked, the yes writes the proposal itself', () async {
    for (final kind in businessKindProfiles.keys) {
      final choice = await _choice(kind);
      expect(choice.flags, choice.proposal.flags, reason: kind);
    }
  });

  test('every box alone: what works afterwards is what the boxes say', () async {
    final all = await _choice('shop');
    for (final f in [...all.comesOn, ...all.goesOff]) {
      final choice = await _choice('shop');
      choice.comesOn.contains(f) ? choice.toggleComing(f) : choice.toggleGoing(f);
      final after = _after(choice);
      expect([for (final g in choice.comesOn) if (after.contains(g) != choice.comes(g)) g], isEmpty, reason: 'on, without ${f.name}');
      expect([for (final g in choice.goesOff) if (after.contains(g) == choice.goes(g)) g], isEmpty, reason: 'off, without ${f.name}');
    }
  });

  test('a function that stays keeps what it needs, and the others still go', () async {
    final choice = await _choice('shop');
    final child = choice.goesOff.firstWhere((f) => requirementChain(f).contains(WorkspaceFeature.placeBooking));
    choice.toggleGoing(child);
    expect(choice.goes(WorkspaceFeature.placeBooking), isFalse);
    expect(choice.effect!.others, contains(WorkspaceFeature.placeBooking));
    expect(_after(choice), containsAll([child, WorkspaceFeature.placeBooking]));
    expect(choice.goesOff.where(choice.goes), isNotEmpty);
  });

  test('a function that asks a question of its own is not part of the one yes, nor is what needs it', () async {
    final choice = await _choice('shop', asks: (f) => f == WorkspaceFeature.stockManagement);
    expect(choice.asksFirst, containsAll([WorkspaceFeature.stockManagement, WorkspaceFeature.stockLots]));
    expect(choice.comesOn, isNot(contains(WorkspaceFeature.stockManagement)));
    expect(_after(choice), isNot(contains(WorkspaceFeature.stockManagement)));
    choice.toggleComing(WorkspaceFeature.stockManagement);
    expect(_after(choice), contains(WorkspaceFeature.stockManagement));
    expect(_after(choice), isNot(contains(WorkspaceFeature.stockLots)));
  });

  test('a type of shop is sent only when it moved, and only by a shop', () async {
    final choice = await _choice('shop');
    expect(choice.newShopType, isNull);
    choice.shopType = 'wholesale';
    expect(choice.newShopType, 'wholesale');
    choice.choose('studio');
    expect(choice.newShopType, isNull);
  });
}
