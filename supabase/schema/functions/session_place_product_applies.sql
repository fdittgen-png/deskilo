-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_product_applies(p_p session_entitlement_products, p_s sessions)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_p.unit = 'session' and p_p.active and p_p.price_minor > 0
     and (cardinality(coalesce(p_p.category_ids, '{}'::uuid[])) = 0
          or exists (select 1 from public.services sv where sv.workspace_id = p_s.workspace_id and sv.id = p_s.service_id
                        and sv.category_id = any (p_p.category_ids)))
     and (p_p.kind <> 'membership'
          or date_trunc('month', p_s.starts_at at time zone (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w
                                                              where w.id = p_s.workspace_id))
             = date_trunc('month', public.workspace_today(p_s.workspace_id)::timestamp))
     and (p_p.kind = 'membership' or p_p.validity_days is null
          or (select (p_s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date
                from public.workspaces w where w.id = p_s.workspace_id)
             <= public.workspace_today(p_s.workspace_id) + p_p.validity_days - 1)
$function$
