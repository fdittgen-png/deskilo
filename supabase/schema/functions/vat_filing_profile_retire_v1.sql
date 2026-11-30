-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_filing_profile_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.vat_filing_profiles;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'vatFilingProfiles', 'not allowed to maintain the VAT filing profiles', 'the VAT filing profiles are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'vat_filing_profile_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.vat_filing_profiles where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'vat_filing_profile_unknown' using errcode = 'DKV03', detail = 'vat_filing_profile_unknown';
  end if;
  -- bringing one back must not meet another active row of the same country and day
  if not coalesce(p_retired, true) and v_row.retired_at is not null and exists (
       select 1 from public.vat_filing_profiles x
        where x.workspace_id = p_workspace_id and x.retired_at is null and x.country_code = v_row.country_code
          and x.valid_from = v_row.valid_from) then
    raise exception 'this country already has a profile from that day' using errcode = 'DKV03', detail = 'profile_taken';
  end if;
  update public.vat_filing_profiles
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'vat_filing_profile_retire', v_digest, v_out);
end;
$function$
