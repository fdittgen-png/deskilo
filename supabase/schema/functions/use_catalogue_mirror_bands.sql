-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_mirror_bands()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid := case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end;
begin
  update public.session_entitlement_products p
     set price_minor = coalesce((select b.fee_cents from public.fee_bands b
                                  where b.workspace_id = v_ws and p.share_pct > b.from_pct and p.share_pct <= b.to_pct limit 1), 0),
         revision = p.revision + 1
   where p.workspace_id = v_ws and p.legacy ->> 'table' = 'subscription_levels';
  return null;
end
$function$
