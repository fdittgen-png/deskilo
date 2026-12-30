-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_keys_reached(p_rooms uuid[])
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  k record;
  v_has boolean;
  v text[] := '{}';
begin
  for k in
    with goes as materialized (select * from public.business_records_order())
    select a.relname as child, b.relname as parent, g.condition as child_goes, p.condition as parent_goes, n.cols, n.refs, n.said
      from pg_catalog.pg_constraint c join pg_catalog.pg_class a on a.oid = c.conrelid join pg_catalog.pg_class b on b.oid = c.confrelid
      join goes g on g.table_name = a.relname join goes p on p.table_name = b.relname
      cross join lateral (select string_agg(quote_ident(x.attname), ', ' order by u.n) as cols, string_agg(quote_ident(y.attname), ', ' order by u.n) as refs,
                                 string_agg(x.attname, '+' order by u.n) as said, array_agg(x.attname::text) as names
                            from unnest(c.conkey, c.confkey) with ordinality u(k, r, n) join pg_catalog.pg_attribute x on x.attrelid = c.conrelid and x.attnum = u.k
                            join pg_catalog.pg_attribute y on y.attrelid = c.confrelid and y.attnum = u.r) n
     where c.contype = 'f' and c.confdeltype in ('c', 'n', 'd') and a.relnamespace = 'public'::regnamespace and b.relnamespace = 'public'::regnamespace
       and not ('workspace_id' = any (n.names))
       and not exists (select 1 from public.business_keys_judged() x where x.table_name = a.relname and x.column_name = any (n.names))
     order by a.relname, n.said
  loop
    execute format('select exists (select 1 from public.%I where (%s) in (select %s from public.%I where %s) and (%s) is not true)',
                   k.child, k.cols, k.refs, k.parent, k.parent_goes, k.child_goes) into v_has using p_rooms;
    if v_has then v := v || (k.child || '.' || k.said); end if;
  end loop;
  return v;
end
$function$
