-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_mirror_products()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record := case when tg_op = 'DELETE' then old else new end;
  v_legacy jsonb := jsonb_build_object('table', tg_table_name, 'id', r.id::text);
begin
  if tg_op = 'DELETE' then
    -- a deleted product stops being offered; what was bought with it keeps it
    update public.session_entitlement_products set active = false
     where workspace_id = r.workspace_id and legacy ->> 'table' = tg_table_name and legacy ->> 'id' = r.id::text;
    return old;
  end if;
  perform public.use_catalogue_put_product(r.workspace_id, v_legacy, public.use_catalogue_product_row(tg_table_name, to_jsonb(new)));
  return new;
end
$function$
