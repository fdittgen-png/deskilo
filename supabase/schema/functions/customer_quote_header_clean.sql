-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_header_clean(p_workspace_id uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'a quote header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  if coalesce(p_header -> 'requested_on', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'requested_on') <> 'string' or public.document_day(p_header ->> 'requested_on') is null) then
    raise exception 'the day the goods are wanted by is a calendar day' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  -- how the goods change hands and where they go
  p_header := public.document_handover_clean(p_header);
  -- the automatic charges this quote does without
  p_header := public.document_charges_declined_clean(p_header);
  for v_key in select jsonb_object_keys(p_header - 'requested_on' - 'delivery_mode' - 'delivery_term' - 'goods_way' - 'buyer_vat_id' - 'addresses' - 'charges_declined') loop
    raise exception 'this quote header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  if coalesce(p_header -> 'requested_on', 'null'::jsonb) <> 'null'::jsonb then
    return p_header || jsonb_build_object('requested_on', public.document_day(p_header ->> 'requested_on'));
  end if;
  return p_header;
end
$function$
