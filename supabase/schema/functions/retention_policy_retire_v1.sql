-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_policy_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.retention_policies;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'privacyRecords', 'not allowed to keep the privacy records', 'the privacy records are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'retention_policy_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.retention_policies where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'no such retention policy of the business' using errcode = 'DKX06', detail = 'record_unknown';
  end if;
  -- bringing one back must not meet another active policy of the same name
  if not coalesce(p_retired, true) and v_row.retired_at is not null and exists (
       select 1 from public.retention_policies x
        where x.workspace_id = p_workspace_id and x.retired_at is null and lower(x.name) = lower(v_row.name)) then
    raise exception 'another active policy has this name' using errcode = 'DKX06', detail = 'name';
  end if;
  update public.retention_policies set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'retention_policy_retire', v_digest,
    jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null));
end;
$function$
