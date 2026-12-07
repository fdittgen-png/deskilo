-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a nullable column on suppliers, two link commands, two event types, a trigger on members; nothing stored moves)
--
-- #3855 / #4690 step 2 -- a supplier and a member of the same business can be the same party.
--
--   * suppliers.person_id points to the private canonical person (directory_people), as members.person_id does. It is
--     written only by supplier_party_link_v1 / supplier_party_unlink_v1, which need both managePurchases and
--     manageBillingCustomers, a native session, and the link the caller saw (a link changed meanwhile is refused,
--     DKU09). The same link again changes nothing. Each change leaves one supplier_party_link event.
--   * The link moves no money and nets nothing: the supplier's payable and the member's statement stay two reads.
--   * A member who leaves or is erased keeps their roles' records. The teacher's member link is cleared; the supplier's
--     person link is cleared on erasure only, and only when no other subject of the business is that person. Those
--     who manage the members get one member_roles_left event naming the roles left without their person.
-- An app of the last release reads suppliers as before: the new column is not in its select.

-- ── the event types ─────────────────────────────────────────────────────
do $constraints$
declare r record; v_def text; v_type text;
begin
  foreach v_type in array array['supplier_party_link', 'member_roles_left'] loop
    for r in select * from (values
      ('events', 'events_type_check', 'type'),
      ('validation_policies', 'validation_policies_event_type_check', 'event_type')
    ) as c(table_name, constraint_name, column_name) loop
      select pg_get_constraintdef(oid) into v_def from pg_constraint
       where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
      if v_def is null or position('CHECK (' in v_def) <> 1 then
        raise exception '1107: the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
      end if;
      if position(v_type in v_def) = 0 then
        execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
        execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
          || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, v_type));
      end if;
    end loop;
  end loop;
end;
$constraints$;

