-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_placed(l remote_business_links, p_ref uuid, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
  v_terms jsonb := p_body -> 'terms';
  v_mine text := (select w.currency_code from public.workspaces w where w.id = l.workspace_id);
  v_order uuid;
begin
  if not coalesce(p_body ->> 'fingerprint' = public.remote_order_fingerprint(v_terms), false) then
    return '{"outcome": "malformed"}';
  end if;
  select * into r from public.remote_orders o where o.workspace_id = l.workspace_id and o.link_id = l.link_id and o.order_ref = p_ref for update;
  if r.id is not null and r.fingerprint = '' then
    -- it was taken back before it arrived: nobody reads its terms any more, so none that nobody checked are kept
    update public.remote_orders o set fingerprint = p_body ->> 'fingerprint' where o.id = r.id returning * into r;
  end if;
  if r.id is not null then
    if r.fingerprint <> p_body ->> 'fingerprint' then
      if r.state in ('open', 'confirmed') then perform public.remote_order_check(r.id, 'terms_differ'); end if;
      return '{"outcome": "terms_differ"}';
    end if;
    return jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('currency', v_mine));
  elsif not (public.feature_effective(l.workspace_id, 'businessesOnOtherServers') and public.feature_effective(l.workspace_id, 'salesOrders')) then
    return '{"outcome": "not_available"}';
  elsif public.business_environment(l.workspace_id) is distinct from l.peer_environment then
    return '{"outcome": "environment_differs"}';
  elsif jsonb_typeof(v_terms -> 'lines') = 'array' and jsonb_array_length(v_terms -> 'lines') > public.remote_order_max_lines() then
    return '{"outcome": "too_many_lines"}';
  elsif not public.remote_order_terms_ok(v_terms) then
    return '{"outcome": "malformed"}';
  elsif v_terms ->> 'currency' <> v_mine then
    return jsonb_build_object('outcome', 'currency_differs', 'answer', jsonb_build_object('currency', v_mine));
  -- one order after the other: business_inbox_accept holds the row of the link until the order is kept
  -- an order that has to be looked at counts as open until its draft is answered
  elsif (select count(*) from public.remote_orders o left join public.customer_orders c on c.id = o.sales_order_id
          where o.workspace_id = l.workspace_id and o.link_id = l.link_id and o.side = 'seller' and (o.state = 'open' or o.state = 'check' and c.status = 'draft'))
        >= (public.setting_value(l.workspace_id, 'sales.open_orders_per_connection') #>> '{}')::integer then
    -- every server knows the word; one that knows the reason too says it to its people
    return '{"outcome": "order_refused", "answer": {"reason": "too_many_open"}}';
  end if;
  begin
    v_order := (public.interworkspace_make_sales_order_core(l.workspace_id, l.agreed_by, l.member_id, jsonb_set(v_terms, '{lines}',
      (select jsonb_agg(public.remote_order_line_here(l.workspace_id, l.member_id, e) order by i)
         from jsonb_array_elements(v_terms -> 'lines') with ordinality x(e, i))), p_ref) ->> 'order_id')::uuid;
    perform public.remote_order_draft_plain(v_order);
  -- each code that ends in 000 stands for its class: a refusal of the business rules here, or a value that does not fit
  exception when sqlstate 'DK000' or plpgsql_error or data_exception or integrity_constraint_violation or object_not_in_prerequisite_state or insufficient_privilege then
    raise log 'order % of another server makes no draft: % %', p_ref, sqlstate, sqlerrm;
    return '{"outcome": "order_refused"}';
  end;
  insert into public.remote_orders (workspace_id, link_id, order_ref, generation, side, sales_order_id, state, terms, fingerprint, lines)
  values (l.workspace_id, l.link_id, p_ref, l.generation, 'seller', v_order, 'open', v_terms, p_body ->> 'fingerprint',
          (select jsonb_agg(public.remote_order_line_found(l.workspace_id, l.member_id, e) order by i) from jsonb_array_elements(v_terms -> 'lines') with ordinality x(e, i)));
  return jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('currency', v_mine));
end;
$function$
