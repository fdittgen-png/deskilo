-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.assert_member_quota(p_member_id uuid, p_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_open int[];
  v_pct int;
  v_period text;
  v_month_first date;
  v_period_start timestamptz;
  v_period_end timestamptz;
  v_open_days int;
  v_included int;
  v_ext int;
  v_used int;
  -- #446 working hours
  v_rules jsonb;
  v_gran text;
  v_bound int;
  v_half_minutes numeric;
begin
  select * into v_member from public.members where id = p_member_id;
  -- #5157: the units used, included and extended of the month come from one calculation (member_month_units),
  -- the one the statement reads too
  v_period := to_char(p_at at time zone (select w.timezone from public.workspaces w where w.id = v_member.workspace_id),
                      'YYYY-MM');
  -- an owner without a plan in the month of the booking takes their own places freely: there is no allowance to use up
  if (v_member.is_owner or v_member.co_owner = 'active')
     and public.member_pct_in(p_member_id, to_date(v_period || '-01', 'YYYY-MM-DD'), coalesce(v_member.subscription_pct, 100)) = 0 then
    return;
  end if;
  select q.period_start, q.period_end, q.included_units, q.extended_units, q.used_units
    into v_period_start, v_period_end, v_included, v_ext, v_used
    from public.member_month_units(p_member_id, v_period) q;

  if v_used > v_included + v_ext + public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end) then
    -- pay-as-you-go members may go over; the overage bills at the band rate
    if coalesce(v_member.overage_policy, 'blocked') = 'payg' then
      return;
    end if;
    -- the client pins the substring 'half-day quota' of this message
    raise exception 'half-day quota exceeded — request additional half-days' using errcode = 'DKK02';
  end if;
end;
$function$
