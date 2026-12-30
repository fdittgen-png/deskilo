-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_records_triggers_off(p_table text, p_holding text[])
 RETURNS text[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  t record;
  v_on text[] := '{}';
begin
  for t in
    with recursive reached(oid) as (
      select format('public.%I', p_table)::regclass::oid
      union
      select k.conrelid from pg_catalog.pg_constraint k join reached r on r.oid = k.confrelid where k.contype = 'f' and k.confdeltype in ('c', 'n', 'd'))
    select c.relname, g.tgname
      from reached r join pg_catalog.pg_class c on c.oid = r.oid and c.relnamespace = 'public'::regnamespace
      join pg_catalog.pg_trigger g on g.tgrelid = c.oid and not g.tgisinternal and g.tgenabled = 'O'
     where c.relname = p_table or c.relname = any (p_holding)
     order by c.relname, g.tgname
  loop
    execute format('alter table public.%I disable trigger %I', t.relname, t.tgname);
    v_on := v_on || format('alter table public.%I enable trigger %I', t.relname, t.tgname);
  end loop;
  return v_on;
end
$function$
