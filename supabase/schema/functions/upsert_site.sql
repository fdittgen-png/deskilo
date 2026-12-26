-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.upsert_site(p_workspace_id uuid, p_id uuid, p_name text, p_street text, p_postal_code text, p_city text, p_country_code text, p_legal_id text, p_sort_order integer DEFAULT 0, p_vat_id text DEFAULT ''::text, p_tax_exemption_reason text DEFAULT ''::text, p_subdivision text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid;
begin
  if not public.has_permission(p_workspace_id, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_id is null then
    perform public.require_feature(p_workspace_id, 'multiSite');
    insert into public.sites (workspace_id, name, street, postal_code, city, country_code, legal_id, sort_order, vat_id, tax_exemption_reason, subdivision)
    values (p_workspace_id, btrim(p_name), btrim(coalesce(p_street,'')), btrim(coalesce(p_postal_code,'')), btrim(coalesce(p_city,'')),
            upper(btrim(coalesce(p_country_code,''))), btrim(coalesce(p_legal_id,'')), coalesce(p_sort_order, 0),
            btrim(coalesce(p_vat_id,'')), btrim(coalesce(p_tax_exemption_reason,'')),
            public.subdivision_code(p_subdivision))
    returning id into v_id;
  else
    update public.sites
       set name = btrim(p_name), street = btrim(coalesce(p_street,'')), postal_code = btrim(coalesce(p_postal_code,'')),
           city = btrim(coalesce(p_city,'')), country_code = upper(btrim(coalesce(p_country_code,''))),
           legal_id = btrim(coalesce(p_legal_id,'')), sort_order = coalesce(p_sort_order, sort_order),
           vat_id = btrim(coalesce(p_vat_id,'')), tax_exemption_reason = btrim(coalesce(p_tax_exemption_reason,'')),
           subdivision = case when p_subdivision is null then subdivision else public.subdivision_code(p_subdivision) end
     where id = p_id and workspace_id = p_workspace_id
    returning id into v_id;
    if v_id is null then raise exception 'unknown site' using errcode = 'DKN04', detail = 'site_unknown'; end if;
  end if;
  -- the first site of a business becomes the one that stands for the business itself
  perform public.ensure_default_site(p_workspace_id);
  return v_id;
end;
$function$
