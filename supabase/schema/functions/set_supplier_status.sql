-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_supplier_status(p_supplier_id uuid, p_status text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
begin
  select workspace_id into v_ws from public.suppliers where id = p_supplier_id;
  if v_ws is null then raise exception 'unknown supplier'; end if;
  perform public.supplier_guard(v_ws);
  if p_status not in ('active', 'archived') then raise exception 'unknown supplier status'; end if;
  update public.suppliers set status = p_status where id = p_supplier_id;
end;
$function$
