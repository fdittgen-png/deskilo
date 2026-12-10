-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function; no table, policy or stored row changes)
--
-- #4798 -- a practitioner is saved whole: its name and public lines, the services it gives and its week and exceptions,
-- in one transaction. Until now the app wrote them in five calls (the practitioner, its services deleted and inserted,
-- its hours deleted and inserted); a call lost between the hours' delete and their insert left the practitioner with no
-- hours at all. Now one call either keeps all of it or none of it.
--
-- The function runs as its caller (security invoker): the tables' guards (manageServices, ensure_table_guards in 1065)
-- and their rules (the sessions on, a service offered as a session, a well-formed hour) decide as they do for each
-- table. It refuses up front a caller without manageServices, since an update the row guard hides would otherwise change
-- nothing without a word, and a practitioner that is not one of the business's.

create or replace function public.session_practitioner_save_v1(
  p_workspace_id uuid,
  p_id uuid,
  p_display_name text,
  p_public_lines text,
  p_service_ids uuid[],
  p_hours jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $fn$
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
    returning id into v_id;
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
$fn$;
revoke execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb) from public, anon;
grant execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb) to authenticated;

select public.set_deskilo_schema_version(1148);
