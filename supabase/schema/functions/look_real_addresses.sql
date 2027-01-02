-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_real_addresses(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_address constant text := '[a-z0-9._%+''-]+@[a-z0-9-]+(?:\.[a-z0-9-]+)+';
  c_holds constant text := 'select count(*) from public.%I t where %s and position(''@'' in to_jsonb(t)::text) > 0 and exists ('
    'select 1 from regexp_matches(to_jsonb(t)::text, $2, ''gi'') m where not public.look_made_up_address(m[1]))';
  v_where text;
  v_count bigint;
  v_out jsonb := '[]';
  r record;
begin
  for r in select c.relname::text as name,
                  exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped) as own,
                  (select string_agg(format('exists (select 1 from %s p where p.%I = t.%I and p.workspace_id = $1)', k.confrelid::regclass, f.attname, a.attname), ' or ')
                     from pg_constraint k
                     join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
                     join pg_attribute f on f.attrelid = k.confrelid and f.attnum = k.confkey[1]
                     join pg_attribute w on w.attrelid = k.confrelid and w.attname = 'workspace_id' and not w.attisdropped
                    where k.conrelid = c.oid and k.contype = 'f' and array_length(k.conkey, 1) = 1) as parent
             from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname <> 'workspaces'
            order by c.relname loop
    v_where := case when r.own then 't.workspace_id = $1' else '(' || r.parent || ')' end;
    continue when v_where is null;
    execute format(c_holds, r.name, v_where) into v_count using p_workspace_id, '(' || c_address || ')';
    if v_count > 0 then v_out := v_out || jsonb_build_object('table', r.name, 'count', v_count); end if;
  end loop;
  execute format(c_holds, 'workspaces', 't.id = $1') into v_count using p_workspace_id, '(' || c_address || ')';
  if v_count > 0 then v_out := v_out || jsonb_build_object('table', 'workspaces', 'count', v_count); end if;
  execute format(c_holds, 'profiles', 't.id in (select m.user_id from public.members m where m.workspace_id = $1)') into v_count
    using p_workspace_id, '(' || c_address || ')';
  if v_count > 0 then v_out := v_out || jsonb_build_object('table', 'profiles', 'count', v_count); end if;
  select count(*) into v_count from public.members m join auth.users u on u.id = m.user_id
   where m.workspace_id = p_workspace_id and coalesce(u.email, '') <> '' and not public.look_made_up_address(u.email);
  if v_count > 0 then v_out := v_out || jsonb_build_object('table', 'sign_in', 'count', v_count); end if;
  return v_out;
end
$function$
