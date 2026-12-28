-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_value_changes()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old jsonb;
  v_new jsonb;
  v_changes jsonb;
begin
  if tg_op = 'INSERT' then
    new.value_changes := '{}'::jsonb;
    return new;
  end if;
  if tg_table_name = 'suppliers' then
    v_old := public.supplier_compared(to_jsonb(old));
    v_new := public.supplier_compared(to_jsonb(new));
  else
    v_old := public.supplier_contact_compared(to_jsonb(old));
    v_new := public.supplier_contact_compared(to_jsonb(new));
  end if;
  select jsonb_object_agg(e.key, jsonb_build_object('at', now(), 'by', auth.uid())) into v_changes
    from jsonb_each(v_new) e
   where e.value is distinct from v_old -> e.key;
  new.value_changes := old.value_changes || coalesce(v_changes, '{}'::jsonb);
  return new;
end;
$function$
