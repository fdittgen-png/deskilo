-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.joining_plan(p_workspace_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_share int;
  v_fee bigint;
  v_deal boolean := false;
begin
  if not public.feature_effective(p_workspace_id, 'moneyTab') then return '{}'::jsonb; end if;
  select m.subscription_pct into v_share from public.members m
   where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status <> 'exited';
  if v_share is not null then
    v_deal := public.feature_effective(p_workspace_id, 'priceNegotiations')
      and (public.member_deal_in(p_member_id, date_trunc('month', public.workspace_today(p_workspace_id))::date)).id is not null;
  end if;
  v_share := coalesce(v_share, public.new_member_share(p_workspace_id));
  v_fee := public.plan_month_fee(p_workspace_id, v_share);
  if coalesce(v_fee, 0) = 0 then return '{}'::jsonb; end if;
  if v_deal then return jsonb_build_object('plan_pct', v_share); end if;
  return jsonb_build_object('plan_pct', v_share, 'plan_month_minor', v_fee,
    'currency_code', (select w.currency_code from public.workspaces w where w.id = p_workspace_id));
end;
$function$
