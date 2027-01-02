-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_cards(p_workspace_id uuid, p_issuer_site_id uuid, p_unassigned boolean, p_to date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with late as (
    select x.day, x.left_cents, x.kind = 'meal_voucher' as voucher,
           case when x.kind = 'meal_voucher' then (select (public.setting_value(p_workspace_id, 'bank.meal_voucher_days_unpaid') #>> '{}')::int)
                else (select (public.setting_value(p_workspace_id, 'bank.card_days_unpaid') #>> '{}')::int) end as days
      from public.till_cards_left(p_workspace_id, p_to => p_to) x
     where (x.site_id = p_issuer_site_id or (x.site_id is null and p_unassigned))
  )
  select coalesce(jsonb_agg(g.finding order by g.voucher), '[]'::jsonb) from (
  select l.voucher, jsonb_build_object('reason', case when l.voucher then 'till_vouchers_unpaid' else 'till_cards_unpaid' end, 'day', min(l.day),
           'last_day', max(l.day), 'count', count(*), 'days', max(l.days), 'total_cents', sum(l.left_cents)::bigint,
           'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)) as finding
    from late l
   where l.day + l.days < public.workspace_today(p_workspace_id) and public.feature_effective(p_workspace_id, 'bankImport')
   group by l.voucher) g;
$function$
