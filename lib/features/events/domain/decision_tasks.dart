// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with the decisions asked of them and with the rules that
// ask for them, as the steps the screens report (core/observe/). Which event
// type's rule was saved is kept; never an approver, a count or its contents.
// The names are written into kept recordings and guides: one is never changed,
// and a new one is added here, beside the screens that report it.
import 'package:deskilo_task_recording/action_catalogue.dart';
import 'package:meta/meta.dart';

import '../../../core/observe/task_ids.dart';

/// Where decisions are taken and their rules are set.
abstract final class EventSurfaces {
  static const decisions = 'events.decisions';
  static const validationRules = 'events.validation_rules';
}

/// What a person does there.
abstract final class EventActions {
  static const decide = 'events.decide';
  static const saveValidationRule = 'events.save_validation_rule';
  static const cancelValidationRule = 'events.cancel_validation_rule';
}

/// How a decision can end.
abstract final class EventOutcomes {
  static const decided = 'event.decided';
  static const notConfirmed = 'event.not_confirmed';
}

/// The event types a validation rule can be for (EventType.dbName, the
/// fallback `unknown` excluded), pinned to the enum by the same test.
@visibleForTesting
const Set<String> validationRuleKeys = {
  'reservation',
  'payment',
  'expense',
  'adjustment',
  'service_charge',
  'quota',
  'role_change',
  'member_join',
  'space_reservation',
  'invoice_payment',
  'invoice_payment_reversed',
  'reservation_delete',
  'invoice_reminder',
  'invoice_issued',
  'price_negotiation',
  'expense_schedule',
  'expense_repartition',
  'invoice_writeoff',
  'usage_correction',
  'usage_record_delete',
  'payment_terms_change',
  'invoice_issue',
  'invoice_void',
  'refund',
  'member_status_change',
  'subscription_change',
  'matrix_change',
  'lease_change',
  'commitment_variance',
  'session_late_check_in',
  'session_substitute',
  'member_absence',
  'project_time',
  'session_room_reservation',
  'badge_security_alert',
  'privacy_incident',
  'settlement_review',
  'kiosk_device',
  'payment_instructions_change',
  'credential_change',
  'payment_attempt_unreadable',
  'stock_count_overdue',
  'stock_low',
  'einvoice_outcome_unknown',
  'billing_party_link_requested',
  'whatsapp_link_broken',
  'business_rest',
  'supplier_party_link',
  'member_roles_left',
  'member_left',
  'party_link_requested',
  'session_booked',
  'session_reminder',
  'session_place_offered',
  'session_called_off',
  'session_moved',
  'session_booked_late',
  'session_cancelled_late',
  'session_below_minimum',
  'session_pass_ending',
  'session_request_accepted',
  'session_request_declined',
  'session_room_reserved',
  'session_room_moved',
  'session_teacher_account',
  'session_join_request',
  'sole_decision',
  'purchase_tax_qualified',
  'purchase_hold_ended',
};

/// The validation rule that applies when a type has none of its own.
const String validationDefaultRule = 'default';

/// The surfaces, for the app's list of all.
const List<RecorderSurface> eventSurfaces = [
  RecorderSurface(EventSurfaces.decisions, page: '/calendar'),
  RecorderSurface(EventSurfaces.validationRules, page: '/validation'),
];

/// What each action may say of itself and how it can end.
const List<ActionSpec> eventActionSpecs = [
  ActionSpec(
    EventActions.decide,
    surface: EventSurfaces.decisions,
    kind: ActionKind.submit,
    payloadFields: {'decision'},
    outcomes: {
      EventOutcomes.decided,
      EventOutcomes.notConfirmed,
    },
    replacesPress: true,
  ),
  ActionSpec(
    EventActions.saveValidationRule,
    surface: EventSurfaces.validationRules,
    kind: ActionKind.submit,
    targets: {...validationRuleKeys, validationDefaultRule},
    outcomes: SettingOutcomes.all,
  ),
  ActionSpec(
    EventActions.cancelValidationRule,
    surface: EventSurfaces.validationRules,
    kind: ActionKind.cancel,
  ),
];

/// What each result means.
const List<OutcomeSpec> eventOutcomeSpecs = [
  OutcomeSpec(EventOutcomes.decided, state: ObservationState.confirmed),
  // The decide path reports a failure as text only, so nobody can tell a
  // refusal from a lost answer: it claims neither.
  OutcomeSpec(
    EventOutcomes.notConfirmed,
    state: ObservationState.outcomeUnknown,
  ),
];
