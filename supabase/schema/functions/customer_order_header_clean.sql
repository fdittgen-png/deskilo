-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_contact jsonb := p_header -> 'contact';
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'an order header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  if coalesce(p_header -> 'order_type', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'order_type') <> 'string'
          or (p_header ->> 'order_type') not in ('sales', 'return', 'project', 'retail')) then
    raise exception 'an order is a sales, return, project or retail order' using errcode = 'DKQ06', detail = 'order_type';
  end if;
  if coalesce(p_header -> 'returns_order_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'returns_order_id') <> 'string' or (p_header ->> 'returns_order_id') !~ v_uuid) then
    raise exception 'the order returned is named by its identity' using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  if coalesce(p_header -> 'project_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'project_id') <> 'string' or (p_header ->> 'project_id') !~ v_uuid) then
    raise exception 'the project is named by its identity' using errcode = 'DKQ06', detail = 'project_id';
  end if;
  -- the exact code of the reference: an amount is read with that currency's minor digits, so a code the reference does
  -- not hold could not be read at all
  if coalesce(p_header -> 'currency', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'currency') <> 'string'
          or not exists (select 1 from public.currency_reference c where c.code = p_header ->> 'currency')) then
    raise exception 'an order is in a currency of the reference' using errcode = 'DKQ06', detail = 'currency';
  end if;
  -- a word of the governed list; no method is said as null, never as an empty word, so a stored method is always one
  -- a payment could be recorded by
  if coalesce(p_header -> 'payment_method', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'payment_method') <> 'string'
          or not ((p_header ->> 'payment_method') = any (public.payment_method_ids()))) then
    raise exception 'an order is paid by a method of the list' using errcode = 'DKQ06', detail = 'payment_method';
  end if;
  -- the pattern says the whole rule, 0 to 100 with at most two decimals, so nothing else is ever read as a number
  if coalesce(p_header -> 'discount_percent', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'discount_percent') not in ('number', 'string')
          or (p_header ->> 'discount_percent') !~ '^(100(\.0{1,2})?|[0-9]{1,2}(\.[0-9]{1,2})?)$') then
    raise exception 'the discount on an order is 0 to 100 percent with at most two decimals' using errcode = 'DKQ06',
      detail = 'discount_percent';
  end if;
  -- the contact: what the copy holds, each part of its shape and length, as a contact of the customer would hold it;
  -- the e-mail in the address form the contacts take, so the copy can always be written to
  if coalesce(v_contact, 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(v_contact) <> 'object'
          or exists (select 1 from jsonb_object_keys(v_contact) k where k not in ('contact_id', 'name', 'email', 'phone'))
          or coalesce(jsonb_typeof(v_contact -> 'name'), 'null') <> 'string'
          or char_length(btrim(v_contact ->> 'name')) not between 1 and 120
          or coalesce(jsonb_typeof(v_contact -> 'contact_id'), 'null') not in ('null', 'string')
          or coalesce(v_contact ->> 'contact_id', '') !~ ('(' || v_uuid || ')|^$')
          or coalesce(jsonb_typeof(v_contact -> 'email'), 'null') not in ('null', 'string')
          or char_length(btrim(coalesce(v_contact ->> 'email', ''))) > 254
          or (btrim(coalesce(v_contact ->> 'email', '')) <> ''
              and btrim(v_contact ->> 'email') !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$')
          or coalesce(jsonb_typeof(v_contact -> 'phone'), 'null') not in ('null', 'string')
          or char_length(btrim(coalesce(v_contact ->> 'phone', ''))) > 40) then
    raise exception 'an order names its contact by a name, and may give an e-mail and a phone' using errcode = 'DKQ06',
      detail = 'contact';
  end if;
  -- whether parts of the order may be delivered, and charges asked for: each on, off or left to the customer
  if not public.sales_policies_valid(p_header -> 'policies') then
    raise exception 'the policies of an order are the known ones, each on or off' using errcode = 'DKQ06', detail = 'policies';
  end if;
  -- how the goods change hands and where they go
  p_header := public.document_handover_clean(p_header);
  -- the automatic charges this order does without
  p_header := public.document_charges_declined_clean(p_header);
  -- A key sent as JSON null is let through: the save reads it as the removal of that key. The kind's keys are the
  -- order's, not the header's: checked above, then left out of what the header keeps.
  for v_key in select jsonb_object_keys(p_header - 'order_type' - 'returns_order_id' - 'project_id' - 'currency'
                                                 - 'payment_method' - 'contact' - 'discount_percent' - 'policies'
                                                 - 'delivery_mode' - 'delivery_term' - 'goods_way' - 'buyer_vat_id' - 'addresses' - 'charges_declined') loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return (p_header - 'order_type' - 'returns_order_id' - 'project_id')
         || case when p_header ->> 'discount_percent' is null then '{}'::jsonb
                 else jsonb_build_object('discount_percent', trim_scale((p_header ->> 'discount_percent')::numeric)::text) end
         || case when p_header ? 'policies'
                 then jsonb_build_object('policies', public.sales_policies_clean(p_header -> 'policies'))
                 else '{}'::jsonb end;
end;
$function$
