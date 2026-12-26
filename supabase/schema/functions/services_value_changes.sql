-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.services_value_changes()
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
  v_old := to_jsonb(old);
  v_new := to_jsonb(new);
  select jsonb_object_agg(c, jsonb_build_object('at', now(), 'by', auth.uid())) into v_changes
    from unnest(public.service_saved_columns()) c
   where v_new -> c is distinct from v_old -> c;
  new.value_changes := old.value_changes || coalesce(v_changes, '{}'::jsonb);
  return new;
end;
$function$
