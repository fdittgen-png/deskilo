-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_rebalance(p_member_id uuid, p_at timestamp with time zone, p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_month date;
  v_from timestamptz;
  v_to timestamptz;
  v_day date;
  v_need int;
  v_held int;
  v_take int;
  v_n int;
  v_excess int;
  v_e public.session_entitlements;
  v_use public.session_entitlement_uses;
begin
  select * into v_member from public.members where id = p_member_id;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = v_member.workspace_id;
  v_month := date_trunc('month', p_at at time zone v_tz)::date;
  v_from := v_month::timestamp at time zone v_tz;
  v_to := (v_month + make_interval(months => 1))::timestamp at time zone v_tz;

  v_need := public.member_quota_shortfall(p_member_id, p_at);
  v_held := public.member_credit_uses_in_period(p_member_id, v_from, v_to);

  if v_need > v_held then
    select (r.starts_at at time zone v_tz)::date into v_day
      from public.reservations r
     where r.id = p_reservation_id and r.member_id = p_member_id
       and r.status in ('reserved', 'checked_in', 'completed')
       and r.starts_at >= v_from and r.starts_at < v_to;
    if v_day is null then
      return;
    end if;
    v_take := v_need - v_held;
    for v_e in
      select e.* from public.session_entitlements e
       where e.workspace_id = v_member.workspace_id and e.member_id = p_member_id
         and e.state = 'active' and e.unit = 'half_day' and e.sessions_left > 0
         and coalesce(e.legacy ->> 'table', '') not in ('quota_extensions', 'guest_passes', 'members')
         and (e.valid_until is null or e.valid_until >= (p_at at time zone v_tz)::date)
       order by e.valid_until nulls last, e.valid_from, e.created_datetime, e.id
         for update of e
    loop
      exit when v_take <= 0;
      v_n := least(v_take, v_e.sessions_left);
      if v_e.legacy ->> 'table' = 'member_credits' then
        perform public.use_catalogue_spend_credit(v_e, p_reservation_id, v_day, v_n);
      else
        insert into public.session_entitlement_uses
          (workspace_id, entitlement_id, reservation_id, units, period_date, state)
        values (v_e.workspace_id, v_e.id, p_reservation_id, v_n, v_day, 'used');
        update public.session_entitlements set sessions_left = sessions_left - v_n where id = v_e.id;
      end if;
      v_take := v_take - v_n;
    end loop;
    -- What is still missing is assert_member_quota's to refuse.
  elsif v_need < v_held then
    v_excess := v_held - v_need;
    for v_use in
      select u.* from public.session_entitlement_uses u
        join public.reservations r on r.id = u.reservation_id
       where r.member_id = p_member_id and u.state = 'used'
         and r.starts_at >= v_from and r.starts_at < v_to
       order by (r.status in ('reserved', 'checked_in', 'completed')) asc, u.created_datetime desc, u.id desc
    loop
      exit when v_excess <= 0;
      v_excess := v_excess - public.use_catalogue_give_back(v_use, v_excess);
    end loop;
  end if;
end
$function$
