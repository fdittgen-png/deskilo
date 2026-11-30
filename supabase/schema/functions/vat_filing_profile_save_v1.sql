-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_filing_profile_save_v1(p_workspace_id uuid, p_request_id uuid, p_profile jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_country text;
  v_from date;
  v_period text;
  v_facts jsonb;
  v_row public.vat_filing_profiles;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'vatFilingProfiles', 'not allowed to maintain the VAT filing profiles', 'the VAT filing profiles are off');
  if p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'a filing profile is an object' using errcode = 'DKV03', detail = 'profile_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_profile::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'vat_filing_profile_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_country := upper(btrim(coalesce(p_profile ->> 'country_code', '')));
  v_period := btrim(coalesce(p_profile ->> 'period', ''));
  v_facts := coalesce(p_profile -> 'facts', '{}'::jsonb);
  if v_country !~ '^[A-Z]{2}$' or coalesce(p_profile ->> 'valid_from', '') !~ '^\d{4}-\d{2}-\d{2}$'
     or v_period not in ('', 'month', 'quarter', 'annual')
     or char_length(coalesce(p_profile ->> 'tax_office', '')) > 120
     or char_length(coalesce(p_profile ->> 'tax_office_code', '')) > 60
     or char_length(coalesce(p_profile ->> 'tax_number', '')) > 40 then
    raise exception 'a filing profile names a country, the day it applies from and facts within their lengths' using errcode = 'DKV03', detail = 'profile_malformed';
  end if;
  v_from := (p_profile ->> 'valid_from')::date;
  perform public.vat_filing_facts_check(v_facts);
  -- saving again for the same country and day replaces that row: it is retired, the new one is the active one
  update public.vat_filing_profiles set retired_at = now()
   where workspace_id = p_workspace_id and country_code = v_country and valid_from = v_from and retired_at is null;
  insert into public.vat_filing_profiles (workspace_id, country_code, valid_from, tax_office, tax_office_code, tax_number, period, facts)
  values (p_workspace_id, v_country, v_from, btrim(coalesce(p_profile ->> 'tax_office', '')), btrim(coalesce(p_profile ->> 'tax_office_code', '')),
          btrim(coalesce(p_profile ->> 'tax_number', '')), v_period, v_facts)
  returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'country_code', v_row.country_code, 'valid_from', v_row.valid_from, 'tax_office', v_row.tax_office,
                              'tax_office_code', v_row.tax_office_code, 'tax_number', v_row.tax_number, 'period', v_row.period,
                              'facts', v_row.facts, 'retired', false);
  return public.request_finish(p_workspace_id, p_request_id, 'vat_filing_profile_save', v_digest, v_out);
end;
$function$
