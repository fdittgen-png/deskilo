-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_setup_journey(p_workspace_id uuid, p_answers jsonb, p_levels jsonb, p_expected_version integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.workspace_setup_journeys;
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace saves its setup answers'
      using errcode = '42501';
  end if;
  if p_answers is null or jsonb_typeof(p_answers) <> 'object'
     or exists (select 1 from jsonb_each(p_answers) a
                 where jsonb_typeof(a.value) <> 'boolean' or a.key !~ '^[a-z][a-z_]*$') then
    raise exception 'setup answers are an object of question -> true or false'
      using errcode = '22023';
  end if;
  if p_levels is null or jsonb_typeof(p_levels) <> 'object'
     or exists (select 1 from jsonb_each(p_levels) l
                 where jsonb_typeof(l.value) <> 'string' or l.key !~ '^[a-z][a-z_]*$'
                    or (l.value #>> '{}') !~ '^[a-z][a-z_]*$') then
    raise exception 'setup levels are an object of process -> level'
      using errcode = '22023';
  end if;
  if p_request_id is null then
    raise exception 'saving setup answers needs a request id' using errcode = '22023';
  end if;

  -- The lock is the atomicity: the comparison and the write happen on the
  -- same row version, and a concurrent writer waits here.
  select * into v from public.workspace_setup_journeys
   where workspace_id = p_workspace_id for update;

  if found and v.last_request_id = p_request_id then
    return jsonb_build_object('version', v.version, 'updated_at', v.updated_at);
  end if;
  if (case when found then v.version end) is distinct from p_expected_version then
    raise exception using
      errcode = '40001',
      message = format('setup journey changed: the answers are at version %s, the save expected %s',
                       coalesce(case when found then v.version::text end, 'none'),
                       coalesce(p_expected_version::text, 'none'));
  end if;

  if v.id is null then
    insert into public.workspace_setup_journeys
      (workspace_id, answers, levels, version, last_request_id, updated_by, updated_at)
    values (p_workspace_id, p_answers, p_levels, 1, p_request_id, auth.uid(), now())
    on conflict on constraint workspace_setup_journeys_key do nothing
    returning * into v;
    if v.id is null then
      -- Another configurer saved between the read and the insert.
      raise exception using
        errcode = '40001',
        message = 'setup journey changed: someone else saved the answers first';
    end if;
  else
    update public.workspace_setup_journeys
       set answers = p_answers, levels = p_levels, version = v.version + 1,
           last_request_id = p_request_id, updated_by = auth.uid(), updated_at = now()
     where id = v.id
    returning * into v;
  end if;
  return jsonb_build_object('version', v.version, 'updated_at', v.updated_at);
end;
$function$
