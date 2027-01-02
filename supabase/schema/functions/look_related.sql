-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_related(p_workspace_id uuid)
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_found uuid[];
  v_out uuid[] := '{}';
  r record;
begin
  for r in select c.relname::text as name, array_agg(a.attname::text) as columns
             from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped and a.atttypid = 'uuid'::regtype
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attname ~ '(workspace|business)_id$'
              and c.relname not in ('shown_businesses', 'business_names_kept')
            group by c.relname having count(*) > 1 order by c.relname loop
    execute format('select array_agg(distinct x) from public.%I t cross join lateral unnest(array[%s]) x where $1 in (%s) and x <> $1', r.name,
                   (select string_agg(format('t.%I', q), ', ') from unnest(r.columns) q), (select string_agg(format('t.%I', q), ', ') from unnest(r.columns) q))
      into v_found using p_workspace_id;
    v_out := v_out || coalesce(v_found, '{}');
  end loop;
  -- a supplier or a customer written down by hand under the name of a business of this server names it just as well
  v_out := v_out || array(select w.id from public.workspaces w
                           where w.id <> p_workspace_id and lower(btrim(w.name)) in (
                             select lower(btrim(s.name)) from public.suppliers s where s.workspace_id = p_workspace_id
                             union select lower(btrim(b.company)) from public.billing_parties b where b.workspace_id = p_workspace_id and b.company <> ''));
  return array(select distinct x from unnest(v_out) x join public.workspaces w on w.id = x order by x);
end
$function$
