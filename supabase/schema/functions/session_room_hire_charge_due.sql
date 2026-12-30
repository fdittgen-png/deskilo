-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
$function$
