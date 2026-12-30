-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one column with a default; three functions restated with the same parameters and the same answers. An app of the last
--  release reads the price of an agreed room as due, where an employment entered later hid it)
--
-- The price of a hired room that was agreed stays, whatever employment is entered later.
--
--   * What a room costs is agreed when it is reserved, and again when its time or room changes: session_room_hire_terms asks
--     then whether the practitioner is employed on that day, and an employee hires nothing. The row of session_room_hires in
--     force is what was agreed.
--   * The charge once the room was used, the share of a late cancelling and the list for whoever invoices take that row.
--     They asked for the employment again, so one entered after the reservation took the agreed price away.
--   * What is over and had cost nothing for that reason stays without a charge: it is marked here, once, and nothing is
--     charged for the past by surprise. A marked one follows the rule it had: it is charged only when the employment is
--     ended before its day.

-- audience: all row readers (who sees the finances; it names no person)
alter table public.session_room_hires add column if not exists employment_asked boolean not null default false;
comment on column public.session_room_hires.employment_asked is
  'Marked once, for a room that was used before agreed prices stayed and was not charged because its practitioner was employed that day: its employment is still asked before it is charged. False for every other.';

-- BEGIN UPGRADE 1530_agreed_room_price_stays.sql
do $upgrade$
begin
  -- a business at rest is marked too: it goes on one day, and its past is then not charged either
  perform set_config('deskilo.at_rest', '-', true);
  update public.session_room_hires h set employment_asked = true
    from public.session_room_reservations x
   where x.workspace_id = h.workspace_id and x.id = h.reservation_id and h.superseded_at is null
     and x.state = 'reserved' and x.ends_at <= public.business_now(x.workspace_id)
     and not exists (select 1 from public.session_room_hire_charges c where c.reservation_id = x.id)
     and public.session_room_hire_employed(h.workspace_id, h.practitioner_id, h.starts_at);
  perform set_config('deskilo.at_rest', '', true);
end
$upgrade$;
-- END UPGRADE

-- Writes what the hires that are over owe, of reservation [p_reservation_id] only when given, at the price agreed. One that
-- still waits for its approval or was cancelled owes nothing here.
-- restates 1286: 3 of 26 lines change
CREATE OR REPLACE FUNCTION public.session_room_hire_charge_due(p_workspace_id uuid, p_reservation_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_room_hire_charges (workspace_id, reservation_id, kind, customer_member_id, service_id,
    service_date, description, unit, units, unit_price_minor, amount_minor, currency)
  select h.workspace_id, h.reservation_id, 'hire', h.customer_member_id, h.service_id,
         (h.starts_at at time zone w.timezone)::date, public.session_room_hire_label(h, h.service_id),
         -- a flat price is one whole
         case when h.mode = 'flat' then 'flat' else h.unit end, case when h.mode = 'flat' then 1 else h.units end,
         case when h.mode = 'flat' then h.amount_minor else h.unit_price_minor end, h.amount_minor, h.currency
    from public.session_room_reservations x
    join public.session_room_hires h on h.reservation_id = x.id and h.superseded_at is null
    join public.workspaces w on w.id = x.workspace_id
   where x.workspace_id = p_workspace_id and (p_reservation_id is null or x.id = p_reservation_id)
     and x.state = 'reserved' and x.ends_at <= public.business_now(x.workspace_id)
     and not exists (select 1 from public.session_room_hire_charges c where c.reservation_id = x.id)
     -- what was agreed stays; only what was over before that rule still asks for the employment
     and not (h.employment_asked and public.session_room_hire_employed(x.workspace_id, h.practitioner_id, h.starts_at))
   order by x.starts_at, x.id
     -- a cancelling that began before the end is waited for, and its outcome read
     for update of x
  on conflict (reservation_id) do nothing
$function$;
revoke execute on function public.session_room_hire_charge_due(uuid, uuid) from public, anon, authenticated;

-- What member [p_me] owes for cancelling the reservation [p_r] now: the share of the price agreed, once its deadline has
-- passed and only when it is their own; else 0.
-- restates 1294: 2 of 14 lines change
CREATE OR REPLACE FUNCTION public.session_room_hire_late_due(p_r session_room_reservations, p_me uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select round(h.amount_minor * h.late_share_percent / 100.0)::bigint
      from public.session_room_hires h join public.session_practitioners p on p.id = h.practitioner_id
     where h.reservation_id = p_r.id and h.superseded_at is null and p.member_id = p_me
       -- a request costs nothing to withdraw, unless it stood before and its practitioner moved it after the deadline
       and (p_r.state = 'reserved' or p_r.hire_deadline_kept is not null) and public.business_now(p_r.workspace_id) > h.cancel_until
       and public.session_room_hire_on(p_r.workspace_id)), 0)
