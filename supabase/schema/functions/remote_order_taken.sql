-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_taken(l remote_business_links, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_kind text := p_body ->> 'kind';
  v_ref uuid := case when pg_input_is_valid(coalesce(p_body ->> 'order_ref', ''), 'uuid') then (p_body ->> 'order_ref')::uuid end;
begin
  if v_kind not in ('order.place', 'order.withdraw', 'order.confirmed', 'order.declined') then
    return '{"outcome": "unknown_kind"}';
  elsif (l.side = 'seller') <> (v_kind in ('order.place', 'order.withdraw')) then
    return '{"outcome": "wrong_side"}';
  elsif v_ref is null then
    return '{"outcome": "malformed"}';
  elsif v_kind = 'order.place' then
    return public.remote_order_placed(l, v_ref, p_body);
  elsif v_kind = 'order.withdraw' then
    return public.remote_order_withdrawn(l, v_ref);
  end if;
  return jsonb_build_object('outcome', public.remote_order_answer((select o.id from public.remote_orders o where o.workspace_id = l.workspace_id
           and o.link_id = l.link_id and o.order_ref = v_ref), split_part(v_kind, '.', 2), p_body ->> 'fingerprint', p_body));
end;
$function$
