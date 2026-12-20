-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_take(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_use public.session_entitlement_uses;
  v_booking public.session_bookings;
  v_day date;
  v_category uuid;
  v_e public.session_entitlements;
  v_id uuid;
  v_used int;
  v_hours int;
  v_units int;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used';
  if v_use.id is not null then
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_use.entitlement_id, 'replayed', true);
  end if;
  select * into v_booking from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id for update;
  if v_booking.id is null then
    perform public.refuse('DKO03', '{"reason": "booking_unknown"}'::jsonb, 'no such booking');
  end if;
  -- the session's date in the business's time zone, its service's category, and (the catalogue on) its hours
  select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, sv.category_id,
         case when public.use_catalogue_on(p_workspace_id)
              then greatest(coalesce(public.price_units_in('hour', s.starts_at, s.ends_at, p_workspace_id), 1), 1) end
    into v_day, v_category, v_hours
    from public.sessions s
    join public.workspaces w on w.id = s.workspace_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where s.workspace_id = p_workspace_id and s.id = v_booking.session_id;
  -- the applicable entitlements, the one that expires first then the oldest; each locked, then judged again under its lock
  for v_id in
    select e.id from public.session_entitlements e
     where e.workspace_id = p_workspace_id and e.member_id = v_booking.member_id and e.state = 'active'
       and (e.unit = 'session' or (v_hours is not null and e.unit = 'hour'))
       and e.valid_from <= v_day and (e.valid_until is null or e.valid_until >= v_day)
       and (jsonb_array_length(coalesce(e.product -> 'category_ids', '[]'::jsonb)) = 0
            or (v_category is not null and e.product -> 'category_ids' ? v_category::text))
       and not exists (select 1 from public.session_entitlement_freezes f
                        where f.entitlement_id = e.id and v_day between f.from_date and f.to_date)
       -- a pass sold for a class place is used only once that place is paid
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid')
     order by e.valid_until nulls last, e.created_datetime, e.id
  loop
    select * into v_e from public.session_entitlements e where e.id = v_id and e.state = 'active' for update;
    continue when v_e.id is null;
    v_units := case when v_e.unit = 'hour' then v_hours else 1 end;
    if v_e.sessions_left is not null then
      continue when v_e.sessions_left < v_units;
    elsif (v_e.product ->> 'quota') is not null then
      select coalesce(sum(u.units), 0)::int into v_used from public.session_entitlement_uses u
       where u.entitlement_id = v_e.id and u.state = 'used'
         and date_trunc(v_e.product ->> 'quota_period', u.period_date) = date_trunc(v_e.product ->> 'quota_period', v_day);
      continue when v_used + v_units > (v_e.product ->> 'quota')::int;
    end if;
    update public.session_entitlements set sessions_left = sessions_left - v_units where id = v_e.id and sessions_left is not null;
    insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units)
    values (p_workspace_id, v_e.id, p_booking_id, v_day, v_units)
    returning * into v_use;
    update public.session_bookings set paid_kind = 'session_entitlement', paid_ref = v_use.id where id = p_booking_id;
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_e.id, 'replayed', false);
  end loop;
  perform public.refuse('DKO03', jsonb_build_object('reason', 'nothing_to_take', 'period_date', v_day),
    'the person holds nothing that pays for this session');
end;
$function$
