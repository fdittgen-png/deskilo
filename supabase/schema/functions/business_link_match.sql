-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_match(p_kind text, p_mine uuid, p_other uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_card jsonb := public.business_card_of(p_other);
  v_tax text := public.supplier_tax_identifier(v_card ->> 'vat_id') ->> 'value';
begin
  if coalesce(v_tax, '') = '' or not public.has_permission(p_mine,
       case p_kind when 'supplier' then 'managePurchases' else 'manageBillingCustomers' end) then
    return null;
  end if;
  return (
    select jsonb_build_object('id', r.id, 'name', r.name, 'business', v_card ->> 'legal_name')
      from (select s.id, s.name from public.suppliers s
             where p_kind = 'supplier' and s.workspace_id = p_mine and s.tax_identifier = v_tax
            union all
            select b.member_id, public.billing_party_display_name(b.member_id) from public.billing_parties b
             where p_kind = 'customer' and b.workspace_id = p_mine and b.archived_at is null and not exists (select 1 from public.members m where m.id = b.member_id and m.joined_into is not null) and b.vat_id <> ''
               and public.supplier_tax_identifier(b.vat_id) ->> 'value' = v_tax) r
     where not exists (select 1 from public.business_links_of(p_kind, p_mine) o
                        where o.record_id = r.id and o.target_id <> p_other and o.state in ('requested', 'confirmed'))
     order by r.id limit 1);
end;
$function$
