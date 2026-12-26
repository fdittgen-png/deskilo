-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customer_make(p_workspace uuid, p_party jsonb, p_capacity text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_party jsonb;
  v_id uuid;
begin
  perform public.billing_manage_guard(p_workspace);
  if p_capacity is not null and p_capacity not in ('business', 'consumer') then
    perform public.refuse('DKG11', '{"field": "capacity", "reason": "unknown"}'::jsonb, 'unknown customer capacity');
  end if;
  -- The capacity decides the tax treatment of what is billed: it stays with the right that already sets it
  -- (set_member_customer_capacity).
  if p_capacity is not null and not public.has_permission(p_workspace, 'issueInvoices') then
    raise exception 'setting the customer capacity needs the right to issue invoices' using errcode = 'DKN01';
  end if;
  v_party := public.billing_party_clean(p_party);
  if coalesce(v_party ->> 'company', '') = '' and coalesce(v_party ->> 'first_name', '') = ''
     and coalesce(v_party ->> 'last_name', '') = '' then
    raise exception 'a billing customer needs a name or a company' using errcode = 'DKU03';
  end if;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct,
                              overage_policy, customer_capacity)
  values (p_workspace, null, false, 'customer', 'delegated', 0, 'blocked', p_capacity)
  returning id into v_id;
  update public.members set member_number = public.next_document_number(p_workspace, 'member')
   where id = v_id and member_number = '';
  insert into public.billing_parties (member_id, workspace_id, courtesy, first_name, last_name, company,
                                      street, postal_code, city, subdivision, country_code, vat_id,
                                      legal_id, email, phone)
  select v_id, p_workspace, coalesce(v_party ->> 'courtesy', ''), coalesce(v_party ->> 'first_name', ''),
         coalesce(v_party ->> 'last_name', ''), coalesce(v_party ->> 'company', ''),
         coalesce(v_party ->> 'street', ''), coalesce(v_party ->> 'postal_code', ''),
         coalesce(v_party ->> 'city', ''), coalesce(v_party ->> 'subdivision', ''),
         upper(coalesce(v_party ->> 'country_code', '')), coalesce(v_party ->> 'vat_id', ''),
         coalesce(v_party ->> 'legal_id', ''), coalesce(v_party ->> 'email', ''),
         coalesce(v_party ->> 'phone', '');
  return v_id;
end
$function$
