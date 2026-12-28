-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vies_check_subject(p_workspace_id uuid, p_member_id uuid, p_number_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_workspace public.workspaces;
  v_site public.sites;
  v_vat text;
  v_country text;
  v_seller_vat text;
  v_seller_country text;
  v_buyer jsonb;
  v_seller jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed to check VAT numbers' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'viesVerification');
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKU04'; end if;
  select * into v_workspace from public.workspaces where id = p_workspace_id;
  -- the number the invoice reads, so that of a billing customer too
  select b ->> 'vat_id', b ->> 'country' into v_vat, v_country from public.standalone_invoice_buyer(p_workspace_id, v_member.id) b;
  if p_number_id is not null then
    -- a further number names its own country
    v_vat := (select n.vat_id from public.customer_vat_numbers n where n.id = p_number_id and n.member_id = v_member.id);
    v_country := '';
  end if;
  v_site := public.document_site_for_member(v_member.id);
  v_seller_vat := case when v_site.id is not null and not v_site.is_default and v_site.vat_id <> ''
                       then v_site.vat_id else coalesce(v_workspace.vat_id, '') end;
  v_seller_country := case when v_site.id is not null and not v_site.is_default and v_site.country_code <> ''
                           then v_site.country_code else v_workspace.country_code end;
  v_buyer := public.vies_vat_parts(v_vat, v_country);
  v_seller := public.vies_vat_parts(v_seller_vat, v_seller_country);
  return jsonb_build_object(
    'vat_id', btrim(v_vat),
    'country_code', v_buyer ->> 'country',
    'number', v_buyer ->> 'number',
    'requester_country', v_seller ->> 'country',
    'requester_number', v_seller ->> 'number');
end;
$function$
