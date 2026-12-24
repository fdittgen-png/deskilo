-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_first_class_v1(p_workspace_id uuid, p_request_id uuid, p_class jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := md5(p_class::text);
  v_member uuid;
  v_done jsonb;
  v_given jsonb := p_class -> 'service';
  v_entry jsonb := p_class -> 'entry';
  v_days int[];
  v_service uuid;
  v_made uuid;
  v_me uuid;
  v_name text;
  v_teacher uuid;
  v_day int;
  v_saved jsonb;
  v_entries jsonb := '[]'::jsonb;
begin
  v_member := public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    p_refusal => 'the timetable is written by whoever manages the services, never by an assistant',
    p_off_refusal => 'the sessions are off', p_off_code => 'DKN01');
  if coalesce(jsonb_typeof(v_given), '') <> 'object' or coalesce(jsonb_typeof(v_entry), '') <> 'object'
     or coalesce(jsonb_typeof(p_class -> 'weekdays'), '') <> 'array' then
    raise exception 'a first class names its request, its service, its entry and its weekdays' using errcode = 'DKO01', detail = 'class_malformed';
  end if;
  select array_agg(d::int order by d::int) into v_days from jsonb_array_elements_text(p_class -> 'weekdays') d;
  if v_days is null or not v_days <@ array[1, 2, 3, 4, 5, 6, 7]
     or cardinality(v_days) <> (select count(distinct d) from unnest(v_days) d) then
    raise exception 'the weekdays are days of the week, each once' using errcode = 'DKO01', detail = 'weekdays_malformed';
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'first_class', v_digest);
  if v_done is not null then return v_done; end if;
  -- held from here on, so that two first classes sent at once do not make the caller a practitioner twice
  perform public.session_timetable_lock(p_workspace_id);

  if v_given ? 'id' then
    v_service := (v_given ->> 'id')::uuid;
  else
    -- a request keeps one answer under its id, so the service is created under an id made from this one
    v_service := (public.create_service_v1(p_workspace_id, md5(p_request_id::text || ':service')::uuid,
                                           v_given - 'usual_capacity') ->> 'id')::uuid;
    update public.services
       set offered_as = 'class', usual_capacity = (v_given ->> 'usual_capacity')::int, delivery = 'on_site'
     where id = v_service and workspace_id = p_workspace_id;
  end if;

  if v_entry ->> 'practitioner_id' = 'me' or jsonb_path_exists(v_entry, '$.leaders[*] ? (@.practitioner_id == "me")') then
    v_me := public.session_practitioner_of_caller(p_workspace_id);
    if v_me is null then
      v_name := btrim(left(public.account_display_name(auth.uid()), 80));
      if v_name = '' then
        raise exception 'the account has no name to give the class under' using errcode = 'DKO01', detail = 'practitioner_name_missing';
      end if;
      v_made := public.session_practitioner_save_v1(p_workspace_id, null, v_name, '', array[]::uuid[], '[]'::jsonb);
      v_me := v_made;
      -- the caller's own member and nobody else's: the rule on links is opened for this one row and closed again
      perform set_config('deskilo.role_link', 'on', true);
      update public.session_practitioners set member_id = v_member where id = v_made and workspace_id = p_workspace_id;
      perform set_config('deskilo.role_link', '', true);
    end if;
    if v_entry ->> 'practitioner_id' = 'me' then
      v_entry := v_entry || jsonb_build_object('practitioner_id', v_me);
    end if;
    if jsonb_typeof(v_entry -> 'leaders') = 'array' then
      v_entry := v_entry || jsonb_build_object('leaders', (
        select jsonb_agg(case when x ->> 'practitioner_id' = 'me' then x || jsonb_build_object('practitioner_id', v_me) else x end order by o)
          from jsonb_array_elements(v_entry -> 'leaders') with ordinality y(x, o)));
    end if;
  end if;

  -- a service that is not offered is left to session_entry_save, which says so
  if exists (select 1 from public.services s where s.id = v_service and s.workspace_id = p_workspace_id and s.offered_as is not null) then
    for v_teacher in
      select distinct t.id from (
        select (v_entry ->> 'practitioner_id')::uuid as id
        union all
        select (x ->> 'practitioner_id')::uuid
          from jsonb_array_elements(case when jsonb_typeof(v_entry -> 'leaders') = 'array' then v_entry -> 'leaders' else '[]'::jsonb end) x
         where x ->> 'role' = 'teacher') t
       where t.id is not null
         and not exists (select 1 from public.session_practitioner_services ps where ps.practitioner_id = t.id and ps.service_id = v_service)
    loop
      -- touched so that its revision moves on: a sheet of this practitioner read before would otherwise take the service away
      update public.session_practitioners set display_name = display_name where id = v_teacher and workspace_id = p_workspace_id;
      if not found then
        raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
      end if;
      insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
      values (p_workspace_id, v_teacher, v_service);
    end loop;
  end if;

  foreach v_day in array v_days loop
    v_saved := public.session_entry_save(p_workspace_id, null, null,
      v_entry || jsonb_build_object('service_id', v_service, 'weekday', v_day));
    v_entries := v_entries || jsonb_build_array(v_saved || jsonb_build_object('weekday', v_day));
  end loop;
  return public.request_finish(p_workspace_id, p_request_id, 'first_class', v_digest, jsonb_build_object(
    'service_id', v_service, 'service_made', not v_given ? 'id', 'practitioner_id', v_entry -> 'practitioner_id',
    'practitioner_made', v_made, 'entries', v_entries));
end;
$function$