$function$;
revoke execute on function public.session_room_hire_late_due(public.session_room_reservations, uuid) from public, anon, authenticated;

-- The rooms reserved between [p_from] and [p_to], each with as much as the caller may read of it. Whoever invoices reads how
-- the hire of an agreed room stands: to come, due or invoiced.
-- restates 1316: 3 of 52 lines change
CREATE OR REPLACE FUNCTION public.session_room_reservations_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  -- invoices the hire of a room, and so reads what such an invoice names
  v_bills boolean := public.has_permission(p_workspace_id, 'issueInvoices') and public.feature_effective(p_workspace_id, 'sessionRoomHire');
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions')
     or not (v_any or v_bills or public.has_permission(p_workspace_id, 'viewRoster') or public.has_permission(p_workspace_id, 'reserveRooms')
             or exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.member_id = v_me)) then
    perform public.refuse('DKN01', null, 'not allowed to read the room reservations');
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a window of at most 62 days');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('room_id', x.room_id, 'room', r.name, 'held_from', lower(x.occupied),
                                        'held_until', upper(x.occupied), 'mine', o.mine)
             || case when v_any or o.mine then jsonb_build_object('reservation_id', x.id, 'state', x.state,
                  'purpose', x.purpose, 'practitioner_id', x.practitioner_id, 'practitioner', p.display_name,
                  'starts_at', x.starts_at, 'ends_at', x.ends_at, 'buffer_before_minutes', x.buffer_before_minutes,
                  'buffer_after_minutes', x.buffer_after_minutes, 'note', x.note,
                  'made_by', public.session_room_actor(x.practitioner_id, x.reserved_by),
                  'moved_by', public.session_room_actor(x.practitioner_id, x.moved_by))
                when i.hire is not null then jsonb_build_object('reservation_id', x.id, 'practitioner_id', x.practitioner_id,
                  'practitioner', p.display_name, 'starts_at', x.starts_at, 'ends_at', x.ends_at, 'hire', i.hire)
                else '{}'::jsonb end
             order by lower(x.occupied), r.name, x.id)
      from public.session_room_reservations x
      join public.session_rooms r on r.workspace_id = x.workspace_id and r.id = x.room_id
      left join public.session_practitioners p on p.workspace_id = x.workspace_id and p.id = x.practitioner_id
      cross join lateral (select coalesce(p.member_id = v_me, false) as mine) o
      -- null for a reservation that is on no invoice and will be on none
      left join lateral (
        select case when c.invoice_id is not null then 'invoiced'
                    when c.id is not null or x.ends_at <= public.business_now(p_workspace_id) then 'due'
                    else 'to_come' end as hire
          from public.session_room_hires h
          left join public.session_room_hire_charges c on c.workspace_id = h.workspace_id and c.reservation_id = h.reservation_id
         where v_bills and h.workspace_id = x.workspace_id and h.reservation_id = x.id and h.superseded_at is null
           and (c.id is not null
                or (x.state = 'reserved'
                    and not (h.employment_asked and public.session_room_hire_employed(x.workspace_id, h.practitioner_id, h.starts_at))))) i on true
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved')
       and x.occupied && tstzrange(p_from, p_to, '[)')), '[]'::jsonb);
end;
$function$;
revoke execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) to authenticated;

select public.set_deskilo_schema_version(1530);
