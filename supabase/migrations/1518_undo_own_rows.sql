-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one internal function takes back less; no answer changes)
--
-- When the owner ends a membership that somebody took by mistake, the rows that came with it go back to waiting. Each is told by the
-- whole key of its table, as a row of this business and of this person: the note of the copy alone takes nothing away.

do $patch$
declare
  v text := pg_get_functiondef('public.business_move_personal_back(uuid, uuid, uuid)'::regprocedure);
  v_pairs text[] := array[
    [$a$w.done_how, l.column_name, l.columns
$a$, $a$w.done_how, l.column_name, l.columns, l.belongs, l.behind, l.behind_column,
                   (select b.column_name from public.business_move_people_columns() b where b.table_name = l.behind and b.how = 'waits') as behind_person
$a$],
    [$a$into v_where from jsonb_object_keys(v.record) k;$a$, $a$into v_where
        from pg_catalog.pg_index i join pg_catalog.pg_attribute a on a.attrelid = i.indrelid and a.attnum = any (i.indkey), lateral (select a.attname as k) n
       where i.indrelid = format('public.%I', v.table_name)::regclass and i.indisprimary;
      v_where := v_where || format(' and (%s) and ', v.belongs)
        || case when v.column_name is not null then format('t.%I = $3', v.column_name)
                else format('exists (select 1 from public.%I b where b.id = t.%I and b.%I = $3)', v.behind, v.behind_column, v.behind_person) end;$a$],
    [$a$into v_record using v.record;$a$, $a$into v_record using v.workspace_id, v.record, p_who;$a$]];
begin
  for i in 1 .. array_length(v_pairs, 1) loop
    if (length(v) - length(replace(v, v_pairs[i][1], ''))) <> length(v_pairs[i][1]) then
      raise exception 'business_move_personal_back: anchor % is not there exactly once', i using errcode = 'DK409';
    end if;
    v := replace(v, v_pairs[i][1], v_pairs[i][2]);
  end loop;
  -- belongs asks for the business as $1, so the note is $2
  v := replace(v, $a$format('t.%I::text = $1 ->> %L', k, k)$a$, $a$format('t.%I::text = $2 ->> %L', k, k)$a$);
  if position($a$= $2 ->> %L$a$ in v) = 0 then
    raise exception 'business_move_personal_back: the key is not read from the note' using errcode = 'DK409';
  end if;
  execute v;
end
$patch$;

select public.set_deskilo_schema_version(1518);
