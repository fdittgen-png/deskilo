-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_export_profile_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.accounting_export_profiles;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'accountingExportProfiles', 'not allowed to maintain the accounting export profiles', 'the accounting export profiles are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'accounting_export_profile_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.accounting_export_profiles where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'accounting_export_profile_unknown' using errcode = 'DKX05', detail = 'accounting_export_profile_unknown';
  end if;
  -- bringing one back must not meet another active profile of the same issuer, target and format
  if not coalesce(p_retired, true) and v_row.retired_at is not null and exists (
       select 1 from public.accounting_export_profiles x
        where x.workspace_id = p_workspace_id and x.retired_at is null and x.issuer_site_id is not distinct from v_row.issuer_site_id
          and x.target = v_row.target and x.format_id = v_row.format_id) then
    raise exception 'this issuer already has a profile for this format' using errcode = 'DKX05', detail = 'profile_taken';
  end if;
  update public.accounting_export_profiles
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'accounting_export_profile_retire', v_digest, v_out);
end;
$function$
