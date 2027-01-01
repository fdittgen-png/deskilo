// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4952 -- the examples a visitor can start the Demo with, one per kind of
// business and task: who they look through, in which space, on which screen.
// Each is an ordinary [DemoLink], so the chooser, a shared link and the tests
// read one registry, and every screen is one the link allows already.
import 'demo_link.dart';
import 'demo_persona.dart';
import 'demo_space_ids.dart';

enum DemoExample {
  /// A member of the coworking space books a desk.
  coworking(
    DemoLink(
      persona: DemoPersona.member,
      workspaceId: demoFirstSpaceId,
      to: '/reserve',
    ),
  ),

  /// The grocery shop's stock, for its owner: the person who is a member of the coworking space.
  shop(
    DemoLink(
      persona: DemoPersona.member,
      workspaceId: demoShopSpaceId,
      to: '/stock',
    ),
  ),

  /// The studio owner's class timetable.
  studio(
    DemoLink(
      persona: DemoPersona.owner,
      workspaceId: demoStudioSpaceId,
      to: '/sessions/timetable',
    ),
  ),

  /// The sales of a practitioner who hires a room of that studio, for the keeper of his books.
  pilates(
    DemoLink(
      persona: DemoPersona.member,
      workspaceId: demoPilatesSpaceId,
      to: '/invoices',
    ),
  ),

  /// The practice owner's calendar of appointments.
  practice(
    DemoLink(
      persona: DemoPersona.owner,
      workspaceId: demoPracticeSpaceId,
      to: '/calendar',
    ),
  ),

  /// The consultancy's overview, for the same person, who owns it too.
  consultancy(
    DemoLink(
      persona: DemoPersona.member,
      workspaceId: demoFreelancerSpaceId,
      to: '/workspace-overview',
    ),
  ),

  /// A member's own home across the businesses they belong to.
  personal(
    DemoLink(
      persona: DemoPersona.member,
      workspaceId: demoFirstSpaceId,
      to: '/me',
    ),
  );

  const DemoExample(this.link);

  /// Where this example starts.
  final DemoLink link;
}
