-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_free_missing(p_customer text, p_seller text, p_from text, p_to text, p_sale jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_missing text[] := '{}';
  v_from text := public.goods_place_state(p_from, p_sale ->> 'from_postal', (p_sale ->> 'on')::date);
  v_place text := public.goods_place_state(p_to, p_sale ->> 'to_postal', (p_sale ->> 'on')::date);
  v_number text := public.eu_country_code(public.vies_vat_parts(p_sale ->> 'vat_id', '') ->> 'country');
  v_union boolean := public.is_eu_country(p_to);
begin
  if p_to = '' or public.country_known(p_to, 'postal') is not true then return array['delivery_country']; end if;
  if coalesce((p_sale ->> 'deposit')::boolean, false) then return array['deposit']; end if;
  if 'open' in (v_from, v_place) then
    return array['territory'];
  end if;
  if p_sale ->> 'sender' is null then v_missing := array['sender']; end if;
  -- a place that may lie outside the VAT of its country is neither taken for a usual one nor refused: its code is asked for
  if v_from = 'asked' then v_missing := v_missing || 'from_postal_code'::text; end if;
  if v_place = 'asked' then v_missing := v_missing || 'postal_code'::text; end if;
  if not v_union then
    return case when p_sale ->> 'sender' in ('customer', 'carrier_customer') then array['sender_customer'] else v_missing end;
  end if;
  if p_sale ->> 'capacity' = 'consumer' then return array['private']; end if;
  -- goods that end in a third country may be a chain of three businesses, and nothing here can tell
  if p_customer <> p_to then return array['third_country']; end if;
  if coalesce(p_sale ->> 'capacity', '') <> 'business' then v_missing := v_missing || 'buyer_capacity'::text; end if;
  return v_missing || case
    when coalesce(p_sale ->> 'vat_id', '') = '' then array['buyer_vat_id']
    when v_number = p_seller then array['vat_id_home']
    when not public.is_eu_country(v_number) then array['vat_id_country']
    else case p_sale ->> 'check' when 'valid' then '{}'::text[] when 'invalid' then array['vat_id_invalid']
           when 'no_answer' then array['vat_check_no_answer'] else array['vat_check'] end end;
end
$function$
