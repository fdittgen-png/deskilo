-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new event type, two triggers on billing_party_links and two functions restated with it; no stored value moves)
--
-- #4168 leaf 2 -- the business asked is told that another business asks to link one of its billing customers to it.
--
--   * A link request raises ONE inbox event `billing_party_link_requested` in the business asked, for those who
--     manage its members. Its owner is the actor and the subject (the asking business has no member there); without
--     an active owner nobody is told. It carries the link's id only: who asks and for which customer is read through
--     billing_party_links_asked_v1, by an admin, never by a delegated assistant session.
--   * The notice ends when the link is decided or ended (confirmed, refused, revoked). Nobody decides the event
--     itself: the decision is decide_billing_party_link_v1 (1048).
--   * event_type_view_permissions and event_type_waits_for_decision are restated whole from their live definitions
--     with the new type (each had taken its anchored patches); the owner's own export carries the notice as any
--     event they are the actor of, which names the link only.

-- ── the event type ──────────────────────────────────────────────────────
do $constraints$
declare r record; v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception '1049: the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position('billing_party_link_requested' in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'billing_party_link_requested'));
    end if;
  end loop;
end;
$constraints$;

-- restates 0796
CREATE OR REPLACE FUNCTION public.event_type_view_permissions(p_type text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $fn$
  select case
    when p_type in ('payment', 'adjustment', 'service_charge', 'invoice_payment',
                    'invoice_payment_reversed',
                    'invoice_writeoff', 'invoice_reminder', 'invoice_issue',
                    'invoice_void', 'refund', 'usage_correction', 'usage_record_delete')
      then array['viewFinances', 'issueInvoices']
    when p_type in ('expense', 'expense_schedule', 'expense_repartition')
      then array['approveExpenses', 'viewFinances']
    when p_type in ('reservation', 'space_reservation', 'reservation_delete')
      then array['manageReservations']
    when p_type = 'quota'
      then array['manageReservations', 'viewFinances', 'issueInvoices']
    when p_type in ('member_join', 'member_status_change', 'subscription_change', 'role_change')
      then array['manageMembers']
    when p_type = 'matrix_change'
      then array['manageRoles', 'manageMembers']
    when p_type = 'price_negotiation'
      then array['viewNegotiations']
    when p_type = 'payment_terms_change'
      then array['paymentTermsEdit', 'viewNegotiations']
    when p_type = 'lease_change'
      then array['manageLease', 'viewFinances']
    when p_type = 'commitment_variance'
      then array['managePurchases', 'viewFinances']
    when p_type = 'badge_security_alert'
      then array['workspaceSettings']
    when p_type in ('payment_instructions_change', 'credential_change')
      then array['manageIntegrations']
    when p_type = 'privacy_incident'
      then array['managePrivacy']
    when p_type = 'invoice_issued'
      then array['viewFinances', 'issueInvoices']
    when p_type in ('settlement_review', 'payment_attempt_unreadable')
      then array['viewFinances']
    when p_type = 'kiosk_device'
      then array['workspaceSettings']
    when p_type = 'stock_low' then array['manageStock', 'managePurchases'] when p_type = 'einvoice_outcome_unknown' then array['issueInvoices'] when p_type = 'stock_count_overdue' then array['manageStock'] when p_type = 'billing_party_link_requested' then array['manageMembers'] else array['manageConfiguration']
  end;
$fn$;
revoke execute on function public.event_type_view_permissions(text) from public,anon;
grant execute on function public.event_type_view_permissions(text) to authenticated;

-- restates 0803
CREATE OR REPLACE FUNCTION public.event_type_waits_for_decision(p_type text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $fn$
  select case
    when p_type in ('payment', 'expense', 'service_charge', 'quota', 'reservation_delete', 'invoice_writeoff', 'role_change', 'member_join', 'reservation', 'space_reservation', 'invoice_payment', 'price_negotiation', 'expense_schedule', 'expense_repartition', 'usage_correction', 'usage_record_delete', 'payment_terms_change', 'invoice_issue', 'invoice_void', 'refund', 'member_status_change', 'subscription_change', 'matrix_change', 'lease_change', 'commitment_variance') then true
    when p_type in ('adjustment', 'badge_security_alert', 'credential_change', 'invoice_issued', 'invoice_payment_reversed', 'invoice_reminder', 'kiosk_device', 'payment_attempt_unreadable', 'payment_instructions_change', 'privacy_incident', 'settlement_review', 'stock_low', 'stock_count_overdue', 'einvoice_outcome_unknown', 'billing_party_link_requested') then false
  end;
$fn$;
revoke execute on function public.event_type_waits_for_decision(text) from public, anon;
grant execute on function public.event_type_waits_for_decision(text) to authenticated;

create unique index events_billing_party_link_requested_open_once on public.events ((payload ->> 'link'))
  where type = 'billing_party_link_requested' and not (payload ? 'ended');

-- ── the notice ──────────────────────────────────────────────────────────
-- A new link request tells the business asked. Its first active owner is the actor and the subject.
create or replace function public.billing_party_link_tells_target()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_owner uuid;
begin
  select m.id into v_owner from public.members m
   where m.workspace_id = new.target_workspace_id and m.is_owner and m.status = 'active'
   order by m.joined_at, m.id limit 1;
  if v_owner is null then
    return new;
  end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (new.target_workspace_id, 'billing_party_link_requested', 'created', v_owner, v_owner,
          jsonb_build_object('link', new.id),
          'applied')
  on conflict ((payload ->> 'link')) where type = 'billing_party_link_requested' and not (payload ? 'ended') do nothing;
  return new;
end;
$fn$;
revoke execute on function public.billing_party_link_tells_target() from public, anon, authenticated;
create trigger billing_party_links_tell_target after insert on public.billing_party_links
  for each row when (new.state = 'requested')
  execute function public.billing_party_link_tells_target();

-- a link that is decided or ended ends its notice
create or replace function public.billing_party_link_ends_notice()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  update public.events e
     set payload = e.payload || jsonb_build_object('ended', new.state, 'ended_at', now())
   where e.workspace_id = new.target_workspace_id and e.type = 'billing_party_link_requested'
     and e.payload ->> 'link' = new.id::text and not (e.payload ? 'ended');
  return new;
end;
$fn$;
revoke execute on function public.billing_party_link_ends_notice() from public, anon, authenticated;
create trigger billing_party_links_end_notice after update of state on public.billing_party_links
  for each row when (old.state = 'requested' and new.state <> 'requested')
  execute function public.billing_party_link_ends_notice();

select public.set_deskilo_schema_version(1049);
