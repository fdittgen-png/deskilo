-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_places_fill(p_move uuid, p_old uuid, p_who uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v record;
  v_one record;
  v_sql text;
begin
  for v in select l.table_name, l.column_name, l.key_name, l.belongs, x.workspace_id
             from public.business_move_people_columns() l
             join (select distinct p.workspace_id, p.table_name, p.column_name from public.moved_people_places p
                    where p.move_id = p_move and p.old_user_id = p_old) x on x.table_name = l.table_name and x.column_name = l.column_name
            where l.how = 'fills' order by 1, 2, 5 loop
    v_sql := format('update public.%1$I t set %2$I = $2 where t.%2$I is null and (%3$s) and t.%4$I::text = any ($3)',
                    v.table_name, v.column_name, v.belongs, v.key_name);
    begin
      execute v_sql using v.workspace_id, p_who, array(select p.record ->> v.key_name from public.moved_people_places p
        where p.move_id = p_move and p.workspace_id = v.workspace_id and p.old_user_id = p_old and p.table_name = v.table_name and p.column_name = v.column_name);
    exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
      -- one row was refused and took the others along: each by itself
      for v_one in select p.record ->> v.key_name as id from public.moved_people_places p
                    where p.move_id = p_move and p.workspace_id = v.workspace_id and p.old_user_id = p_old
                      and p.table_name = v.table_name and p.column_name = v.column_name loop
        begin
          execute v_sql using v.workspace_id, p_who, array[v_one.id];
        exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
        end;
      end loop;
    end;
  end loop;
end
$function$
