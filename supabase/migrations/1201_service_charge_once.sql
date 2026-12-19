-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function; the command list of command_request grows by one; request_quota_extension's month check
-- narrowed to the months the app already sends; record_service_charge kept as it is for released apps)
--
-- #5143 -- a service charge is filed once, at the price shown. record_service_charge filed a new pending charge on
-- every call and priced it alone. Now:
--   * record_service_charge_v1: the same charge, once per request id (command_request_begin / _end, 1087). The same
--     id again answers the first event, marked replayed; the same id with another service, quantity, period or price
--     is refused (DKG30) and files nothing. It answers the event id and the unit price filed.
--   * the price the person saw is sent as p_expected_unit_cents: a unit price that is no longer it (a deal that began
--     or ended, a catalogue change) is refused (DK409, detail field "price" with the unit price that applies) and files
--     nothing, so a charge never lands at a price nobody was shown.
--   * the period is a month, 01 to 12 (DKG11, detail field "period"); request_quota_extension takes the same months.
-- Who may: as record_service_charge, asked before the request is looked up. Refusals: DKN01 not a member, or another
-- member's charge without the right; DKG30 a request id that holds another request; DKG11 a missing request id or a
-- period that is not a month; DK409 the unit price is not the one shown. An app of the last release keeps calling
-- record_service_charge, which is unchanged.

-- the command's name joins the ones a request id is kept for (restates 1110's list)
alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book', 'service_charge'));

create or replace function public.record_service_charge_v1(
  p_workspace_id uuid, p_request_id uuid, p_subject_member_id uuid, p_service_id uuid, p_quantity integer,
  p_period text, p_expected_unit_cents integer
) returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_actor public.members;
  v_unit int;
  v_id uuid;
begin
  -- who may, before the request is looked up
  select * into v_actor from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if v_actor.id <> p_subject_member_id and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'manageServices')) then
    raise exception 'only admins may add services for other members' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'service_charge',
    md5(jsonb_build_array(auth.uid(), p_subject_member_id, p_service_id, p_quantity, p_period,
                          p_expected_unit_cents)::text));
  if v_done is not null then return v_done; end if;
  if p_period is null or p_period !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be a month YYYY-MM');
  end if;
  -- the unit price record_service_charge files, compared with the one shown
  select coalesce(public.negotiated_item_price(p_subject_member_id, 'services', s.id), s.price_cents) into v_unit
    from public.services s
   where s.id = p_service_id and s.workspace_id = p_workspace_id;
  if v_unit is not null and v_unit is distinct from p_expected_unit_cents then
    -- (raised here: refuse() takes the lettered DK codes only)
    raise exception 'the unit price is not the one shown' using errcode = 'DK409',
      detail = jsonb_build_object('field', 'price', 'unit_cents', v_unit)::text;
  end if;
  v_id := public.record_service_charge(p_workspace_id, p_subject_member_id, p_service_id, p_quantity, p_period);
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', v_id, 'unit_cents', v_unit));
end;
$fn$;
revoke execute on function public.record_service_charge_v1(uuid, uuid, uuid, uuid, integer, text, integer) from public, anon;
grant execute on function public.record_service_charge_v1(uuid, uuid, uuid, uuid, integer, text, integer) to authenticated;

-- a quota extension asks for a month, 01 to 12, as a service charge does; its refusals name their codes (the rest as
-- before)
-- restates 0031
create or replace function public.request_quota_extension(p_workspace_id uuid, p_period text, p_half_days integer)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_member public.members;
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if p_period is null or p_period !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'period must be YYYY-MM' using errcode = 'DKG11', detail = '{"field": "period", "reason": "not_a_month"}';
  end if;
  if p_half_days is null or p_half_days < 1 or p_half_days > 100 then
    raise exception 'half_days must be between 1 and 100' using errcode = 'DKG11',
      detail = '{"field": "half_days", "reason": "out_of_range"}';
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'quota', 'submitted', v_member.id, v_member.id,
    jsonb_build_object('period', p_period, 'half_days', p_half_days),
    'pending'
  )
  returning id into v_id;
  return v_id;
end;
$fn$;
revoke execute on function public.request_quota_extension(uuid, text, integer) from public, anon;
grant execute on function public.request_quota_extension(uuid, text, integer) to authenticated;

select public.set_deskilo_schema_version(1201);
