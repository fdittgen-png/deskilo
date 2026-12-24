-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_mirror(p_kind text, p_link_id uuid, p_mine uuid, p_other uuid, p_me uuid, p_asked_by uuid, p_mirror text, p_again boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_request uuid := md5('business-link-mirror:' || p_link_id)::uuid;
  v_card jsonb;
  v_record uuid;
  v_link uuid;
  v_live text;
  v_new boolean := p_mirror = 'new';
begin
  if p_mirror = 'none' then
    return jsonb_build_object('state', 'none');
  end if;
  if not public.has_permission(p_mine, case p_kind when 'supplier' then 'managePurchases' else 'manageBillingCustomers' end) then
    return jsonb_build_object('state', 'not_made', 'reason', 'right');
  end if;
  -- the two businesses may already be linked this way: the same decision again, and a new record, make no second one
  if p_kind = 'supplier' then
    select supplier_id, state into v_record, v_live from public.party_links
     where workspace_id = p_mine and target_workspace_id = p_other and subject_kind = 'supplier'
       and state in ('requested', 'confirmed') order by state, requested_at, id limit 1;
  else
    select member_id, state into v_record, v_live from public.billing_party_links
     where workspace_id = p_mine and target_workspace_id = p_other
       and state in ('requested', 'confirmed') order by state, requested_at, id limit 1;
  end if;
  if v_new and v_record is not null then
    v_new := false;
  elsif not v_new and not (p_again and v_live is not distinct from 'confirmed') then
    v_record := p_mirror::uuid;
    if (p_kind = 'supplier' and not exists (select 1 from public.suppliers s
                                             where s.id = v_record and s.workspace_id = p_mine))
       or (p_kind <> 'supplier' and not exists (select 1 from public.billing_parties b
                                                 where b.member_id = v_record and b.workspace_id = p_mine)) then
      return jsonb_build_object('state', 'not_made', 'reason', 'unknown_record');
    end if;
  end if;
  if v_new and (exists (select 1 from public.party_links where workspace_id = p_mine and request_id = v_request)
                or exists (select 1 from public.billing_party_links where workspace_id = p_mine and request_id = v_request)) then
    return jsonb_build_object('state', 'not_made', 'reason', 'ended');
  end if;
  if v_new then
    v_card := public.business_card_of(p_other);
    if p_kind = 'supplier' and exists (
         select 1 from public.suppliers s
          where s.workspace_id = p_mine and s.tax_id_kind = 'vat' and s.tax_identifier <> ''
            and s.tax_identifier = public.supplier_tax_identifier(v_card ->> 'vat_id') ->> 'value') then
      return jsonb_build_object('state', 'not_made', 'reason', 'tax_id_taken');
    end if;
    -- the record and its link together, or neither
    begin
      if p_kind = 'supplier' then
        v_record := public.save_supplier(p_mine, null, v_card ->> 'legal_name', v_card ->> 'vat_id', 'vat',
          v_card ->> 'street', v_card ->> 'postal_code', v_card ->> 'city', v_card ->> 'country_code', '', '');
      else
        v_record := public.billing_customer_create_v1(p_mine, jsonb_build_object(
          'company', v_card ->> 'legal_name', 'street', v_card ->> 'street', 'postal_code', v_card ->> 'postal_code',
          'city', v_card ->> 'city', 'country_code', v_card ->> 'country_code', 'vat_id', v_card ->> 'vat_id',
          'legal_id', v_card ->> 'legal_id'));
      end if;
      v_link := public.business_link_mirror_put(p_kind, p_mine, p_other, v_record, p_me, p_asked_by, v_request);
    exception when others then
      -- a deadlock, a full disk or a stopped statement is no answer about the record
      if left(sqlstate, 2) in ('40', '53', '55', '57', '58', 'XX') then
        raise;
      end if;
      return jsonb_build_object('state', 'not_made', 'reason', case when sqlstate = 'DKN01' then 'right' else 'refused' end);
    end;
    return jsonb_build_object('state', 'made', 'link_id', v_link, 'record_id', v_record);
  end if;
  v_link := public.business_link_mirror_put(p_kind, p_mine, p_other, v_record, p_me, p_asked_by, v_request);
  if v_link is null then
    return jsonb_build_object('state', 'not_made', 'reason', 'ended');
  end if;
  return jsonb_build_object('state', 'linked', 'link_id', v_link, 'record_id', v_record);
end;
$function$