-- restates 1049
create or replace function public.event_type_view_permissions(p_type text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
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
    when p_type = 'stock_low' then array['manageStock', 'managePurchases'] when p_type = 'einvoice_outcome_unknown' then array['issueInvoices'] when p_type = 'stock_count_overdue' then array['manageStock'] when p_type = 'billing_party_link_requested' then array['manageMembers'] when p_type = 'supplier_party_link' then array['managePurchases'] when p_type = 'member_roles_left' then array['manageMembers'] else array['manageConfiguration']
  end;
$function$;
revoke execute on function public.event_type_view_permissions(text) from public, anon;
grant execute on function public.event_type_view_permissions(text) to authenticated;

-- restates 1049
create or replace function public.event_type_waits_for_decision(p_type text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when p_type in ('payment', 'expense', 'service_charge', 'quota', 'reservation_delete', 'invoice_writeoff', 'role_change', 'member_join', 'reservation', 'space_reservation', 'invoice_payment', 'price_negotiation', 'expense_schedule', 'expense_repartition', 'usage_correction', 'usage_record_delete', 'payment_terms_change', 'invoice_issue', 'invoice_void', 'refund', 'member_status_change', 'subscription_change', 'matrix_change', 'lease_change', 'commitment_variance') then true
    when p_type in ('adjustment', 'badge_security_alert', 'credential_change', 'invoice_issued', 'invoice_payment_reversed', 'invoice_reminder', 'kiosk_device', 'payment_attempt_unreadable', 'payment_instructions_change', 'privacy_incident', 'settlement_review', 'stock_low', 'stock_count_overdue', 'einvoice_outcome_unknown', 'billing_party_link_requested', 'supplier_party_link', 'member_roles_left') then false
  end;
$function$;
revoke execute on function public.event_type_waits_for_decision(text) from public, anon;
grant execute on function public.event_type_waits_for_decision(text) to authenticated;

-- ── the link ────────────────────────────────────────────────────────────
-- audience: all row readers (the suppliers' readers; the person table itself stays closed)
alter table public.suppliers add column if not exists person_id uuid references public.directory_people (id) on delete set null;
create index if not exists suppliers_person on public.suppliers (workspace_id, person_id) where person_id is not null;

-- The person [p] stands for after any merge.
create or replace function public.directory_person_canonical(p uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  with recursive chain(id, merged_into, depth) as (
    select d.id, d.merged_into, 0 from public.directory_people d where d.id = p
    union all
    select d.id, d.merged_into, c.depth + 1 from public.directory_people d join chain c on d.id = c.merged_into
     where c.depth < 16)
  select id from chain where merged_into is null order by depth desc limit 1;
$fn$;
revoke execute on function public.directory_person_canonical(uuid) from public, anon, authenticated;

-- The link is written by the two commands only.
create or replace function public.suppliers_person_by_command()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if new.person_id is distinct from (case when tg_op = 'UPDATE' then old.person_id end)
     and coalesce(current_setting('deskilo.party_link', true), '') <> 'on' then
    raise exception 'a supplier is linked to a person through the link command' using errcode = 'DKU09',
      detail = jsonb_build_object('reason', 'link_elsewhere')::text;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.suppliers_person_by_command() from public, anon, authenticated;
drop trigger if exists suppliers_person_by_command on public.suppliers;
create trigger suppliers_person_by_command before insert or update of person_id on public.suppliers
  for each row execute function public.suppliers_person_by_command();

-- Who may change a supplier's party link in [p_workspace_id]: purchases and billing customers both.
create or replace function public.supplier_party_link_allowed(p_workspace_id uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or auth.uid() is null or not public.has_permission(p_workspace_id, 'managePurchases')
     or not public.has_permission(p_workspace_id, 'manageBillingCustomers') then
    raise exception 'linking a supplier to a member needs purchases and billing customers' using errcode = 'DKN01';
  end if;
end;
$fn$;
revoke execute on function public.supplier_party_link_allowed(uuid) from public, anon, authenticated;

create or replace function public.supplier_party_link_v1(p_supplier_id uuid, p_financial_subject_id uuid,
  p_expected_person_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_supplier public.suppliers;
  v_person uuid;
  v_actor uuid;
begin
  select * into v_supplier from public.suppliers where id = p_supplier_id for update;
  if v_supplier.id is null then
    raise exception 'no such supplier' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'supplier')::text;
  end if;
  perform public.supplier_party_link_allowed(v_supplier.workspace_id);
  -- a present subject only: a member who left keeps their person (members.person_id never changes), so the link
  -- must not reach them
  select public.directory_person_canonical(m.person_id) into v_person from public.members m
   where m.id = p_financial_subject_id and m.workspace_id = v_supplier.workspace_id
     and m.status in ('active', 'paused', 'pending', 'customer');
  if v_person is null then
    raise exception 'no such member here' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'subject')::text;
  end if;
  if public.directory_person_canonical(v_supplier.person_id) is not distinct from v_person then
    return jsonb_build_object('changed', false, 'person_id', v_supplier.person_id);
  end if;
  if v_supplier.person_id is distinct from p_expected_person_id then
    raise exception 'the supplier''s link changed meanwhile' using errcode = 'DKU09',
      detail = jsonb_build_object('reason', 'changed')::text;
  end if;
  perform set_config('deskilo.party_link', 'on', true);
  update public.suppliers set person_id = v_person where id = v_supplier.id;
  perform set_config('deskilo.party_link', '', true);
  select m.id into v_actor from public.members m
   where m.workspace_id = v_supplier.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_supplier.workspace_id, 'supplier_party_link', 'modified', v_actor, p_financial_subject_id,
          jsonb_build_object('supplier', v_supplier.id, 'linked', true), 'applied');
  return jsonb_build_object('changed', true, 'person_id', v_person);
end;
$fn$;
revoke execute on function public.supplier_party_link_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.supplier_party_link_v1(uuid, uuid, uuid) to authenticated;

create or replace function public.supplier_party_unlink_v1(p_supplier_id uuid, p_expected_person_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_supplier public.suppliers;
  v_actor uuid;
begin
  select * into v_supplier from public.suppliers where id = p_supplier_id for update;
  if v_supplier.id is null then
    raise exception 'no such supplier' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'supplier')::text;
  end if;
  perform public.supplier_party_link_allowed(v_supplier.workspace_id);
  if v_supplier.person_id is null then
    return jsonb_build_object('changed', false);
  end if;
  if v_supplier.person_id is distinct from p_expected_person_id then
    raise exception 'the supplier''s link changed meanwhile' using errcode = 'DKU09',
      detail = jsonb_build_object('reason', 'changed')::text;
  end if;
  perform set_config('deskilo.party_link', 'on', true);
  update public.suppliers set person_id = null where id = v_supplier.id;
  perform set_config('deskilo.party_link', '', true);
  select m.id into v_actor from public.members m
   where m.workspace_id = v_supplier.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_supplier.workspace_id, 'supplier_party_link', 'modified', v_actor, v_actor,
          jsonb_build_object('supplier', v_supplier.id, 'linked', false), 'applied');
  return jsonb_build_object('changed', true);
end;
$fn$;
revoke execute on function public.supplier_party_unlink_v1(uuid, uuid) from public, anon;
grant execute on function public.supplier_party_unlink_v1(uuid, uuid) to authenticated;

-- Which active member each linked supplier of [p_workspace_id] is, with the link's person (the commands' expected
-- link): for those who read the suppliers. A person id leaves the server only beside its supplier, never alone.
create or replace function public.supplier_party_members_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or p_workspace_id not in
     (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])) then
    raise exception 'the suppliers are not yours to read' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('supplier', s.id, 'person', s.person_id, 'member', m.id) order by s.id)
      from public.suppliers s
      left join lateral (select m.id from public.members m
                          where m.workspace_id = s.workspace_id and m.status = 'active'
                            and public.directory_person_canonical(m.person_id)
                                = public.directory_person_canonical(s.person_id)
                          order by m.joined_at, m.id limit 1) m on true
     where s.workspace_id = p_workspace_id and s.person_id is not null), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.supplier_party_members_v1(uuid) from public, anon;
