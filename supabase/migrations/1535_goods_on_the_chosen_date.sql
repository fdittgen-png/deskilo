-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- Goods and orders of a test business follow its chosen date: stock, purchases, deliveries, orders between two businesses. There the
-- business that acts gives the time. What is on its way to another server keeps real time.

-- What a function asks for: every now() of it becomes the time of its business. The number of places is part of the line: a function
-- that somebody changed meanwhile stops here instead of being changed in half.
create or replace function pg_temp.on_business_time(p_moment text, p_functions text) returns void language plpgsql as $fn$
declare
  f text;
  v_name text;
  v_places integer;
  v_def text;
begin
  foreach f in array string_to_array(p_functions, ', ') loop
    v_name := split_part(f, ' ', 1);
    v_places := split_part(f, ' ', 2)::integer;
    select pg_get_functiondef(p.oid) into strict v_def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_name;
    if (length(v_def) - length(replace(v_def, 'now()', ''))) <> v_places * length('now()') then
      raise exception '%: not % places that ask for the time', v_name, v_places using errcode = 'DKG11';
    end if;
    execute replace(v_def, 'now()', 'public.business_now(' || p_moment || ')');
  end loop;
end
$fn$;
revoke execute on function pg_temp.on_business_time(text, text) from public, anon;

do $times$
declare r record;
begin
  for r in select * from (values
('p_workspace_id', 'cancel_customer_order_core 1, cancel_purchase_order_core 1, close_customer_order_rest_v1 3, close_purchase_order_rest_v1 1, confirm_customer_order_v1 2, credit_note_goods_settle 2, deliver_goods_v1 1, interworkspace_carry_out 3, invoice_credit_goods_return 2, invoice_goods_again 1, invoice_goods_return 2, mark_purchase_order_sent_v1 1, record_purchase_order_receipt_v1 1, save_purchase_order_core 1, send_customer_quote_v1 2, set_delivery_tracking_v1 1, standalone_invoice_goods_post 1, stock_apply_lines 1, stock_count_decide_v1 2, stock_fefo_proposal_v1 1, stock_hu_move_v1 1, stock_move_v1 2, stock_open 2, stock_pieces_move 1, stock_put_away_apply 1, stock_return_v1 2, stock_tag_bind_v1 1, stock_tag_retire_v1 1, stock_take_in_tree 1, stock_take_out 2, stock_transfer_load_v1 1, stock_transfer_receive_v1 1, stock_transfer_v1 2, stock_value_at_v1 3, stock_where_is_v1 1'),
  ('new.workspace_id', 'apply_stock_on_confirm 2, interworkspace_purchase_changed 4, interworkspace_sale_changed 6, services_stock_ledger_after 1, services_stock_ledger_before 1'),
  ('r.workspace_id', 'remote_order_confirm_v1 1, remote_order_decline_v1 1, remote_order_line_choose_v1 1, remote_order_seen_v1 1'),
  ('p_row.buyer_workspace_id', 'interworkspace_accept 2'),
  ('p_order.buyer_workspace_id', 'interworkspace_into_purchase_order 2'),
  ('case p_side when ''seller'' then p_order.workspace_id else p_order.buyer_workspace_id end', 'interworkspace_say 1'),
  ('o.workspace_id', 'interworkspace_wish_follows 2, remote_order_answer 1'),
  ('b.workspace_id', 'purchase_bill_withdraw 1'),
  ('workspace_id', 'remote_order_check 1'),
  ('v_order.workspace_id', 'remote_order_send_v1 2'),
  ('l.workspace_id', 'remote_order_withdrawn 1'),
  ('t.workspace_id', 'stock_count_task_close 1'),
  ('v_pt.workspace_id', 'stock_reorder_check 1')
  ) t(moment, functions) loop
    perform pg_temp.on_business_time(r.moment, r.functions);
  end loop;
end
$times$;

-- Both kinds of time in one function, told apart by the line: a line with the pattern keeps real time and says why.
create or replace function pg_temp.by_line(p_function text, p_moment text, p_business integer, p_pattern text, p_real integer, p_reason text) returns void language plpgsql as $fn$
declare
  v text;
  v_lines text[];
  v_real integer := 0;
  v_business integer := 0;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  v_lines := string_to_array(v, E'\n');
  for i in 1 .. array_length(v_lines, 1) loop
    if v_lines[i] !~ '(now|clock_timestamp)\(\)' then continue; end if;
    if v_lines[i] ~ p_pattern then
      v_lines[i] := v_lines[i] || ' -- real time: ' || p_reason;
      v_real := v_real + 1;
    else
      v_business := v_business + (length(v_lines[i]) - length(replace(v_lines[i], 'now()', ''))) / length('now()');
      v_lines[i] := replace(v_lines[i], 'now()', 'public.business_now(' || p_moment || ')');
    end if;
  end loop;
  if v_real <> p_real or v_business <> p_business then
    raise exception '%: % lines keep real time and % places change', p_function, v_real, v_business using errcode = 'DKG11';
  end if;
  execute array_to_string(v_lines, E'\n');
end
$fn$;
select pg_temp.by_line('stock_valuation_v1', 'p_workspace_id', 1, 'clock_timestamp', 1, 'when it was worked out');
select pg_temp.by_line('stock_cycle_counts_due', 'v_ws', 1, 'clock_timestamp', 1, 'how long the job took');
select pg_temp.by_line('finish_purchase_order_send', 'v_send.workspace_id', 1, 'finished_at', 1, 'the end of an attempt to send');
select pg_temp.by_line('remote_order_settled', 'o.workspace_id', 3, 'settled_at', 2, 'the way to another server');
select pg_temp.by_line('remote_order_withdraw_v1', 'r.workspace_id', 2, 'settled_at', 1, 'the way to another server');

select public.set_deskilo_schema_version(1535);
