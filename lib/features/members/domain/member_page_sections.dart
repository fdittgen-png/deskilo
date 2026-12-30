// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 / #2603 -- which of the member page's gated sections a viewer sees,
// as a decision on facts instead of conditions inside the page's build. The
// page maps each section to its widget; the table test pins who sees what.
//
// Pure Dart.
library;

/// A section of the member page that only some viewers see.
enum MemberPageSection {
  /// The roles card (#2085).
  roles,

  /// The member's payment terms.
  paymentTerms,

  /// Since when and on what terms the member is employed.
  employment,

  /// The member's time away, asked for and ended by whoever manages the members.
  absences,
}

/// What the page's decisions read: the member, the viewer's standing and
/// the workspace's features.
class MemberPageFacts {
  const MemberPageFacts({
    required this.isSelf,
    required this.memberActive,
    this.memberIsKiosk = false,
    this.memberIsCustomer = false,
    this.canAdmin = false,
    this.canGiveRoles = false,
    this.rolesOn = false,
    this.paymentTermsOn = false,
    this.seesEmployment = false,
    this.managesAbsences = false,
  });

  /// The page is the viewer's own.
  final bool isSelf;

  final bool memberActive;
  final bool memberIsKiosk;

  /// The person is only a customer: no roles, no employment and no absences of a member.
  final bool memberIsCustomer;


  /// The viewer administers the workspace.
  final bool canAdmin;

  /// The viewer holds manageRoles.
  final bool canGiveRoles;

  final bool rolesOn;
  final bool paymentTermsOn;

  /// The viewer reads at least a part of the member's employment.
  final bool seesEmployment;

  /// The business keeps absences and the viewer holds manageMembers.
  final bool managesAbsences;

  /// Whether the member's absences stand on the page: one's own are in Me, and the server takes them for active members.
  bool get offersAbsences => managesAbsences && !isSelf && !memberIsKiosk && memberActive;

  /// Whether the employment stands on the page.
  bool get offersEmployment => seesEmployment && !memberIsKiosk && !memberIsCustomer;
}

/// The gated sections [f]'s viewer sees.
Set<MemberPageSection> memberPageSections(MemberPageFacts f) => {
  if (f.rolesOn &&
      !f.memberIsKiosk &&
      !f.memberIsCustomer &&
      (f.isSelf || f.canAdmin || f.canGiveRoles))
    MemberPageSection.roles,
  if (f.paymentTermsOn && (f.isSelf || f.canAdmin))
    MemberPageSection.paymentTerms,
  if (f.offersEmployment) MemberPageSection.employment,
  if (f.offersAbsences) MemberPageSection.absences,
};
