-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_setup_step_draft(p_workspace_id uuid, p_step text, p_payload jsonb, p_expected_version integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.setup_step_drafts;
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace saves a setup draft'
      using errcode = '42501';
  end if;
  if not public.setup_step_catalogue() @> jsonb_build_array(jsonb_build_object('id', p_step)) then
    raise exception 'the setup guide has no step %', coalesce(p_step, '(none)')
      using errcode = '22023';
  end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'a setup draft is an object of answers' using errcode = '22023';
  end if;
  if p_request_id is null then
    raise exception 'a setup draft save needs a request id' using errcode = '22023';
  end if;

  -- The lock is the atomicity: the comparison and the write happen on the
  -- same row version, and a concurrent writer waits here.
  select * into v from public.setup_step_drafts
   where workspace_id = p_workspace_id and step = p_step for update;

  if found and v.last_request_id = p_request_id then
    return jsonb_build_object('version', v.version, 'updated_at', v.updated_at);
  end if;
  if (case when found and v.payload is not null then v.version end)
     is distinct from p_expected_version then
    raise exception using
      errcode = '40001',
      message = format('setup draft changed: %s is at version %s, the save expected %s',
                       p_step,
                       coalesce(case when v.payload is not null then v.version::text end, 'none'),
                       coalesce(p_expected_version::text, 'none'));
  end if;

  if v.id is null then
    insert into public.setup_step_drafts
      (workspace_id, step, payload, version, last_request_id, updated_by, updated_at)
    values (p_workspace_id, p_step, p_payload, 1, p_request_id, auth.uid(), now())
    on conflict on constraint setup_step_drafts_key do nothing
    returning * into v;
    if v.id is null then
      -- Another configurer created it between the read and the insert.
      raise exception using
        errcode = '40001',
        message = format('setup draft changed: %s was started by someone else', p_step);
    end if;
  else
    update public.setup_step_drafts
       set payload = p_payload, version = v.version + 1, last_request_id = p_request_id,
           updated_by = auth.uid(), updated_at = now()
     where id = v.id
    returning * into v;
  end if;
  return jsonb_build_object('version', v.version, 'updated_at', v.updated_at);
end;
$function$
