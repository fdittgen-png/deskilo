// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who can look at which business of the Demo. A link that names a business opens it: as the person it names where they
// belong to it, else as the one who does the most there. So no link ends on another page without a word, whichever
// person stands in it.
import 'data/demo_workspace_domain.dart' show Member;
import 'data/workspace_repository.dart';
import 'demo_fixture.dart';
import 'demo_persona.dart';
import 'demo_post.dart';
import 'demo_space_ids.dart';

extension DemoViewpoints on DemoFixture {
  /// What [persona] is in the business [workspaceId]; null where they do not belong to it. It builds no business.
  DemoPost? postOf(DemoPersona persona, String workspaceId) {
    final member = workspaceId == demoFirstSpaceId
        ? workspaces.memberOf(persona.memberId)
        : listings
              .where((l) => l.id == workspaceId)
              .firstOrNull
              ?.memberOf(persona.memberId);
    return switch (member) {
      null => null,
      Member(isKiosk: true) => DemoPost.kiosk,
      Member(isOwner: true) => DemoPost.owner,
      Member(isAdmin: true) => DemoPost.admin,
      _ => DemoPost.member,
    };
  }

  /// Who opens the business [workspaceId] for a link that names [asked].
  DemoPersona whoOpens(String workspaceId, DemoPersona asked) {
    if (postOf(asked, workspaceId) != null) return asked;
    for (final post in DemoPost.values) {
      for (final persona in DemoPersona.values) {
        if (postOf(persona, workspaceId) == post) return persona;
      }
    }
    return asked;
  }

  /// How [persona] is called while the business [workspaceId] is open.
  DemoViewpoint viewpointOf(DemoPersona persona, String? workspaceId) =>
      switch (postOf(persona, workspaceId ?? demoFirstSpaceId)) {
        final post? => (post: post, at: null),
        null => (
          post: demoFirstPost(persona),
          at: workspaces.target(demoFirstSpaceId)?.name,
        ),
      };
}
