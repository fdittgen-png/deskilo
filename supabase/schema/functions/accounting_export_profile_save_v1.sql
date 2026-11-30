-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_export_profile_save_v1(p_workspace_id uuid, p_request_id uuid, p_profile jsonb)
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
  v_site uuid;
  v_target text;
  v_format text;
  v_settings jsonb;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'accountingExportProfiles', 'not allowed to maintain the accounting export profiles', 'the accounting export profiles are off');
  if p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'an export profile is an object' using errcode = 'DKX05', detail = 'profile_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_profile::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'accounting_export_profile_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_profile ->> 'id', '') is not null then
    select * into v_row from public.accounting_export_profiles
     where id = (p_profile ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'accounting_export_profile_unknown' using errcode = 'DKX05', detail = 'accounting_export_profile_unknown';
    end if;
  end if;
  v_settings := coalesce(p_profile -> 'settings', v_row.settings, '{}'::jsonb);
  if v_row.id is null then
    v_site := nullif(p_profile ->> 'issuer_site_id', '')::uuid;
    v_target := btrim(coalesce(p_profile ->> 'target', ''));
    v_format := btrim(coalesce(p_profile ->> 'format_id', ''));
    if v_target !~ '^[a-z][a-z0-9_]{0,59}$' or v_format = '' or char_length(v_format) > 60 then
      raise exception 'an export profile names a target and a format' using errcode = 'DKX05', detail = 'profile_malformed';
    end if;
    if v_site is not null and not exists (select 1 from public.sites s where s.id = v_site and s.workspace_id = p_workspace_id) then
      raise exception 'the issuer site is not a site of the business' using errcode = 'DKX05', detail = 'site_unknown';
    end if;
  else
    v_format := v_row.format_id;
  end if;
  perform public.accounting_export_settings_check(v_format, v_settings);
  if v_row.id is null then
    if exists (select 1 from public.accounting_export_profiles x
                where x.workspace_id = p_workspace_id and x.retired_at is null and x.issuer_site_id is not distinct from v_site
                  and x.target = v_target and x.format_id = v_format) then
      raise exception 'this issuer already has a profile for this format' using errcode = 'DKX05', detail = 'profile_taken';
    end if;
    insert into public.accounting_export_profiles (workspace_id, issuer_site_id, target, format_id, settings)
    values (p_workspace_id, v_site, v_target, v_format, v_settings) returning * into v_row;
  else
    update public.accounting_export_profiles set settings = v_settings where id = v_row.id returning * into v_row;
  end if;
  v_out := jsonb_build_object('id', v_row.id, 'issuer_site_id', v_row.issuer_site_id, 'target', v_row.target, 'format_id', v_row.format_id,
                              'settings', v_row.settings, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'accounting_export_profile_save', v_digest, v_out);
end;
$function$
