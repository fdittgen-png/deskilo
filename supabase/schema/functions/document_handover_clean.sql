-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_handover_clean(p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_sent jsonb := nullif(p_header -> 'addresses', 'null'::jsonb);
  v_choice jsonb := p_header #> '{addresses,delivery}';
  v_ok boolean;
begin
  if coalesce(p_header -> 'delivery_mode', 'null'::jsonb) not in
       ('null'::jsonb, '"as_is"'::jsonb, '"counter"'::jsonb, '"pickup"'::jsonb, '"delivered"'::jsonb) then
    raise exception 'goods change hands as they are, at the counter, by pick-up or delivered' using errcode = 'DKQ06',
      detail = 'delivery_mode';
  end if;
  p_header := public.goods_way_clean(public.delivery_term_clean(p_header));
  if v_sent is null then return p_header; end if;
  if jsonb_typeof(v_sent) = 'object' and v_sent ? 'invoice' then return p_header - 'addresses'; end if;
  -- an address is chosen, never written: a text sent beside the choice would be a second truth about the customer
  v_ok := jsonb_typeof(v_sent) = 'object' and jsonb_typeof(v_choice) is not distinct from 'object';
  if v_ok then
    v_ok := v_sent - 'delivery' = '{}'::jsonb and v_choice - 'source' - 'address_id' = '{}'::jsonb
            and case v_choice ->> 'source'
                  when 'customer' then v_choice ->> 'address_id' is null
                  when 'saved' then coalesce(v_choice ->> 'address_id' ~ v_uuid, false)
                  else false end;
  end if;
  if not v_ok then
    raise exception 'a document chooses the customer''s own address or one of its saved ones' using errcode = 'DKQ06',
      detail = 'addresses';
  end if;
  return p_header;
end;
$function$
