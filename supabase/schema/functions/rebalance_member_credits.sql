-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rebalance_member_credits(p_member_id uuid, p_at timestamp with time zone, p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_period text;
  v_from timestamptz;
  v_to timestamptz;
  v_need int;
  v_held int;
  v_credit record;
  v_take int;
  v_excess int;
  v_use record;
  v_counted boolean;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null or coalesce(v_member.overage_policy, 'blocked') = 'payg' then
    return;
  end if;
  -- #4718 P2b: with one catalogue, the passes it holds are spent from it
  if public.use_catalogue_on(v_member.workspace_id) then
    perform public.use_catalogue_rebalance(p_member_id, p_at, p_reservation_id);
    return;
  end if;
  select timezone into v_tz from public.workspaces where id = v_member.workspace_id;
  v_period := to_char(p_at at time zone v_tz, 'YYYY-MM');
  -- #5246: the month from local midnight to local midnight, as member_month_units reads it
  v_from := to_date(v_period || '-01', 'YYYY-MM-DD')::timestamp at time zone v_tz;
  v_to := (to_date(v_period || '-01', 'YYYY-MM-DD') + make_interval(months => 1)) at time zone v_tz;

  v_need := public.member_quota_shortfall(p_member_id, p_at);
  v_held := public.member_credit_uses_in_period(p_member_id, v_from, v_to);

  if v_need > v_held then
    select exists (select 1 from public.reservations r
                    where r.id = p_reservation_id and r.member_id = p_member_id
                      and r.status in ('reserved', 'checked_in', 'completed')
                      and r.starts_at >= v_from and r.starts_at < v_to)
      into v_counted;
    if not v_counted then
      return;
    end if;
    v_take := v_need - v_held;
    for v_credit in
      select c.id,
             c.half_days - coalesce((select sum(u.half_days) from public.member_credit_uses u
                                      where u.credit_id = c.id and u.released_at is null), 0) as left_over
        from public.member_credits c
       where c.member_id = p_member_id
         and (c.expires_at is null or c.expires_at > p_at)
       order by c.expires_at nulls last, c.purchased_at
         for update of c
    loop
      exit when v_take <= 0;
      continue when v_credit.left_over <= 0;
      insert into public.member_credit_uses (workspace_id, credit_id, reservation_id, half_days)
      values (v_member.workspace_id, v_credit.id, p_reservation_id, least(v_take, v_credit.left_over))
      on conflict (reservation_id, credit_id) where released_at is null
      do update set half_days = public.member_credit_uses.half_days + excluded.half_days;
      v_take := v_take - least(v_take, v_credit.left_over);
    end loop;
    -- What is still missing is assert_member_quota's to refuse.
  elsif v_need < v_held then
    v_excess := v_held - v_need;
    for v_use in
      select u.id, u.half_days
        from public.member_credit_uses u
        join public.reservations r on r.id = u.reservation_id
       where r.member_id = p_member_id
         and u.released_at is null
         and r.starts_at >= v_from and r.starts_at < v_to
       order by (r.status in ('reserved', 'checked_in', 'completed')) asc, u.created_at desc
    loop
      exit when v_excess <= 0;
      if v_use.half_days <= v_excess then
        update public.member_credit_uses set released_at = public.business_now(v_member.workspace_id) where id = v_use.id;
        v_excess := v_excess - v_use.half_days;
      else
        update public.member_credit_uses set half_days = half_days - v_excess where id = v_use.id;
        v_excess := 0;
      end if;
    end loop;
  end if;
end $function$
