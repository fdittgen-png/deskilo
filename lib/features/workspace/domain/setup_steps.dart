// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2867 (ADR 0047 §1, §4, §5) — the setup guide's step catalogue: the one
// canonical definition the app, the MCP and the help read. `tool/build_setup_steps.dart` writes it to
// `contracts/setup/steps.json` and to the server's
// `setup_step_catalogue()`; `workspace_setup_status` computes each step's
// state from its evidence. Pure Dart: the CLI imports it.
import 'dart:convert';

import 'workspace_feature.dart';

/// The guide's groups, in the order an owner meets them.
enum SetupGroup { open, run, grow, launch }

/// The outcome a step serves (ADR 0047 §4): never "configuration saved".
enum SetupMilestone { bookable, money, invoice, live }

/// Who can act on a step.
enum SetupActor { owner, operator }

/// One step of the guide.
class SetupStep {
  const SetupStep(
    this.id, {
    required this.group,
    required this.milestone,
    required this.route,
    required this.evidence,
    this.feature,
    this.alsoNeeds,
    this.required = true,
    this.dependsOn = const [],
    this.actor = SetupActor.owner,
    this.estimateMinutes = 5,
    this.holdsSecret = false,
  });

  /// Stable id, shared by the app, the server, the MCP and the help.
  final String id;
  final SetupGroup group;
  final SetupMilestone milestone;

  /// The workspace screen where it is done.
  final String route;

  /// The server detector that proves it (`workspace_setup_status`), or
  /// `manual` for a step the server cannot verify: only those may be
  /// marked done by the owner (ADR 0047 §5).
  final String evidence;

  /// The feature without which the step does not apply; null for always.
  final WorkspaceFeature? feature;

  /// #4223 — a second feature the step needs: it applies only when both are
  /// effective. Null for none. "Prices and plans" prices presence, so it
  /// needs the places as well as billing.
  final WorkspaceFeature? alsoNeeds;

  /// Whether its milestone waits for it.
  final bool required;
  final List<String> dependsOn;
  final SetupActor actor;
  final int estimateMinutes;

  /// Whether the step takes a credential (a payment provider's or the
  /// e-invoicing platform's keys). Such a step is entered in the app by
  /// the person themselves: an assistant never asks for it, and the server
  /// refuses to act on it for one.
  final bool holdsSecret;

  Map<String, Object?> toJson() => {
    'id': id,
    'group': group.name,
    'milestone': milestone.name,
    'route': route,
    'evidence': evidence,
    'feature': feature?.dbKey,
    if (alsoNeeds != null) 'also_needs': alsoNeeds!.dbKey,
    'required': required,
    'depends_on': dependsOn,
    'actor': actor.name,
    'estimate_minutes': estimateMinutes,
    'secret': holdsSecret,
  };
}