grant execute on function public.supplier_party_members_v1(uuid) to authenticated;

-- ── leaving and erasure ─────────────────────────────────────────────────
-- The roles of a member who leaves stay, without their person; those who manage the members are told once.
create or replace function public.member_roles_released()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_teachers jsonb;
  v_suppliers int := 0;
  v_person uuid := public.directory_person_canonical(new.person_id);
  v_erasure boolean := coalesce(current_setting('deskilo.member_erasure', true), '') = 'on';
begin
  select coalesce(jsonb_agg(jsonb_build_object('practitioner', p.id, 'name', p.display_name,
           'future', (select count(*) from public.sessions s where s.practitioner_id = p.id
                        and s.state = 'scheduled' and s.starts_at > now()))), '[]'::jsonb)
    into v_teachers
    from public.session_practitioners p
   where p.workspace_id = new.workspace_id and p.member_id = new.id and p.retired_at is null;
  perform set_config('deskilo.role_link', 'on', true);
  -- the consent to the public page was the member's: it goes with them
  update public.session_practitioners set member_id = null, public_consent = false
   where workspace_id = new.workspace_id and member_id = new.id;
  perform set_config('deskilo.role_link', '', true);
  if v_person is not null then
    -- a count only: the supplier records are for those who manage purchases, the notice for those who manage members
    select count(*)::int into v_suppliers
      from public.suppliers s where s.workspace_id = new.workspace_id
       and public.directory_person_canonical(s.person_id) = v_person;
    if v_erasure and not exists (select 1 from public.members m
                                  where m.workspace_id = new.workspace_id and m.id <> new.id and m.status <> 'exited'
                                    and public.directory_person_canonical(m.person_id) = v_person) then
      perform set_config('deskilo.party_link', 'on', true);
      update public.suppliers s set person_id = null
       where s.workspace_id = new.workspace_id and public.directory_person_canonical(s.person_id) = v_person;
      perform set_config('deskilo.party_link', '', true);
    end if;
  end if;
  if jsonb_array_length(v_teachers) > 0 or v_suppliers > 0 then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (new.workspace_id, 'member_roles_left', 'created', new.id, new.id,
            jsonb_build_object('teachers', v_teachers, 'suppliers', v_suppliers, 'erased', v_erasure), 'applied');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.member_roles_released() from public, anon, authenticated;
