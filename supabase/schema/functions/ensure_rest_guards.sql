-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ensure_rest_guards(p_table text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  -- one comparison answers for all businesses and for the business met last
  c_asked constant text := $c$current_setting('deskilo.at_rest', true) is distinct from '-'$c$;
  c_same constant text := $c$ and current_setting('deskilo.at_rest', true) is distinct from %s.workspace_id::text$c$;
  c_moved constant text := $c$ and (current_setting('deskilo.at_rest', true) is distinct from new.workspace_id::text or old.workspace_id is distinct from new.workspace_id)$c$;
  v_elsewhere boolean := p_table = any (public.tables_with_business_elsewhere());
  v_plain boolean := exists (select 1 from information_schema.columns c
                              where c.table_schema = 'public' and c.table_name = p_table and c.column_name = 'workspace_id');
  v_op text;
begin
  foreach v_op in array array['insert', 'update', 'delete', 'truncate'] loop
    execute format('drop trigger if exists %I on public.%I', 'zy_rest_' || v_op, p_table);
  end loop;
  if not (v_elsewhere or v_plain) or exists (select 1 from public.tables_open_at_rest() o where o.table_name = p_table) then
    return;
  end if;
  execute format('create trigger zy_rest_insert before insert on public.%I for each row when (%s) execute function public.business_rest_guard()',
                 p_table, c_asked || case when v_elsewhere then '' else format(c_same, 'new') end);
  execute format('create trigger zy_rest_update before update on public.%I for each row when (%s) execute function public.business_rest_guard()',
                 p_table, c_asked || case when v_elsewhere then '' else c_moved end);
  execute format('create trigger zy_rest_delete before delete on public.%I for each row when (%s) execute function public.business_rest_guard()',
                 p_table, c_asked || case when v_elsewhere then '' else format(c_same, 'old') end);
  execute format('create trigger zy_rest_truncate before truncate on public.%I for each statement execute function public.business_rest_guard_truncate()',
                 p_table);
end
$function$
