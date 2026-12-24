-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.link_new_record_by_code_v1(p_workspace_id uuid, p_kind text, p_code text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_other uuid;
  v_record uuid;
  v_name text;
  v_answer jsonb;
begin
  -- before anything else is looked at, so that nobody without the right learns whether a code works
  perform public.command_actor(p_workspace_id, case p_kind when 'supplier' then 'managePurchases' else 'manageBillingCustomers' end,
    null, 'only someone who manages the customers or the suppliers makes one from a code');
  if p_kind is null or p_kind not in ('customer', 'supplier') then
    raise exception 'a code makes a customer or a supplier' using errcode = 'DKU07';
  end if;
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  -- a second session with this code waits here, and then reads what the first one made
  select c.workspace_id into v_other from public.billing_party_link_codes c
   where c.code_hash = public.billing_party_link_code_hash(p_code) for update;
  select o.record_id into v_record from public.business_links_of(p_kind, p_workspace_id) o where o.request_id = p_request_id;
  if v_record is null then
    if v_other is null then
      raise exception 'a customer or supplier is linked to another business that exists' using errcode = 'DKU06';
    end if;
    -- two codes of one business at the same time make one record
    perform public.business_link_pair_lock(p_workspace_id, v_other);
    select o.record_id into v_record from public.business_links_of(p_kind, p_workspace_id) o
     where o.target_id = v_other and o.state in ('requested', 'confirmed') order by o.state, o.requested_at, o.link_id limit 1;
  end if;
  if v_record is null then
    v_name := public.business_card_of(v_other) ->> 'legal_name';
    if p_kind = 'supplier' then
      v_record := public.save_supplier(p_workspace_id, null, v_name, '', 'vat', '', '', '', '', '', '');
    else
      v_record := public.billing_customer_create_v1(p_workspace_id, jsonb_build_object('company', v_name));
    end if;
  end if;
  if p_kind = 'supplier' then
    v_answer := public.request_party_link_v1(p_workspace_id, 'supplier', v_record, p_code, p_request_id);
    select s.name into v_name from public.suppliers s where s.id = v_record;
  else
    v_answer := public.request_billing_party_link_by_code_v1(p_workspace_id, v_record, p_code, p_request_id);
    v_name := public.billing_party_display_name(v_record);
  end if;
  return jsonb_build_object('record_id', v_record, 'link_id', v_answer -> 'link_id', 'state', v_answer -> 'state',
                            'name', v_name, 'replayed', v_answer -> 'replayed');
end;
$function$