drop trigger if exists members_roles_released on public.members;
create trigger members_roles_released after update of status on public.members
  for each row when (new.status = 'exited' and old.status is distinct from 'exited')
  execute function public.member_roles_released();

-- The anchored patch: a teacher's member link is cleared on leaving (the link command alone wrote it).
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.session_practitioners_consent_rule()'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$  if auth.uid() is not null and new.member_id is distinct from (case when tg_op = 'UPDATE' then old.member_id end) then$o$,
    $n$  if auth.uid() is not null and coalesce(current_setting('deskilo.role_link', true), '') <> 'on'
     and new.member_id is distinct from (case when tg_op = 'UPDATE' then old.member_id end) then$n$);
  if v_new is null then raise exception '1107: session_practitioners_consent_rule anchor not found' using errcode = 'P0001'; end if;
  execute v_new;
end
$patch$;

-- Erasure says it is one, so the leaving rule clears the supplier link too; its refusals carry their codes (an owner
-- hands the business over first, DKN01; a business that handles data requests itself, the privacy family's DKZ01, as
-- the export's since 1080). The app reads the second by its words, which stay.
-- restates 0323
create or replace function public.erase_my_membership(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  v_me := public.my_active_member(p_workspace_id);
  -- #3278: a workspace may turn direct access off; its controllers never are.
  if not coalesce((public.setting_value(p_workspace_id, 'privacy.member_self_service') #>> '{}')::boolean, true)
     and not public.rights_controller(p_workspace_id) then
    raise exception 'privacy_self_service_off: file a rights request instead'
      using errcode = 'DKZ01';
  end if;
  if v_me.is_owner then
    raise exception 'an owner must hand the workspace over before leaving' using errcode = 'DKN01';
  end if;
  update public.reservations set status = 'cancelled'
   where member_id = v_me.id and status in ('reserved', 'checked_in');
  delete from public.member_notes where from_member_id = v_me.id;
  -- #1912 — the answers this member gave to the workspace's own
  -- questions. Every one is personal (`field_answer_is_personal`); only
  -- a documented retention hold keeps one, stamped with its basis and
  -- expiry. The junction first: its rows point at the values about to
  -- go.
  update public.workspace_field_values v
     set held_until = now() + make_interval(days => h.retain_days),
         hold_basis = h.basis
    from public.workspace_field_retention_holds h
   where h.definition_id = v.definition_id
     and h.workspace_id = v.workspace_id
     and v.member_id = v_me.id
     and v.held_until is null;
  delete from public.workspace_field_value_options vo
   using public.workspace_field_values v
   where vo.value_id = v.id and v.member_id = v_me.id
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  delete from public.workspace_field_values v
   where v.member_id = v_me.id
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  -- #3858: nothing scheduled for an erased membership fires
  update public.member_term_changes
     set state = 'cancelled', reason = 'the membership was erased'
   where member_id = v_me.id and state in ('pending', 'scheduled');
  perform set_config('deskilo.term_change_applying', 'on', true);
  perform set_config('deskilo.member_erasure', 'on', true);
  update public.members set status = 'exited', is_admin = false
   where id = v_me.id;
  perform set_config('deskilo.term_change_applying', '', true);
  if not exists (select 1 from public.members
                  where user_id = v_me.user_id and status = 'active') then
    update public.profiles
       set display_name = '', whatsapp = '', whatsapp_typed = '', status_text = '', address = '',
           vat_id = '', avatar_path = null,
           courtesy = '', first_name = '', last_name = '', company = '',
           street = '', postal_code = '', city = '', country_code = '', subdivision = '',
           phone = '', email = '', legal_id = ''
     where id = v_me.user_id;
    delete from public.profile_birthdays where user_id = v_me.user_id;
  end if;
end;
$function$;
revoke execute on function public.erase_my_membership(uuid) from public, anon;
grant execute on function public.erase_my_membership(uuid) to authenticated;

select public.set_deskilo_schema_version(1107);
