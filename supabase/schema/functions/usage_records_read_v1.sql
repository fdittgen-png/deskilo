-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.usage_records_read_v1(p_workspace_id uuid, p_period text, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_tz text;
  v_rows jsonb;
  v_unprepared int;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.* into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me.id is null then raise exception 'not a member'; end if;
  if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
    raise exception 'invalid period';
  end if;

  select coalesce(jsonb_agg(to_jsonb(u) order by u.reserved_from desc), '[]'::jsonb)
    into v_rows
    from public.usage_records u
   where u.workspace_id = p_workspace_id
     and u.period = p_period
     and (p_member_id is null or u.member_id = any (public.member_records(p_member_id)))
     and (u.member_id = v_me.id or public.may_view_member_finances(u.member_id));

  select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  -- The bookings `ensure_usage_records` would look at, visible to this person
  -- and without a record. Some of them count for nothing (an outside-hours
  -- booking that rides free) and stay unrecorded after preparation: the figure
  -- is an upper bound, which is the honest side to err on.
  select count(*)::int into v_unprepared
    from public.reservations r
   where r.workspace_id = p_workspace_id
     and r.ends_at < (select public.business_now(p_workspace_id))
     and r.status in ('reserved', 'checked_in', 'completed')
     and to_char(r.starts_at at time zone v_tz, 'YYYY-MM') = p_period
     and (p_member_id is null or r.member_id = any (public.member_records(p_member_id)))
     and (r.member_id = v_me.id or public.may_view_member_finances(r.member_id))
     and not exists (select 1 from public.usage_records u where u.reservation_id = r.id);

  return jsonb_build_object(
    'records', v_rows,
    'coverage', jsonb_build_object(
      'period', p_period,
      'complete', v_unprepared = 0,
      'unprepared_reservations', v_unprepared));
end;
$function$
