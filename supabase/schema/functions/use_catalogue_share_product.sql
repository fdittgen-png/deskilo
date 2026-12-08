-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_share_product(p_workspace_id uuid, p_pct integer)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.use_catalogue_put_product(p_workspace_id,
    jsonb_build_object('table', 'subscription_levels', 'id', p_pct::text),
    jsonb_build_object('kind', 'membership', 'name', p_pct::text || ' %', 'unit', 'half_day', 'quota_period', 'month',
      'quota_basis', 'share', 'share_pct', p_pct, 'fee_rule', 'share_band', 'validity_rule', 'none',
      'price_minor', coalesce((select b.fee_cents from public.fee_bands b
                                where b.workspace_id = p_workspace_id and p_pct > b.from_pct and p_pct <= b.to_pct limit 1), 0)))
$function$
