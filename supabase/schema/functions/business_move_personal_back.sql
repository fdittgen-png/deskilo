-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_personal_back(p_move uuid, p_old uuid, p_who uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v record; v_columns text; v_where text; v_record jsonb; v_other record;
begin
  -- the rows behind another one first
  for v in select w.id, w.workspace_id, w.table_name, w.record, w.done_how, l.column_name, l.columns, l.belongs, l.behind, l.behind_column,
                   (select b.column_name from public.business_move_people_columns() b where b.table_name = l.behind and b.how = 'waits') as behind_person
             from public.moved_rows_waiting w join public.business_move_people_columns() l on l.table_name = w.table_name and l.how = 'waits'
            where w.move_id = p_move and w.old_user_id = p_old and w.done_at is not null order by (l.behind is not null) desc, w.id loop
    v_record := null;
    if v.done_how = 'placed' then
      select string_agg(format('%L, t.%I::text', c, c), ', ') into v_columns from unnest(v.columns) c where c <> 'workspace_id' and c is distinct from v.column_name;
      select string_agg(format('t.%I::text = $2 ->> %L', k, k), ' and ') into v_where
        from pg_catalog.pg_index i join pg_catalog.pg_attribute a on a.attrelid = i.indrelid and a.attnum = any (i.indkey), lateral (select a.attname as k) n
       where i.indrelid = format('public.%I', v.table_name)::regclass and i.indisprimary;
      v_where := v_where || format(' and (%s) and ', v.belongs)
        || case when v.column_name is not null then format('t.%I = $3', v.column_name)
                else format('exists (select 1 from public.%I b where b.id = t.%I and b.%I = $3)', v.behind, v.behind_column, v.behind_person) end;
      begin
        execute format('delete from public.%I t where %s returning jsonb_build_object(%s)', v.table_name, v_where, coalesce(v_columns, '')) into v_record using v.workspace_id, v.record, p_who;
      exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
        v_record := null;
      end;
      continue when v_record is null;
      -- whoever else it names goes back to the sign-in of the old server, as the copy wrote it
      for v_other in select l.column_name, p.old_user_id from public.business_move_people_columns() l join public.moved_people p
                         on p.move_id = p_move and p.workspace_id = v.workspace_id and p.new_user_id::text = v_record ->> l.column_name
                      where l.table_name = v.table_name and l.how = 'fills' loop
        v_record := v_record || jsonb_build_object(v_other.column_name, v_other.old_user_id);
      end loop;
    end if;
    update public.moved_rows_waiting set done_at = null, done_how = null, record = coalesce(v_record, record) where id = v.id;
  end loop;
  for v in select l.table_name, l.column_name, l.key_name, l.belongs, p.workspace_id, p.record ->> l.key_name as id
             from public.moved_people_places p join public.business_move_people_columns() l
               on l.table_name = p.table_name and l.column_name = p.column_name and l.how = 'fills'
            where p.move_id = p_move and p.old_user_id = p_old loop
    begin
      execute format('update public.%1$I t set %2$I = null where t.%2$I = $2 and (%3$s) and t.%4$I::text = $3', v.table_name, v.column_name, v.belongs, v.key_name)
        using v.workspace_id, p_who, v.id;
    exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
      -- the table takes no change of this row: it keeps the name, as history does
    end;
  end loop;
end
$function$
