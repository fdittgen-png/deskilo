-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_invoice_missing(p_workspace_id uuid, p_member_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_site public.sites;
  v_own boolean;
  v_placed boolean;
  v_parties jsonb;
  v_regime text;
  v_registered boolean;
  v_lacks text[];
begin
  select * into w from public.workspaces where id = p_workspace_id;
  v_site := public.document_site_for_member(p_member_id);
  v_own := v_site.id is not null and not v_site.is_default;
  v_placed := v_own and (v_site.street <> '' or v_site.city <> '');
  v_regime := coalesce(w.vat_regime, 'not_subject');
  v_registered := v_regime = 'vat_registered';
  v_parties := jsonb_build_object('seller', jsonb_build_object(
      'site_id', v_site.id,
      'street', case when v_placed then v_site.street else coalesce(nullif(w.street, ''), coalesce(w.address, '')) end,
      'city', case when v_placed then v_site.city else coalesce(w.city, '') end,
      'postal_code', case when v_placed then v_site.postal_code else coalesce(w.postal_code, '') end,
      'country', case when v_own and v_site.country_code <> '' then v_site.country_code else w.country_code end,
      'vat_id', case when v_own and v_site.vat_id <> '' then v_site.vat_id else coalesce(w.vat_id, '') end,
      'legal_id', case when v_own and v_site.legal_id <> '' then v_site.legal_id else coalesce(w.legal_id, '') end,
      'vat_regime', v_regime,
      'tax_exemption_reason', case when v_own and v_site.tax_exemption_reason <> '' then v_site.tax_exemption_reason
                                   else coalesce(w.tax_exemption_reason, '') end),
    'buyer', case when p_member_id is null then '{}'::jsonb else public.standalone_invoice_buyer(p_workspace_id, p_member_id) end);
  v_lacks := public.invoice_essentials_missing(p_workspace_id, p_member_id, v_parties, jsonb_build_array(jsonb_build_object(
    'gross_cents', 100000000, 'net_cents', 100000000, 'vat_cents', case when v_registered then 1 else 0 end,
    'percent', case when v_registered then 1 else 0 end,
    'category', case when v_registered then 'S'
                     else public.vat_zero_category(p_workspace_id, v_regime, public.workspace_today(p_workspace_id)) end)));
  return case
    when exists (select 1 from unnest(v_lacks) l where (l like 'seller%' and l <> 'seller_regime_unconfirmed')
                                                    or l = 'territory_outside_vat') then 'no_identity'
    when exists (select 1 from unnest(v_lacks) l where l not like 'buyer%' and l <> 'vat_treatment_unreviewed') then 'no_vat'
    when p_member_id is not null and cardinality(v_lacks) > 0 then 'no_customer' end;
end;
$function$
