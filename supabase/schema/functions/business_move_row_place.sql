-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_row_place(p_row moved_rows_waiting, p_who uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_list record;
  v_record jsonb := p_row.record;
  v_other record;
  v_person record;
  v_names text; v_values text; v_key text;
  v_placed jsonb;
  v_good boolean;
  v_how text := 'refused';
  v_child public.moved_rows_waiting;
begin
  select * into v_list from public.business_move_people_columns() l where l.table_name = p_row.table_name and l.how = 'waits';
  if found then
    if 'workspace_id' = any (v_list.columns) then v_record := v_record || jsonb_build_object('workspace_id', p_row.workspace_id); end if;
    if v_list.column_name is not null then v_record := v_record || jsonb_build_object(v_list.column_name, p_who); end if;
    -- another person of the old server in the same row: the account here, or empty and noted like any other place
    for v_other in select l.column_name from public.business_move_people_columns() l
                    where l.table_name = p_row.table_name and l.how = 'fills' and v_record ->> l.column_name is not null loop
      select * into v_person from public.business_move_person(array[p_row.workspace_id], (v_record ->> v_other.column_name)::uuid);
      if v_person.account is null and v_person.last_move is not null then
        insert into public.moved_people_places (move_id, workspace_id, table_name, record, column_name, old_user_id)
        values (v_person.last_move, p_row.workspace_id, p_row.table_name, jsonb_build_object('id', v_record -> 'id'), v_other.column_name, v_person.last_old)
        on conflict do nothing;
      end if;
      v_record := v_record || jsonb_build_object(v_other.column_name, v_person.account);
    end loop;
    -- the values lie as the copy wrote them, as text, and each becomes the type of its column
    select string_agg(format('%I', a.attname), ', ' order by a.attnum),
           string_agg(format('($1 ->> %L)::%s', a.attname, format_type(a.atttypid, a.atttypmod)), ', ' order by a.attnum) into v_names, v_values
      from pg_catalog.pg_attribute a
     where a.attrelid = format('public.%I', p_row.table_name)::regclass and a.attnum > 0 and not a.attisdropped
       and a.attname = any (v_list.columns) and v_record ? a.attname::text;
    select string_agg(format('%L, t.%I', a.attname, a.attname), ', ') into v_key
      from pg_catalog.pg_index i join pg_catalog.pg_attribute a on a.attrelid = i.indrelid and a.attnum = any (i.indkey)
     where i.indrelid = format('public.%I', p_row.table_name)::regclass and i.indisprimary;
    begin
      execute format('insert into public.%I as t (%s) select %s on conflict do nothing returning jsonb_build_object(%s), (%s)',
                     p_row.table_name, v_names, v_values, v_key, replace(v_list.belongs, '$1', '$2'))
        into v_placed, v_good using v_record, p_row.workspace_id;
      if v_placed is null then
        v_how := 'theirs';
      elsif v_good then
        v_how := 'placed';
      else
        v_placed := null;
        perform public.refuse('DKR35', jsonb_build_object('reason', 'foreign'), 'the row names a record of another business');
      end if;
    exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
      -- what the row itself is refused for, each a whole class: its values, its keys, a rule of the table. Anything else ends the call.
    end;
  end if;
  update public.moved_rows_waiting set done_at = now(), done_how = v_how, record = coalesce(v_placed, record) where id = p_row.id;
  -- the rows behind this one come with it, in their order, or stay as they are
  if v_how = 'placed' then
    for v_child in select c.* from public.moved_rows_waiting c join public.business_move_people_columns() l on l.table_name = c.table_name and l.how = 'waits'
                    where c.move_id = p_row.move_id and c.workspace_id = p_row.workspace_id and c.done_at is null and l.behind = p_row.table_name
                      and c.record ->> l.behind_column = v_placed ->> 'id'
                    order by length(c.record ->> 'id'), c.record ->> 'id' loop
      perform public.business_move_row_place(v_child, p_who);
    end loop;
  end if;
  return v_how;
end
$function$
