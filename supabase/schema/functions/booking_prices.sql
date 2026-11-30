-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.booking_prices(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(reservation_id uuid, member_id uuid, kind text, amount_cents integer, currency text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_all boolean;
  v_me uuid;
  v_currency text;
  v_rules jsonb;
  v_tz text;
  v_r public.reservations;
  v_month text;
  v_extra jsonb := '{}'::jsonb;
  v_key text;
begin
  if not public.is_member_of(p_workspace_id) then
    raise exception 'not a member of this workspace' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to <= p_from then
    raise exception 'a period ends after it starts' using errcode = '22023';
  end if;
  v_all := p_workspace_id in (select public.workspaces_permitting(array['viewFinances']));
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = (select auth.uid()) limit 1;
  select w.currency_code, w.booking_rules, coalesce(nullif(w.timezone, ''), 'UTC')
    into v_currency, v_rules, v_tz
    from public.workspaces w where w.id = p_workspace_id;

  -- #3967 -- every member-month of the period's bookings, read in one pass
  -- (member_months_extra_half_days) instead of one statement per member.
  with c as (
    select distinct r.member_id as m, to_char(r.starts_at at time zone v_tz, 'YYYY-MM') as p
      from public.reservations r
     where r.workspace_id = p_workspace_id
       and r.status in ('reserved', 'checked_in', 'completed')
       and r.starts_at < p_to and r.ends_at > p_from
       and (v_all or r.member_id = v_me)
       and r.member_id is not null
  )
  select coalesce(jsonb_object_agg(x.member_id::text || '/' || x.period, x.extra_half_days), '{}'::jsonb)
    into v_extra
    from public.member_months_extra_half_days(p_workspace_id,
           array(select c.m from c order by c.m, c.p), array(select c.p from c order by c.m, c.p)) x;

  for v_r in
    select r.* from public.reservations r
     where r.workspace_id = p_workspace_id
       and r.status in ('reserved', 'checked_in', 'completed')
       and r.starts_at < p_to and r.ends_at > p_from
       and (v_all or r.member_id = v_me)
     order by r.starts_at, r.id
  loop
    reservation_id := v_r.id;
    member_id := v_r.member_id;
    amount_cents := null;
    currency := null;
    select c.amount_cents into amount_cents from public.reservation_charges c
     where c.reservation_id = v_r.id and c.reversed_at is null;
    if amount_cents is not null then
      kind := 'charge';
      currency := v_currency;
    elsif exists (select 1 from public.guest_passes p
                   where p.workspace_id = p_workspace_id and p.revoked_at is null
                     and v_r.id = any(p.reservation_ids)) then
      kind := 'pass';
    elsif exists (select 1 from public.member_credit_uses u
                   where u.reservation_id = v_r.id and u.released_at is null) then
      kind := 'carnet';
    elsif not (public.reservation_counts_for_usage(v_r, v_rules, v_tz)
               and public.reservation_uses_seat_quota(v_r)) then
      kind := 'free';
    else
      -- the member's month: its extra half-days, read before the loop
      v_month := to_char(v_r.starts_at at time zone v_tz, 'YYYY-MM');
      v_key := v_r.member_id::text || '/' || v_month;
      kind := case when coalesce((v_extra ->> v_key)::int, 0) > 0 then 'overage' else 'subscription' end;
    end if;
    return next;
  end loop;
end;
$function$
