-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issuer_refusals(p_workspace_id uuid, p_parties jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_site public.sites;
  v_site_id uuid;
  v_country text;
begin
  -- #5113: a seller party an issuing path built (it names its site, or none) against the business and the site as they
  -- stand now; a party of another making (no site named) is not compared
  if not coalesce(p_parties -> 'seller' ? 'site_id', false) then
    return '{}'::text[];
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  begin
    v_site_id := nullif(p_parties #>> '{seller,site_id}', '')::uuid;
  exception when invalid_text_representation then
    v_site_id := null;
  end;
  if v_site_id is not null then
    select * into v_site from public.sites s where s.id = v_site_id and s.workspace_id = p_workspace_id;
  end if;
  v_country := case when v_site.id is not null and not v_site.is_default and coalesce(v_site.country_code, '') <> ''
                    then v_site.country_code else coalesce(v_ws.country_code, '') end;
  if upper(coalesce(p_parties #>> '{seller,country}', '')) <> upper(v_country) then
    return array['seller_site_changed'];
  end if;
  if public.site_needs_house(v_site) then
    return array['seller_site_needs_house'];
  end if;
  return '{}'::text[];
end;
$function$
