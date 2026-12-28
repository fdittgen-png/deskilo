-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_addresses_set(p_workspace_id uuid, p_subject uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_choice jsonb := p_header #> '{addresses,delivery}';
  v_country text;
  v_party jsonb;
  v_own jsonb;
  v_row public.customer_addresses;
begin
  if (p_header ->> 'delivery_mode') is distinct from 'delivered' then return p_header - 'addresses'; end if;
  if p_header #> '{addresses,invoice}' is not null then return p_header; end if;
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  -- where the invoice reads the customer's address: the billing party, the person's profile, the managed identity
  v_party := coalesce(public.billing_party_buyer(p_workspace_id, p_subject),
    (select to_jsonb(p) from public.profiles p join public.members m on m.user_id = p.id
      where m.id = p_subject and m.workspace_id = p_workspace_id),
    (select mi.identity from public.managed_identities mi join public.members m on m.id = mi.member_id
      where m.id = p_subject and m.workspace_id = p_workspace_id), '{}'::jsonb);
  v_own := '{"street": "", "postal_code": "", "city": "", "subdivision": "", "country_code": ""}'::jsonb
           || public.postal_address_clean(v_party);
  -- a profile from before the address had fields holds it as one text
  if v_own ->> 'street' = '' and v_own ->> 'postal_code' = '' and v_own ->> 'city' = '' then
    v_own := v_own || jsonb_build_object('street', btrim(coalesce(v_party ->> 'address', '')));
  end if;
  -- an address without a country is in the business's, as on the invoice
  v_own := v_own || jsonb_build_object(
    'recipient', coalesce(public.standalone_invoice_buyer(p_workspace_id, p_subject) ->> 'name', ''),
    'country_code', coalesce(nullif(v_own ->> 'country_code', ''), v_country))
    || case when v_own ->> 'country_code' = '' then '{"country_assumed": true}'::jsonb else '{}'::jsonb end;
  if v_choice ->> 'source' = 'saved' then
    select * into v_row from public.customer_addresses a
     where a.id = (v_choice ->> 'address_id')::uuid and a.workspace_id = p_workspace_id and a.member_id = p_subject
       and a.archived_at is null;
    if v_row.id is null then
      raise exception 'the goods go to an address of the customer' using errcode = 'DKQ06', detail = 'delivery_address';
    end if;
  elsif v_choice is null then
    select * into v_row from public.customer_addresses a
     where a.workspace_id = p_workspace_id and a.member_id = p_subject and a.default_for_delivery;
  end if;
  if v_row.id is null and v_own ->> 'street' = '' and v_own ->> 'postal_code' = '' and v_own ->> 'city' = '' then
    return p_header - 'addresses';
  end if;
  return p_header || jsonb_build_object('addresses', jsonb_build_object('invoice', v_own, 'delivery',
    case when v_row.id is null then v_own || '{"source": "customer"}'::jsonb
         else jsonb_build_object('source', 'saved', 'address_id', v_row.id, 'label', v_row.label,
                'recipient', coalesce(nullif(v_row.recipient, ''), v_own ->> 'recipient'), 'street', v_row.street,
                'postal_code', v_row.postal_code, 'city', v_row.city, 'subdivision', v_row.subdivision,
                'country_code', coalesce(nullif(v_row.country_code, ''), v_country), 'phone', v_row.phone, 'note', v_row.note)
                || case when v_row.country_code = '' then '{"country_assumed": true}'::jsonb else '{}'::jsonb end
    end));
end;
$function$
