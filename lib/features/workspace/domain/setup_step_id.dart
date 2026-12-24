// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the setup guide's step ids as named values, for the screens that
// pick a step's page. [setupSteps] stays the one catalogue; a test ties this
// list to it. Pure Dart, like the catalogue.

/// One step of the setup guide, by its stable id; an id this app does not
/// know (a newer server's step) is [unknown].
enum SetupStepId {
  basics('basics'),
  hours('hours'),
  places('places'),
  memberRights('member_rights'),
  invite('invite'),
  pricing('pricing'),
  services('services'),
  paymentMethods('payment_methods'),
  onlinePayments('online_payments'),
  approvals('approvals'),
  newMembers('new_members'),
  notifications('notifications'),
  limits('limits'),
  kiosk('kiosk'),
  purchases('purchases'),
  lease('lease'),
  assets('assets'),
  look('look'),
  publicPage('public_page'),
  legalIdentity('legal_identity'),
  vat('vat'),
  numbering('numbering'),
  documents('documents'),
  einvoicing('einvoicing'),
  accounting('accounting'),
  reminders('reminders'),
  firstBooking('first_booking'),
  recovery('recovery'),
  assistant('assistant'),
  // #3641 — the sessions a business gives
  sessionServices('session_services'),
  sessionPractitioners('session_practitioners'),
  sessionRooms('session_rooms'),
  sessionTimetable('session_timetable'),
  sessionPasses('session_passes'),
  sessionRules('session_rules'),
  // #4690 — one person in several roles, one space in several uses
  sharedRoles('shared_roles'),
  sharedRoom('shared_room'),
  spaceRental('space_rental'),
  // #4182 — the client records
  clientRecords('client_records'),
  // the rights over pay and the employment of each person
  employees('employees'),

  /// A step this app does not know.
  unknown('');

  const SetupStepId(this.wire);

  /// The id the app, the server, the MCP and the help share.
  final String wire;

  /// [raw] as this app reads it; anything else is [unknown].
  static SetupStepId fromWire(String? raw) {
    for (final s in values) {
      if (s != unknown && s.wire == raw) return s;
    }
    return unknown;
  }
}
