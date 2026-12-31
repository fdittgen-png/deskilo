-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_wish_follows(p_order_id uuid, p_terms jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with w as (
    select c.id, c.order_id, (c.payload - 'net_cents') || jsonb_build_object('lines', (select jsonb_agg(case when t.e ? 'unit_price_cents' then l.e - 'price_with_vat' || jsonb_strip_nulls(jsonb_build_object('unit_price_cents', t.e -> 'unit_price_cents', 'price_with_vat', t.e -> 'price_with_vat')) else l.e end order by l.i)
             from jsonb_array_elements(c.payload -> 'lines') with ordinality l(e, i) left join jsonb_array_elements(p_terms -> 'lines') t(e) on t.e ->> 'id' = l.e ->> 'id')) as terms
      from public.interworkspace_changes c where c.order_id = p_order_id and c.side = 'buyer' and c.kind = 'revise' and c.state = 'pending'
  ), n as (
    select w.id, w.order_id, w.terms || coalesce((select jsonb_build_object('net_cents', sum(public.interworkspace_line_net(e))::bigint)
             from jsonb_array_elements(w.terms -> 'lines') e having bool_and(e ? 'unit_price_cents')), '{}') as terms, w.terms = p_terms - 'net_cents' as done from w
  )
  update public.interworkspace_changes c set payload = n.terms, digest = encode(sha256(convert_to(n.terms::text, 'UTF8')), 'hex'),
    limits = case when c.limits is not null and n.terms <> c.payload
      -- the limit stays beside a wish that no longer asks, so that it is weighed the next time too
      then (c.limits - '{asks,over,was,now,line}'::text[]) || public.interworkspace_weigh(o, 'buyer', n.terms, c.limits - '{asks,over,was,now,line}'::text[]) else c.limits end,
    state = case when n.done then 'applied' else c.state end, agreed_at = case when n.done then coalesce(c.agreed_at, public.business_now(o.workspace_id)) else c.agreed_at end,
    answered_at = case when n.done then public.business_now(o.workspace_id) end from n join public.interworkspace_orders o on o.id = n.order_id where n.id = c.id;
$function$
