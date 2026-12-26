-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_address_v1(p_workspace_id uuid, p_request_id uuid, p_subject uuid, p_address jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_id text;
  v_subject uuid;
  v_in jsonb;
  v_digest text;
  v_done jsonb;
  v_row public.customer_addresses;
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_address is null or jsonb_typeof(p_address) <> 'object' then
    raise exception 'an address is an object of named fields' using errcode = 'DKU14', detail = 'address';
  end if;
  v_digest := md5(concat_ws('|', p_workspace_id, coalesce(p_subject::text, ''), p_address));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_address_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_address ->> 'id', '') is null then
    perform public.require_feature(p_workspace_id, 'billingCustomers');
  end if;
  -- the customer is held until the end, so two saves of its addresses follow each other and the later default wins
  select m.id into v_subject from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace_id and public.customer_record_kept(m)
   for update;
  if v_subject is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  v_id := nullif(p_address ->> 'id', '');
  if v_id is not null then
    -- a text that is no id names no address of the customer
    if v_id ~ v_uuid then
      select * into v_row from public.customer_addresses a
       where a.id = v_id::uuid and a.workspace_id = p_workspace_id and a.member_id = v_subject
       for update;
    end if;
    if v_row.id is null then raise exception 'unknown address' using errcode = 'DKU15'; end if;
    if v_row.revision::text is distinct from (p_address ->> 'revision') then
      raise exception 'the address changed since it was read' using errcode = 'DKU05', detail = v_row.revision::text;
    end if;
  end if;
  if p_address ? 'default_for_delivery' and jsonb_typeof(p_address -> 'default_for_delivery') <> 'boolean' then
    raise exception 'an address is the default or it is not' using errcode = 'DKU14', detail = 'default_for_delivery';
  end if;
  v_in := public.postal_address_clean(p_address) || coalesce((
    select jsonb_object_agg(k, btrim(p_address ->> k)) from unnest(array['label', 'recipient', 'phone', 'note']) k
     where jsonb_typeof(p_address -> k) = 'string'), '{}'::jsonb);
  v_row.label := coalesce(v_in ->> 'label', v_row.label, '');
  v_row.recipient := coalesce(v_in ->> 'recipient', v_row.recipient, '');
  v_row.street := coalesce(v_in ->> 'street', v_row.street, '');
  v_row.postal_code := coalesce(v_in ->> 'postal_code', v_row.postal_code, '');
  v_row.city := coalesce(v_in ->> 'city', v_row.city, '');
  v_row.subdivision := coalesce(v_in ->> 'subdivision', v_row.subdivision, '');
  v_row.country_code := coalesce(v_in ->> 'country_code', v_row.country_code, '');
  v_row.phone := coalesce(v_in ->> 'phone', v_row.phone, '');
  v_row.note := coalesce(v_in ->> 'note', v_row.note, '');
  v_row.default_for_delivery := coalesce((p_address ->> 'default_for_delivery')::boolean, v_row.default_for_delivery, false);
  perform public.customer_address_check(v_row);
  if v_row.default_for_delivery then
    update public.customer_addresses set default_for_delivery = false, revision = revision + 1
     where member_id = v_subject and default_for_delivery and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.customer_addresses (workspace_id, member_id, label, recipient, street, postal_code, city,
                                           subdivision, country_code, phone, note, default_for_delivery)
    values (p_workspace_id, v_subject, v_row.label, v_row.recipient, v_row.street, v_row.postal_code, v_row.city,
            v_row.subdivision, v_row.country_code, v_row.phone, v_row.note, v_row.default_for_delivery)
    returning * into v_row;
  else
    update public.customer_addresses
       set label = v_row.label, recipient = v_row.recipient, street = v_row.street, postal_code = v_row.postal_code,
           city = v_row.city, subdivision = v_row.subdivision, country_code = v_row.country_code, phone = v_row.phone,
           note = v_row.note, default_for_delivery = v_row.default_for_delivery, revision = revision + 1
     where id = v_row.id
    returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_address_save', v_digest,
                               public.customer_address_json(v_row));
end;
$function$
