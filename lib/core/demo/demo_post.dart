// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person of the Demo is in one of its businesses. The same person owns one business, keeps the books of another and
// is a customer of a third, so whoever the visitor looks through is named after the business that is open, never after the
// one the Demo starts in.
import 'demo_persona.dart';

/// What somebody is in a business, the most able first.
enum DemoPost { owner, admin, member, kiosk }

/// How a persona is called while a business is open: what they are there, or, where they have nothing to do with it, what
/// they are in the business [at] that opens instead.
typedef DemoViewpoint = ({DemoPost post, String? at});

/// What each persona is in the business the Demo starts in.
DemoPost demoFirstPost(DemoPersona persona) => switch (persona) {
  DemoPersona.owner => DemoPost.owner,
  DemoPersona.admin => DemoPost.admin,
  DemoPersona.member => DemoPost.member,
  DemoPersona.kiosk => DemoPost.kiosk,
};