/// The catalogue, in guide order.
const List<SetupStep> setupSteps = [
  // ── Open: a member can book ─────────────────────────────────────────
  SetupStep(
    'basics',
    group: SetupGroup.open,
    milestone: SetupMilestone.bookable,
    route: '/setup/step/basics',
    evidence: 'basics',
    estimateMinutes: 3,
  ),
  SetupStep(
    'hours',
    group: SetupGroup.open,
    milestone: SetupMilestone.bookable,
    route: '/setup/step/hours',
    evidence: 'hours',
    dependsOn: ['basics'],
  ),
  SetupStep(
    'places',
    // #3550 — a business without places has none to set up.
    feature: WorkspaceFeature.placeBooking,
    group: SetupGroup.open,
    milestone: SetupMilestone.bookable,
    route: '/setup/step/places',
    evidence: 'places',
    dependsOn: ['basics'],
    estimateMinutes: 10,
  ),
  SetupStep(
    'member_rights',
    group: SetupGroup.open,
    milestone: SetupMilestone.bookable,
    route: '/setup/step/member_rights',
    evidence: 'member_rights',
    estimateMinutes: 1,
  ),
  SetupStep(
    'invite',
    group: SetupGroup.open,
    milestone: SetupMilestone.bookable,
    route: '/setup/step/invite',
    evidence: 'invite',
    required: false,
    dependsOn: ['member_rights'],
    estimateMinutes: 3,
  ),
  // ── Run: money and operations ───────────────────────────────────────
  SetupStep(
    'pricing',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/pricing',
    evidence: 'pricing',
    feature: WorkspaceFeature.moneyTab,
    alsoNeeds: WorkspaceFeature.placeBooking,
    estimateMinutes: 10,
  ),
  SetupStep(
    'services',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/services',
    evidence: 'services',
    feature: WorkspaceFeature.services,
    required: false,
  ),
  // #3641 (studio S12) — a business that gives sessions sets them up: its services offered as classes or
  // appointments, who gives them and when, where, the weekly timetable, then the passes and the rules.
  SetupStep(
    'session_services',
    feature: WorkspaceFeature.sessions,
    group: SetupGroup.run,
    milestone: SetupMilestone.bookable,
    route: '/services',
    evidence: 'session_services',
    dependsOn: ['basics'],
  ),
  SetupStep(
    'session_practitioners',
    feature: WorkspaceFeature.sessions,
    group: SetupGroup.run,
    milestone: SetupMilestone.bookable,
    route: '/sessions/practitioners',
    evidence: 'session_practitioners',
    dependsOn: ['session_services'],
  ),
  SetupStep(
    'session_rooms',
    feature: WorkspaceFeature.sessions,
    group: SetupGroup.run,
    milestone: SetupMilestone.bookable,
    route: '/sessions/rooms',
    evidence: 'session_rooms',
    // an online service needs no room
    required: false,
    estimateMinutes: 3,
  ),
  SetupStep(
    'session_timetable',
    feature: WorkspaceFeature.sessions,
    group: SetupGroup.run,
    milestone: SetupMilestone.bookable,
    route: '/sessions/timetable',
    evidence: 'session_timetable',
    dependsOn: ['session_practitioners'],
    estimateMinutes: 10,
  ),
  SetupStep(
    'session_passes',
    feature: WorkspaceFeature.sessionPasses,
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/sessions/products',
    evidence: 'session_passes',
    required: false,
    dependsOn: ['session_services'],
  ),
  SetupStep(
    'session_rules',
    feature: WorkspaceFeature.sessions,
    group: SetupGroup.run,
    milestone: SetupMilestone.bookable,
    route: '/services',
    evidence: 'manual',
    required: false,
    dependsOn: ['session_services'],
    estimateMinutes: 3,
  ),
  // #4690 step 6 -- one person in several roles, one space in several uses: what a business that combines them still
  // has to do. A member who teaches or supplies is linked, and a business asked for a link has answered; a class room
  // is an office, a table or a level of the floor plan; a space rented out has its price.
  SetupStep(
    'shared_roles',
    feature: WorkspaceFeature.sessions,
    group: SetupGroup.run,
    milestone: SetupMilestone.bookable,
    route: '/sessions/practitioners',
    evidence: 'shared_roles',
    required: false,
    dependsOn: ['session_practitioners'],
    estimateMinutes: 3,
  ),
  SetupStep(
    'shared_room',
    feature: WorkspaceFeature.sessions,
    alsoNeeds: WorkspaceFeature.placeBooking,
    group: SetupGroup.run,
    milestone: SetupMilestone.bookable,
    route: '/sessions/rooms',
    evidence: 'shared_room',
    required: false,
    estimateMinutes: 3,
  ),
  SetupStep(
    'space_rental',
    feature: WorkspaceFeature.spaceRental,
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/money/space-rental',
    evidence: 'space_rental',
    required: false,
  ),
  SetupStep(
    'payment_methods',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/payment_methods',
    evidence: 'payment_methods',
    feature: WorkspaceFeature.moneyTab,
    dependsOn: ['pricing'],
  ),
  SetupStep(
    'online_payments',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/online_payments',
    evidence: 'online_payments',
    feature: WorkspaceFeature.onlinePayments,
    dependsOn: ['payment_methods'],
    actor: SetupActor.operator,
    holdsSecret: true,
  ),
  SetupStep(
    'approvals',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/approvals',
    evidence: 'approvals',
    dependsOn: ['invite'],
  ),
  SetupStep(
    'new_members',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/new_members',
    evidence: 'manual',
    required: false,
    estimateMinutes: 3,
  ),
  // Who is told what, and by which channel, is the product's own rule; the
  // owner sets the reminder's lead time. Nothing the server holds proves
  // the owner read it, so the owner marks it done.
  SetupStep(
    'notifications',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/notifications',
    evidence: 'manual',
    required: false,
    estimateMinutes: 3,
  ),
  // An untouched workspace already books within the server's own limits,
  // so no row tells a chosen limit from the default one: manual too.
  SetupStep(
    'limits',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/limits',
    evidence: 'manual',
    feature: WorkspaceFeature.bookingPolicies,
    required: false,
    estimateMinutes: 3,
  ),
  SetupStep(
    'kiosk',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/kiosk',
    evidence: 'kiosk',
    feature: WorkspaceFeature.kioskMode,
    required: false,
  ),
  SetupStep(
    'purchases',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/purchases',
    evidence: 'purchases',
    feature: WorkspaceFeature.purchases,
    required: false,
  ),
  SetupStep(
    'lease',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/lease',
    evidence: 'lease',
    feature: WorkspaceFeature.premisesLease,
    required: false,
  ),
  SetupStep(
    'assets',
    group: SetupGroup.run,
    milestone: SetupMilestone.money,
    route: '/setup/step/assets',
    evidence: 'assets',
    feature: WorkspaceFeature.assetRegister,
    required: false,
  ),
  SetupStep(
    'look',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/look',
    evidence: 'look',
    feature: WorkspaceFeature.workspaceBranding,
    required: false,
  ),
  SetupStep(
    'public_page',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/public_page',
    evidence: 'public_page',
    feature: WorkspaceFeature.publicListings,
    required: false,
  ),
  // #4182 -- the client records: for how long after their last appointment a practitioner still reads a customer's
  // record. The rights and the record policy are set where rights and policies are kept.
  SetupStep(
    'client_records',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/client_records',
    evidence: 'manual',
    feature: WorkspaceFeature.clientRecords,
    required: false,
    estimateMinutes: 2,
  ),
  // The employees: which role sees or manages pay, then since when and on what terms each person is employed. What is
  // stated about somebody is read by few, so the server proves nothing here and the owner says when it is done.
  SetupStep(
    'employees',
    group: SetupGroup.run,
    milestone: SetupMilestone.live,
    route: '/setup/step/employees',
    evidence: 'manual',
    feature: WorkspaceFeature.employees,
    required: false,
  ),
  // ── Grow: invoices, tax, accounting ─────────────────────────────────
  SetupStep(
    'legal_identity',
    group: SetupGroup.grow,
    milestone: SetupMilestone.invoice,
    route: '/setup/step/legal_identity',
    evidence: 'legal_identity',
    feature: WorkspaceFeature.invoicing,
  ),
  SetupStep(
    'vat',
    group: SetupGroup.grow,
    milestone: SetupMilestone.invoice,
    route: '/setup/step/vat',
    evidence: 'vat',
    feature: WorkspaceFeature.vatManagement,
    dependsOn: ['legal_identity'],
  ),
  SetupStep(
    'numbering',
    group: SetupGroup.grow,
    milestone: SetupMilestone.invoice,
    route: '/setup/step/numbering',
    evidence: 'numbering',
    feature: WorkspaceFeature.numberSequences,
    dependsOn: ['legal_identity'],
    estimateMinutes: 3,
  ),
  SetupStep(
    'documents',
    group: SetupGroup.grow,
    milestone: SetupMilestone.invoice,
    route: '/setup/step/documents',
    evidence: 'documents',
    feature: WorkspaceFeature.invoicePdfTemplate,
    required: false,
    dependsOn: ['legal_identity'],
  ),
  SetupStep(
    'einvoicing',
    group: SetupGroup.grow,
    milestone: SetupMilestone.invoice,
    route: '/setup/step/einvoicing',
    evidence: 'einvoicing',
    feature: WorkspaceFeature.einvoiceCustomerDelivery,
    dependsOn: ['legal_identity', 'numbering'],
    estimateMinutes: 15,
    holdsSecret: true,
  ),
  SetupStep(
    'accounting',
    group: SetupGroup.grow,
    milestone: SetupMilestone.invoice,
    route: '/setup/step/accounting',
    evidence: 'accounting',
    feature: WorkspaceFeature.accountingBook,
    dependsOn: ['vat'],
    estimateMinutes: 10,
  ),
  SetupStep(
    'reminders',
    group: SetupGroup.grow,
    milestone: SetupMilestone.invoice,
    route: '/setup/step/reminders',
    evidence: 'reminders',
    feature: WorkspaceFeature.dunning,
    required: false,
  ),
  // ── Launch: live ────────────────────────────────────────────────────
  SetupStep(
    'first_booking',
    // #3550 — a business without places has none to set up.
    feature: WorkspaceFeature.placeBooking,
    group: SetupGroup.launch,
    milestone: SetupMilestone.live,
    route: '/reserve',
    evidence: 'first_booking',
    dependsOn: ['places', 'member_rights'],
  ),
  SetupStep(
    'recovery',
    group: SetupGroup.launch,
    milestone: SetupMilestone.live,
    route: '/workspace-settings',
    evidence: 'recovery',
    required: false,
    estimateMinutes: 2,
  ),
  SetupStep(
    'assistant',
    group: SetupGroup.launch,
    milestone: SetupMilestone.live,
    route: '/settings/assistant-setup',
    evidence: 'assistant',
    feature: WorkspaceFeature.mcpAccess,
    required: false,
    actor: SetupActor.operator,
  ),
];

/// The catalogue as the shared contract (`contracts/setup/steps.json`).
String setupStepsJson() =>
    '${const JsonEncoder.withIndent('  ').convert([for (final s in setupSteps) s.toJson()])}\n';

/// The server's copy of the catalogue (`setup_step_catalogue()`), pasted
/// unchanged into the migration that defines it.
String setupStepCatalogueSql() =>
    '''
create or replace function public.setup_step_catalogue()
returns jsonb language sql immutable set search_path = public as $_fn
  select $_json${jsonEncode([for (final s in setupSteps) s.toJson()])}$_json::jsonb;
$_fn;
revoke execute on function public.setup_step_catalogue() from public, anon;
grant execute on function public.setup_step_catalogue() to authenticated;''';

// The SQL dollar-quotes, kept out of interpolation.
const _fn = r'$fn$';
const _json = r'$json$';
