// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's sources of the workspace workbook, kept apart from `workspace_export_sources.dart` so neither file
// outgrows its length budget. [workspaceExportSources] spreads them in place: the order is unchanged.
import 'workspace_export_sources.dart';

/// The rooms, practitioners, classes and bookings of a studio, what pays for them, and its timetable.
const List<ExportSource> workspaceSessionExportSources = [
  // #3630 -- the studio's session model: rooms, practitioners with their services and hours, courses, sessions, enrolments, bookings
  ExportSource.everyColumn('session_rooms'), ExportSource.everyColumn('session_room_kinds'), ExportSource.everyColumn('session_practitioners'),
  ExportSource.everyColumn('session_practitioner_services'), ExportSource.everyColumn('session_practitioner_hours'), ExportSource.everyColumn('session_practitioner_engagements'), ExportSource.everyColumn('session_practitioner_engagement_members'), ExportSource.everyColumn('session_practitioner_engagement_suppliers'), ExportSource.everyColumn('session_practitioner_engagement_services'), // #4352
  ExportSource.everyColumn('session_practitioner_engagement_rooms'), ExportSource.everyColumn('session_practitioner_engagement_hours'),
  // the rooms and the teachers of an activity, a category of services
  ExportSource.everyColumn('service_category_rooms'), ExportSource.everyColumn('service_category_practitioners'),
  ExportSource.everyColumn('session_practitioner_travel'),
  ExportSource.everyColumn('session_course_series'), ExportSource.everyColumn('sessions'),
  ExportSource.everyColumn('session_enrolments'), ExportSource.everyColumn('session_bookings'),
  // #4997 -- whether the business publishes its classes, and which classes it lists in the class directory
  ExportSource.everyColumn('class_public_workspaces'), ExportSource.everyColumn('class_listings'),
  // #3632 — the rules a booking was made under, its requests and what each person was told.
  ExportSource.everyColumn('session_rule_versions'), ExportSource.everyColumn('session_requests'), ExportSource.everyColumn('session_notes'), ExportSource.everyColumn('session_join_requests'), // #5253; the requests to join a class
  ExportSource.everyColumn('session_room_reservations'), // the rooms practitioners reserved, and the blocked ones
  // what a room hired for own work costs, what is owed for it, and whom each practitioner is invoiced as
  ExportSource.everyColumn('session_room_hires'), ExportSource.everyColumn('session_room_hire_charges'), ExportSource.everyColumn('session_practitioner_billing_customers'),
  ExportSource.everyColumn('session_notices'), ExportSource.everyColumn('session_notice_choices'), ExportSource.everyColumn('session_notice_deliveries'), ExportSource.everyColumn('session_notice_attempts'), // #3639 the choices and deliveries
  // #3633 — what pays for a session: the products, what each person holds, its uses and its freezes.
  ExportSource.everyColumn('session_entitlement_products'), ExportSource.everyColumn('session_entitlements'),
  ExportSource.everyColumn('session_entitlement_uses'), ExportSource.everyColumn('session_entitlement_freezes'),
  ExportSource.everyColumn('session_subscriptions'), ExportSource.everyColumn('session_subscription_periods'), ExportSource.everyColumn('session_place_purchases'),
  ExportSource.everyColumn('session_withdrawal_notices'),
  ExportSource.everyColumn('session_withdrawal_steps'),
  ExportSource.everyColumn('session_subscription_changes'), ExportSource.everyColumn('session_deposits'), // #3637
  // #3631 -- the timetable: its entries, their exceptions, and how many weeks ahead it makes the sessions
  ExportSource.everyColumn('session_timetable_entries'), ExportSource.everyColumn('session_timetable_exceptions'),
  ExportSource.everyColumn('session_settings'),
  // who leads each entry and each session, teachers and organisers in their order
  ExportSource.everyColumn('session_entry_leaders'), ExportSource.everyColumn('session_leaders'),
  // what freelance teachers earn, the statements confirmed for a period and the session or change each line is for
  ExportSource.everyColumn('session_fee_rules'), ExportSource.everyColumn('session_fee_statements'),
  ExportSource.everyColumn('session_fee_lines'),
];
