-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_category_links(p_row service_categories, p_category jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ids uuid[];
begin
  if p_category ? 'room_ids' then
    v_ids := public.session_id_list(p_category -> 'room_ids');
    if v_ids is null or exists (
         select 1 from unnest(v_ids) i
          where not exists (select 1 from public.session_rooms r
                             where r.workspace_id = p_row.workspace_id and r.id = i
                               and (r.retired_at is null
                                    or exists (select 1 from public.service_category_rooms x where x.category_id = p_row.id and x.room_id = i)))) then
      raise exception 'a room of an activity is one of the business' using errcode = 'DKX04', detail = 'room_unknown';
    end if;
    delete from public.service_category_rooms x where x.category_id = p_row.id and not x.room_id = any (v_ids);
    insert into public.service_category_rooms (workspace_id, category_id, room_id)
    select p_row.workspace_id, p_row.id, i from unnest(v_ids) i on conflict do nothing;
  end if;
  if p_category ? 'practitioner_ids' then
    v_ids := public.session_id_list(p_category -> 'practitioner_ids');
    if v_ids is null or exists (
         select 1 from unnest(v_ids) i
          where not exists (select 1 from public.session_practitioners p
                             where p.workspace_id = p_row.workspace_id and p.id = i
                               and (p.retired_at is null
                                    or exists (select 1 from public.service_category_practitioners x
                                                where x.category_id = p_row.id and x.practitioner_id = i)))) then
      raise exception 'a teacher of an activity is a practitioner of the business' using errcode = 'DKX04', detail = 'practitioner_unknown';
    end if;
    delete from public.service_category_practitioners x where x.category_id = p_row.id and not x.practitioner_id = any (v_ids);
    insert into public.service_category_practitioners (workspace_id, category_id, practitioner_id)
    select p_row.workspace_id, p_row.id, i from unnest(v_ids) i on conflict do nothing;
  end if;
end;
$function$
