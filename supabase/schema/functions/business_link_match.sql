-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_match(p_kind text, p_mine uuid, p_other uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tax text := public.supplier_tax_identifier(public.business_card_of(p_other) ->> 'vat_id') ->> 'value';
begin
  if coalesce(v_tax, '') = '' then
    return null;
  end if;
  if p_kind = 'supplier' and public.has_permission(p_mine, 'managePurchases') then
    return (select jsonb_build_object('id', s.id, 'name', s.name) from public.suppliers s
             where s.workspace_id = p_mine and s.tax_identifier = v_tax order by s.tax_id_kind, s.id limit 1);
  elsif p_kind = 'customer' and public.has_permission(p_mine, 'manageBillingCustomers') then
    return (select jsonb_build_object('id', b.member_id, 'name', public.billing_party_display_name(b.member_id))
              from public.billing_parties b
             where b.workspace_id = p_mine and b.archived_at is null and b.vat_id <> ''
               and public.supplier_tax_identifier(b.vat_id) ->> 'value' = v_tax order by b.member_id limit 1);
  end if;
  return null;
end;
$function$
