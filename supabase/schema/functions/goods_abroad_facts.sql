-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_abroad_facts(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'customer_country', case when b ? 'country_missing' then '' else public.eu_country_code(b ->> 'country') end,
    'country_by', case o when 'person' then 'person' else 'business' end,
    'country_may', public.customer_record_may(p_workspace_id, p_subject, o),
    'address_may', public.customer_record_may(p_workspace_id, p_subject, 'billing'),
    'vat_ids', (select coalesce(jsonb_agg(jsonb_build_object('vat_id', n.vat_id, 'country', n.country)
                                           order by n.is_first desc, n.country collate "C"), '[]'::jsonb)
                  from public.customer_vat_numbers_of(p_workspace_id, p_subject) n),
    'treatment', b ->> 'vat_treatment', 'seller_country', public.eu_country_code(s),
    'from_country', coalesce(nullif(public.eu_country_code(public.goods_sale_country(p_workspace_id)), ''), public.eu_country_code(s)))
    from (select public.standalone_invoice_buyer(p_workspace_id, p_subject) b, public.member_issuer_country(p_workspace_id, p_subject) s,
                 public.customer_record_owner(p_workspace_id, p_subject) o) x;
$function$
