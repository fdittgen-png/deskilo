-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_fee_missing(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_first date := date_trunc('month', public.workspace_today(p_workspace_id))::date;
  v_deals boolean := public.feature_effective(p_workspace_id, 'priceNegotiations');
  v_member uuid;
  v_missing text := 'nobody_on_fee';
begin
  if not exists (select 1 from public.fee_bands b where b.workspace_id = p_workspace_id and b.fee_cents > 0) then
    return 'no_fee';
  end if;
  for v_member in
    select m.id from public.members m
     cross join lateral (select public.member_pct_in(m.id, v_first, coalesce(m.subscription_pct, 100)) as pct offset 0) share
      join public.fee_bands b on b.workspace_id = m.workspace_id and b.from_pct < share.pct and share.pct <= b.to_pct
      left join public.price_negotiations n on v_deals and n.member_id = m.id and n.status = 'active' and n.valid_from <= v_first
     where m.workspace_id = p_workspace_id and m.status in ('active', 'paused') and not m.is_owner and not m.is_kiosk
       and coalesce(n.fee_cents, b.fee_cents) > 0 and coalesce(n.discount_percent, 0) < 100
       and public.member_billable_in(m.id, to_char(v_first, 'YYYY-MM'), 'subscription')
       and not public.is_sample_record('members', m.id)
     order by m.joined_at
  loop
    v_missing := public.setup_goal_invoice_missing(p_workspace_id, v_member);
    -- done, or the seller's own details, which are the same for every member
    exit when v_missing is distinct from 'no_customer';
  end loop;
  return v_missing;
end;
$function$
