-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one setting, two functions restated and one patched. An app of the last release shows the general words for an order that was
--  not taken because the supplier has enough open ones; its draft can be sent again as before)
--
-- Received invoice files are counted in Me for those who act on them, and a connection to a business on another server holds a
-- set number of open orders.
--
--   * einvoice_inbox_rights: the files are for who approves expenses and sees the finances, as matching, rejecting and
--     What needs you ask it.
--   * remote_order_placed: when as many orders of one connection wait for an answer as the business chose, the next one makes no
--     draft and nothing of it is kept. The answer is order_refused, which every server knows, with the reason beside it.
--   * remote_order_settled: the sending side makes an outcome of its own of that reason.

-- ── 1. how many orders of one connection may wait ───────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sales.open_orders_per_connection', 'int', '200'::jsonb, 1, 10000, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'orders between servers (#5771)', 'How many orders of one connection to a business on another server may wait for an answer at the same time. When as many wait, the next one is not taken and the customer can send it again later. A lower number leaves the orders that wait as they are.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 2. received files are for who acts on them ──────────────────────────────────────────────────────────────────────
-- What of the received e-invoices the signed-in person can act on: the files (matched, rejected or taken over), and the
-- invoices of linked businesses. Both are for who approves expenses and sees the finances; each has its own functions.
-- restates 1385: the files ask for approving expenses
CREATE OR REPLACE FUNCTION public.einvoice_inbox_rights(p_workspace_id uuid, OUT files boolean, OUT linked boolean)
 RETURNS record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.feature_effective(p_workspace_id, 'invoicing')
           and public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery')
           and public.has_permission(p_workspace_id, 'approveExpenses')
           and public.has_permission(p_workspace_id, 'viewFinances'),
         public.feature_effective(p_workspace_id, 'purchases')
           and public.has_permission(p_workspace_id, 'approveExpenses')
           and public.has_permission(p_workspace_id, 'viewFinances');
$function$;
revoke execute on function public.einvoice_inbox_rights(uuid) from public, anon, authenticated;

-- ── 3. the business that receives ───────────────────────────────────────────────────────────────────────────────────
-- An order of a customer on another server: one that is known is answered as it stands, one that can be taken makes a draft, and
-- any other is answered with a word and leaves nothing. At most as many of one connection wait as the business chose; one that has
-- to be looked at is among them until it is answered.
-- restates 1494: one more answer before the draft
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
$function$;
revoke execute on function public.remote_order_placed(public.remote_business_links, uuid, jsonb) from public, anon, authenticated;

-- ── 4. the business that sends ──────────────────────────────────────────────────────────────────────────────────────
-- Puts text into a function at an anchor; null when the anchor is not there exactly once.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
do $patch$
declare
  v_def text := pg_get_functiondef('public.remote_order_settled(public.business_outbox, text, jsonb)'::regprocedure);
begin
  -- the reason a supplier gives beside its refusal becomes the outcome that is kept and shown
  v_def := pg_temp.anchor_replace(v_def, $a$    return false;
  end if;
$a$, $a$    return false;
  end if;
  if o.kind = 'order.place' and p_outcome = 'order_refused' and p_answer ->> 'reason' = 'too_many_open' then
    p_outcome := 'too_many_open_orders';
  end if;
$a$);
  if v_def is null then
    raise exception 'remote_order_settled: the anchor is not there exactly once' using errcode = 'DK409';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1536);
