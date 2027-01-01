-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.scheduled_jobs()
 RETURNS TABLE(job text, schedule text, command text, records text[], secret text, by_app boolean)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  values
    ('deskilo-payment-reminders', '15 6 * * *', $job$select public.sweep_payment_reminders()$job$, null::text[], null::text, true),
    ('deskilo-expense-schedules', '20 6 * * *', $job$select public.sweep_expense_schedules()$job$, null, null, true),
    ('deskilo-billing-invoices', '40 6 * * *', $job$select public.sweep_billing_invoices()$job$, null, null, true),
    ('deskilo-field-answer-holds', '40 3 * * *', $job$select public.purge_expired_field_answer_holds()$job$, null, null, false),
    ('deskilo-reminder-reconcile', '17 * * * *', $job$select public.reconcile_reminder_attempts()$job$, null, null, false),
    ('deskilo-identity-status-drain', '* * * * *', $job$select public.identity_status_drain()$job$, null, null, false),
    ('deskilo-membership-fact-tick', '* * * * *', $job$select public.membership_fact_reconcile(); select public.membership_fact_drain()$job$, array['membership-fact-reconcile', 'membership-fact-drain'], null, false),
    ('deskilo-federation-retention', '17 * * * *', $job$select public.federation_retention_purge()$job$, null, null, false),
    ('deskilo-membership-snapshot-tick', '* * * * *', $job$select public.membership_snapshot_issue(); select public.membership_snapshot_drain()$job$, array['membership-snapshot-drain'], null, false),
    ('deskilo-settlement-poll', '23 * * * *', $job$select public.settlement_poll_tick()$job$, null, 'deskilo_settlement_poll_secret', false),
    ('deskilo-member-terms', '30 6 * * *', $job$select public.apply_due_member_term_changes()$job$, null, null, true),
    ('deskilo-payment-reconcile', '41 * * * *', $job$select public.payment_reconciliation_tick()$job$, array['payment-messages'], 'deskilo_payment_reconcile_secret', false),
    ('deskilo-invoice-originals-sweep', '17 3 * * *', $job$select public.maintenance_tick('invoice-originals-sweep')$job$, null, 'deskilo_maintenance_secret', false),
    ('deskilo-einvoice-sweep', '*/5 * * * *', $job$select public.einvoice_sweep()$job$, null, null, false),
    ('deskilo-stock-cycle-counts', '7 * * * *', $job$select public.stock_cycle_counts_due()$job$, null, null, false),
    ('deskilo-identity-status-reissue', '* * * * *', $job$select public.identity_status_reissue()$job$, null, null, false),
    ('deskilo-counter-journal-sign', '* * * * *', $job$select public.counter_journal_sign_tick()$job$, null, 'deskilo_counter_journal_secret', false),
    ('deskilo-sessions-ahead', '17 * * * *', $job$select public.session_generate_ahead()$job$, null, null, false),
    ('deskilo-session-offers', '* * * * *', $job$select public.session_offers_tick()$job$, null, null, false),
    ('deskilo-session-attendance', '*/5 * * * *', $job$select public.session_attendance_close_tick()$job$, null, null, false),
    ('deskilo-session-notices', '* * * * *', $job$select public.session_notices_dispatch()$job$, null, null, false),
    ('deskilo-session-deposit-holds', '* * * * *', $job$select public.session_deposit_holds_tick()$job$, null, null, false),
    ('deskilo-class-purchase-holds', '* * * * *', $job$select public.session_place_purchase_holds_tick()$job$, null, null, false),
    ('deskilo-session-join-requests', '* * * * *', $job$select public.session_join_requests_lapse_tick()$job$, null, null, false),
    ('deskilo-session-room-hire', '23 * * * *', $job$select public.session_room_hire_bill_tick()$job$, null, null, false),
    ('deskilo-trace-timings-retention', '50 3 * * *', $job$select public.trace_timings_purge()$job$, null, null, false),
    ('deskilo-einvoice-receive', '13 * * * *', $job$select public.einvoice_receive_tick()$job$, null, 'deskilo_einvoice_receive_secret', false),
    ('deskilo-move-before', '35 4 * * *', $job$select public.business_move_before_purge()$job$, null, null, false),
    ('deskilo-old-records', '* 1-3 * * *', $job$select public.business_old_records_go()$job$, null, null, false),
    ('deskilo-clock-days', '* * * * *', $job$select public.workspace_clock_days_tick()$job$, null, null, false),
    ('deskilo-take-on-values', '20 4 * * *', $job$select public.take_on_values_purge()$job$, null, null, false),
    ('deskilo-whatsapp-group-marks', '35 4 * * *', $job$select public.whatsapp_group_marks_purge()$job$, null, null, false),
    ('deskilo-business-outbox', '* * * * *', $job$select public.business_outbox_tick()$job$, null, 'deskilo_business_outbox_secret', false),
    ('deskilo-remote-link-secrets', '43 3 * * *', $job$select public.remote_link_secrets_purge()$job$, null, null, false)
$function$
