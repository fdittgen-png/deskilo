-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_vat_numbers_v1(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_may boolean := coalesce(public.customer_vat_may(p_workspace_id, p_subject), false);
begin
  if not v_may and not (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'viewFinances')
                        or public.billing_customers_readable(p_workspace_id)) then
    raise exception 'reading the VAT numbers of a customer needs its own right' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('may', v_may,
    'first_country', coalesce((select n.country from public.customer_vat_numbers_of(p_workspace_id, p_subject) n where n.is_first), ''),
    'numbers', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'vat_id', n.vat_id, 'country', n.country, 'vies_vat_id', n.vies_vat_id,
                  'vies_status', n.vies_status, 'vies_consultation', n.vies_consultation, 'vies_checked_at', n.vies_checked_at,
                  'vies_detail', n.vies_detail) order by n.country collate "C"), '[]'::jsonb)
                  from public.customer_vat_numbers n where n.workspace_id = p_workspace_id and n.member_id = p_subject));
end
$function$
