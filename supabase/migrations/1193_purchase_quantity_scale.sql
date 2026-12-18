-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one trigger on purchase_order_lines; record_purchase_order_receipt_v1 patched at one anchor; one internal function.
-- An app of the last release records deliveries and saves orders as before: it sends at most six decimals, and a
-- quantity with more, or a line named twice, is refused with DKX12, which it shows as a refusal of the line's quantities.
-- The upgrade rounds the received and rejected totals of an order line that hold more than six decimals, each change
-- recorded in database_authority_audit.)
--
-- #4973 -- a quantity of purchasing holds at most the six decimals of the stock ledger, and a delivery names a line once:
--   1. record_purchase_order_receipt_v1 refuses, before it writes anything, a line named twice in p_lines (DKX12,
--      problem 'duplicate', naming the line; before, the second insert met the unique key of the receipt line and
--      raised a raw 23505), and an accepted or rejected quantity with more than six decimals (DKX12, problem 'scale',
--      naming the first such line). record_receipt_and_put_away_v1 calls it, so the combined delivery refuses the same.
--   2. An order line's quantity, received quantity or rejected quantity with more than six decimals is refused when it
--      is written (DKX12, problem 'scale', naming the line): a trigger on purchase_order_lines, so every writer meets it
--      (save_purchase_order_v1 is the order form's). A value already stored is judged only when it changes, so a line
--      stored before this file stays readable and receivable.
--   3. The one-off data check (purchase_quantity_scale_repair, run once below): an order line whose received or rejected
--      total has more than six decimals -- a delivery recorded from a binary float, 0.1 then 0.19999999999999998 --
--      has that total rounded to six decimals, half away from zero (round(numeric, 6)), with an audit line naming the
--      business, the order, the line and both values. An order left `partly_received` although each of its lines has
--      arrived or been rejected in full is then `received` (its revision moves on), with its own audit line. The
--      receipt lines keep what was recorded (they are append-only evidence), and an ordered quantity is left as it was
--      (a sent order's lines are frozen); nothing fails on an existing row.
--
-- The app checks the same before it sends (lib/features/money/domain/purchase_order.dart, lineQuantityDecimals; a
-- delivery's quantities are exact to six decimals already, purchase_match.dart).

-- ── 2. an order line's quantities ──────────────────────────────────────────────
create or replace function public.purchase_order_lines_scale()
returns trigger
language plpgsql
set search_path = public
as $fn$
begin
  if (scale(new.quantity) > 6 and (tg_op = 'INSERT' or new.quantity is distinct from old.quantity))
     or (scale(new.received_quantity) > 6
         and (tg_op = 'INSERT' or new.received_quantity is distinct from old.received_quantity))
     or (scale(new.rejected_quantity) > 6
         and (tg_op = 'INSERT' or new.rejected_quantity is distinct from old.rejected_quantity)) then
    perform public.refuse('DKX12', jsonb_build_object('line_no', new.line_no, 'problem', 'scale'),
      format('line %s has a quantity with more than six decimals', new.line_no));
  end if;
  return new;
end;
$fn$;
revoke execute on function public.purchase_order_lines_scale() from public, anon, authenticated;

drop trigger if exists purchase_order_lines_scale on public.purchase_order_lines;
create trigger purchase_order_lines_scale
  before insert or update of quantity, received_quantity, rejected_quantity on public.purchase_order_lines
  for each row execute function public.purchase_order_lines_scale();

-- ── 1. a delivery: each line once, six decimals at most ───────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then
    return replace(p_def, p_old, p_new);
  end if;
  if position(p_old in p_def) > 0 then
    return null;
  end if;
  -- the hosted body and the replay from empty may wrap lines differently: every whitespace run is whitespace
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'));
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare
  v_def text := pg_get_functiondef('public.record_purchase_order_receipt_v1(uuid, uuid, integer, date, jsonb, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  insert into public.purchase_order_receipts (workspace_id, order_id, received_on, note, actor_member_id)$o$,
    $n$  -- #4973: each order line once, each quantity at most six decimals: refused before anything is written
  for e in select jsonb_build_object('line_no', (x.value ->> 'line_no')::int)
             from jsonb_array_elements(p_lines) x
            where x.value ->> 'line_no' is not null
            group by (x.value ->> 'line_no')::int having count(*) > 1
            order by (x.value ->> 'line_no')::int limit 1 loop
    perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'duplicate'),
      format('line %s is named twice in one delivery', e ->> 'line_no'));
  end loop;
  for e in select x.value from jsonb_array_elements(p_lines) with ordinality x
            where scale(nullif(x.value ->> 'quantity', '')::numeric) > 6
               or scale(nullif(x.value ->> 'rejected_quantity', '')::numeric) > 6
            order by x.ordinality limit 1 loop
    perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'scale'),
      format('line %s has a quantity with more than six decimals', e ->> 'line_no'));
  end loop;
  insert into public.purchase_order_receipts (workspace_id, order_id, received_on, note, actor_member_id)$n$);
  if v_def is null then
    raise exception '#4973: the receipt insert of record_purchase_order_receipt_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── 3. the one-off data check ─────────────────────────────────────────────────
-- Rounds to six decimals the received and rejected totals of each order line that hold more, completes an order left
-- partly received although every line has arrived or been rejected in full, and records each change in
-- database_authority_audit. Answers how many lines were rounded. Internal: run once by this file; no client calls it.
create or replace function public.purchase_quantity_scale_repair()
returns integer
language plpgsql
security definer
set search_path = public
as $fn$
declare
  r record;
  v_rounded integer := 0;
begin
  for r in
    select l.id, l.workspace_id, l.order_id, l.line_no, l.received_quantity, l.rejected_quantity
      from public.purchase_order_lines l
     where scale(l.received_quantity) > 6 or scale(l.rejected_quantity) > 6
     order by l.order_id, l.line_no
       for update
  loop
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'purchase_quantity_rounded', 'schema upgrade',
            jsonb_build_object('workspace_id', r.workspace_id, 'order_id', r.order_id, 'line_no', r.line_no,
              'received_before', r.received_quantity::text, 'rejected_before', r.rejected_quantity::text,
              'received_after', (case when scale(r.received_quantity) > 6 then round(r.received_quantity, 6)
                                      else r.received_quantity end)::text,
              'rejected_after', (case when scale(r.rejected_quantity) > 6 then round(r.rejected_quantity, 6)
                                      else r.rejected_quantity end)::text));
    update public.purchase_order_lines
       set received_quantity = case when scale(received_quantity) > 6 then round(received_quantity, 6)
                                    else received_quantity end,
           rejected_quantity = case when scale(rejected_quantity) > 6 then round(rejected_quantity, 6)
                                    else rejected_quantity end
     where id = r.id;
    v_rounded := v_rounded + 1;
  end loop;
  for r in
    select o.id, o.workspace_id
      from public.purchase_orders o
     where o.state = 'partly_received'
       and not exists (select 1 from public.purchase_order_lines l
                        where l.order_id = o.id and l.received_quantity + l.rejected_quantity < l.quantity)
     order by o.id
       for update
  loop
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'purchase_order_completed', 'schema upgrade',
            jsonb_build_object('workspace_id', r.workspace_id, 'order_id', r.id,
              'reason', 'every line arrived or was rejected in full'));
    update public.purchase_orders set state = 'received', revision = revision + 1 where id = r.id;
  end loop;
  return v_rounded;
end;
$fn$;
revoke execute on function public.purchase_quantity_scale_repair() from public, anon, authenticated;

select public.purchase_quantity_scale_repair();

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1193);
