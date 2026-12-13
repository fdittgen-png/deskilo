-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_save_v1(p_workspace_id uuid, p_id uuid, p_display_name text, p_public_lines text, p_service_ids uuid[], p_hours jsonb, p_expected_revision integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'only whoever manages the services saves a practitioner' using errcode = 'DKN01';
  end if;
  if p_hours is not null and jsonb_typeof(p_hours) <> 'array' then
    raise exception 'the hours are a list' using errcode = 'DKO01', detail = 'hours_shape';
  end if;
  if p_id is null then
    insert into public.session_practitioners (workspace_id, display_name, public_lines)
    values (p_workspace_id, btrim(p_display_name), btrim(coalesce(p_public_lines, '')))
    returning id into v_id;
  else
    update public.session_practitioners
       set display_name = btrim(p_display_name), public_lines = btrim(coalesce(p_public_lines, ''))
     where id = p_id and workspace_id = p_workspace_id
       and (p_expected_revision is null or revision = p_expected_revision)
    returning id into v_id;
    -- #4801: written over the revision read only; another manager's change since is never overwritten
    if v_id is null and p_expected_revision is not null
       and exists (select 1 from public.session_practitioners where id = p_id and workspace_id = p_workspace_id) then
      raise exception 'the practitioner changed since it was read' using errcode = 'DKO05', detail = 'practitioner_changed';
    end if;
    if v_id is null then
      raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
    end if;
  end if;
  -- the services and the week are written whole: what the sheet holds is what the practitioner keeps
  delete from public.session_practitioner_services where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
  select p_workspace_id, v_id, s from unnest(coalesce(p_service_ids, '{}'::uuid[])) as s;
  delete from public.session_practitioner_hours where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
  select p_workspace_id, v_id, (h ->> 'weekday')::int, (h ->> 'on_date')::date, (h ->> 'starts')::time,
         (h ->> 'ends')::time, coalesce((h ->> 'available')::boolean, true)
    from jsonb_array_elements(coalesce(p_hours, '[]'::jsonb)) as h;
  return v_id;
end;
$function$
