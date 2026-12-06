-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_change_set_save(p_workspace_id uuid, p_set_id uuid, p_expected_revision integer, p_title text, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.session_change_sets;
  v_item jsonb;
  v_position bigint;
begin
  perform public.session_timetable_guard(p_workspace_id);
  if jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'a draft is a list of changes' using errcode = 'DKO01', detail = 'item_malformed';
  end if;
  for v_item, v_position in select i.value, i.ordinality from jsonb_array_elements(p_items) with ordinality i loop
    perform public.session_change_item_check(v_item, v_position::int);
  end loop;
  if p_set_id is null then
    insert into public.session_change_sets (workspace_id, title, items)
    values (p_workspace_id, coalesce(p_title, ''), p_items)
    returning * into s;
  else
    select * into s from public.session_change_sets c
     where c.id = p_set_id and c.workspace_id = p_workspace_id for update;
    if s.id is null then
      raise exception 'no such draft' using errcode = 'DKO01', detail = 'set_unknown';
    end if;
    if s.state = 'published' then
      raise exception 'the draft is published' using errcode = 'DKO01', detail = 'set_published';
    end if;
    if s.revision is distinct from p_expected_revision then
      raise exception 'the draft changed since it was read' using errcode = 'DKO05', detail = s.revision::text;
    end if;
    update public.session_change_sets
       set title = coalesce(p_title, title), items = p_items, revision = revision + 1
     where id = s.id
    returning * into s;
  end if;
  return jsonb_build_object('set_id', s.id, 'revision', s.revision);
end;
$function$
