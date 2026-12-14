// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3641 -- the Demo studio is configured through its kind: a studio, a practice and a salon propose what the server's
// profile gives them (no places, the sessions and the passes that pay for them), Studio Brighton is made with the studio's
// proposal, and choosing the studio kind again proposes nothing more.
import 'package:deskilo/core/demo/data/business_kind_repository.dart';
import 'package:deskilo/core/demo/seed/demo_studio_seed.dart';
import 'package:deskilo/features/workspace/domain/business_kind_proposal.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sessionKinds = [KnownBusinessKind.studio, KnownBusinessKind.practice, KnownBusinessKind.salon];

  test('a studio, a practice and a salon propose the sessions and their passes, and no places', () {
    for (final kind in sessionKinds) {
      final profile = demoKindProfile(kind.code);
      expect(profile[WorkspaceFeature.sessions.dbKey], isTrue, reason: kind.code);
      expect(profile[WorkspaceFeature.sessionPasses.dbKey], isTrue, reason: kind.code);
      expect(profile[WorkspaceFeature.placeBooking.dbKey], isFalse, reason: kind.code);
    }
  });

  test('a kind without sessions proposes none', () {
    for (final kind in [KnownBusinessKind.coworking, KnownBusinessKind.freelancer, KnownBusinessKind.shop]) {
      expect(demoKindProfile(kind.code)[WorkspaceFeature.sessions.dbKey], isNot(isTrue), reason: kind.code);
    }
  });

  test('Studio Brighton holds what its kind proposes, and the studio kind proposes nothing more', () {
    final studio = demoStudioSpace();
    final effective = effectiveFeatures(resolveEnabledFeatures(studio.featureFlags), country: studio.countryCode);
    expect(effective, containsAll([WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses]));
    expect(effective, isNot(contains(WorkspaceFeature.placeBooking)));
    final again = proposalFor(
      profile: demoKindProfile(KnownBusinessKind.studio.code),
      raw: resolveEnabledFeatures(studio.featureFlags),
      country: studio.countryCode,
    );
    expect(again.applicable, isTrue);
    expect(again.isEmpty, isTrue, reason: 'on ${again.switchesOn}, off ${again.switchesOff}');
  });
}
