-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.services_stock_ledger_after()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.stock is not null and new.stock > 0
     and public.feature_effective(new.workspace_id, 'stockManagement') then
    perform public.stock_apply_lines(new.workspace_id, public.stock_count_actor(new.workspace_id), gen_random_uuid(), jsonb_build_array(jsonb_build_object(
        'item_id', new.id, 'from', public.stock_place(new.workspace_id, 'opening'), 'to', public.stock_place(new.workspace_id, 'warehouse'),
        'quantity', new.stock::text)), 'opening', public.business_now(new.workspace_id), '{}'::jsonb, 'open');
  end if;
  return null;
end;
$function$
