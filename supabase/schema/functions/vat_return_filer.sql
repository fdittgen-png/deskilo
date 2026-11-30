-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_return_filer(p_workspace_id uuid, p_period_end date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_profile public.vat_filing_profiles;
begin
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_profile := public.vat_filing_profile_at(p_workspace_id, coalesce(v_ws.country_code, ''), p_period_end);
  return jsonb_build_object(
    'recorded_at', now(),
    'country_code', coalesce(v_ws.country_code, ''),
    'name', coalesce(v_ws.name, ''),
    'street', coalesce(v_ws.street, ''),
    'postal_code', coalesce(v_ws.postal_code, ''),
    'city', coalesce(v_ws.city, ''),
    'vat_id', coalesce(v_ws.vat_id, ''),
    'legal_id', coalesce(v_ws.legal_id, ''),
    'vat_tax_point', coalesce(v_ws.invoice_legal ->> 'vat_tax_point', ''),
    -- the profile by its row (never changed, only retired: the reference is as frozen as a copy), so its facts stay readable only by
    -- whoever reads the profiles; a return is read under viewFinances
    'profile', case when v_profile.id is null then null else jsonb_build_object('id', v_profile.id, 'valid_from', v_profile.valid_from) end);
end;
$function$
