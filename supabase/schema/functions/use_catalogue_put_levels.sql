-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_put_levels(p_workspace_id uuid, p_levels jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pct int;
  v_offered int[] := '{}';
begin
  for v_pct in select distinct x::int from jsonb_array_elements_text(
                 coalesce(p_levels -> 'enabled_presets', '[]'::jsonb) || coalesce(p_levels -> 'extra_levels', '[]'::jsonb)) x
                where x ~ '^\d+$' and x::int between 1 and 100 loop
    perform public.use_catalogue_share_product(p_workspace_id, v_pct);
    v_offered := v_offered || v_pct;
  end loop;
  -- a share no longer offered stops being offered; who holds it keeps it
  update public.session_entitlement_products p set active = false
   where p.workspace_id = p_workspace_id and p.legacy ->> 'table' = 'subscription_levels' and p.active
     and not (p.share_pct = any(v_offered));
end
$function$
