-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.default_tariff_of(p_member_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select jsonb_build_object('fee_cents', b.fee_cents, 'overage_fee_cents', b.overage_fee_cents)
       from public.members m
       cross join lateral (select public.member_pct_in(m.id,
              date_trunc('month', public.workspace_today(m.workspace_id))::date,
              coalesce(m.subscription_pct, 100)) as pct) s
       join public.fee_bands b on b.workspace_id = m.workspace_id
        and b.from_pct < s.pct and s.pct <= b.to_pct
      where m.id = p_member_id
        and public.is_member_of(m.workspace_id)
      limit 1), jsonb_build_object('fee_cents', 0, 'overage_fee_cents', 0));
$function$
