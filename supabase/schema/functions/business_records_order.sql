-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_records_order()
 RETURNS TABLE(place integer, table_name text, condition text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_left text[] := array(select t.relname::text from pg_catalog.pg_class t left join public.business_records_judged() j on j.table_name = t.relname
                          where t.relnamespace = 'public'::regnamespace and t.relkind in ('r', 'p') and not t.relispartition
                            and (j.table_name is null or j.condition is not null) order by 1);
  v_child text[];
  v_parent text[];
  v_next text[];
begin
  place := 0;
  select array_agg(k.c), array_agg(k.p) into v_child, v_parent
    from (select distinct a.relname::text as c, b.relname::text as p from pg_catalog.pg_constraint x
            join pg_catalog.pg_class a on a.oid = x.conrelid join pg_catalog.pg_class b on b.oid = x.confrelid
           where x.contype = 'f' and a.relnamespace = 'public'::regnamespace and b.relnamespace = 'public'::regnamespace and a.oid <> b.oid) k;
  while cardinality(v_left) > 0 loop
    v_next := array(select l from unnest(v_left) l
                     where l not in (select k.p from unnest(v_child, v_parent) k(c, p) where k.c in (select unnest(v_left))) order by l);
    if v_next = '{}' then
      v_next := array(select k.p from unnest(v_child, v_parent) k(c, p) where k.c in (select unnest(v_left)) and k.p in (select unnest(v_left))
                       group by k.p order by count(*), k.p limit 1);
    end if;
    return query select place + n::integer, l, coalesce(j.condition, 'workspace_id = any ($1)')
                   from unnest(v_next) with ordinality u(l, n) left join public.business_records_judged() j on j.table_name = l;
    place := place + cardinality(v_next);
    v_left := array(select l from unnest(v_left) l where l not in (select unnest(v_next)));
  end loop;
end
$function$
