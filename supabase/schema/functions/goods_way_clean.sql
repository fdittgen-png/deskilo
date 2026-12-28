-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_way_clean(p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_way jsonb := nullif(p_header -> 'goods_way', 'null'::jsonb);
  v_to text := public.eu_country_code(v_way ->> 'to');
begin
  if v_way is null then return p_header; end if;
  if jsonb_typeof(v_way) <> 'object' or v_way - 'sender' - 'to' <> '{}'::jsonb then
    raise exception 'the way of goods is who sends them and where they go' using errcode = 'DKQ06', detail = 'goods_way';
  end if;
  if coalesce(v_way ->> 'sender', '') not in ('', 'business', 'customer', 'carrier_business', 'carrier_customer') then
    raise exception 'say who sends the goods' using errcode = 'DKQ06', detail = 'goods_way_sender';
  end if;
  if v_to <> '' and public.country_known(v_to, 'postal') is not true then
    raise exception 'say which country the goods go to' using errcode = 'DKQ06', detail = 'goods_way_to';
  end if;
  return p_header || jsonb_build_object('goods_way', jsonb_strip_nulls(jsonb_build_object(
    'sender', nullif(v_way ->> 'sender', ''), 'to', nullif(v_to, ''))));
end
$function$
