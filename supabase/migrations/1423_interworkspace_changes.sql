-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table, new functions and new keys in what counterparts_v1 answers; an app of the last release shows a linked order
-- as before and leaves what waits to be answered to a newer one)
--
-- What two linked businesses change on an order they share, and how each of them agrees.
--
--   * interworkspace_changes keeps what one side changed or wishes: the terms, who agreed and when, and the purchase order's
--     terms before and after. At most one waits per side; a newer one takes its place.
--   * The seller's change is what its confirmed order says now. It is written with the confirmation, the closing of a rest or
--     the cancellation, and waits for the buyer. Accepted, it is written into the purchase order at once.
--   * The buyer's change is a wish (change_counterpart_v1): its order stays as it was sent. Accepted by the seller it becomes an
--     amended draft of the sales order. Once the seller confirms the same terms, both have agreed and the wish is written.
--   * Only such an agreed change moves a purchase order that was sent, and the two guards of the order say what may move: never
--     below what was received, and what a bill that waits or is approved charges keeps item, unit, price, rate and quantity.
--   * sync_state compares the two documents as they stand, in one function: in_sync, pending_seller or pending_buyer (who is
--     asked) or diverged with a reason. take_counterpart_v1 takes the other side's terms, send_counterpart_v1 sends one's own.
--   * What writes one of the two documents holds the pair, then their order, then the sales order, then the purchase order.
--   * A side may switch on, at its own link, that what the other sends is taken over by itself (set_counterpart_auto_v1): drafts,
--     changes and cancellations a person could accept as they are. A quote and all that is refused wait for a person.
--
-- Refusals beside those of 1411: DKQ19 the terms cannot be taken over (line_N_received, line_N_billed); DKQ20 not_open: the
-- document takes no change; draft_open: a change of the seller's own is open; no_order: the seller has made no order yet.
--
-- No bill, invoice, posting or payment is made here.

-- ── the tables ──────────────────────────────────────────────────────────────────────────────────────────

alter table public.interworkspace_orders
  drop constraint interworkspace_orders_sync_state_check,
  add constraint interworkspace_orders_sync_state_check check (sync_state in ('in_sync', 'pending_seller', 'pending_buyer', 'diverged')),
  add column sync_reason text not null default '' check (sync_reason in ('', 'terms', 'price', 'currency', 'cancelled', 'received', 'billed',
    'closed', 'sending', 'delivered', 'invoiced')),
  add column sync_detail jsonb not null default '{}' check (jsonb_typeof(sync_detail) = 'object'),
  add column line_matches jsonb not null default '{}' check (jsonb_typeof(line_matches) = 'object');
comment on column public.interworkspace_orders.sync_state is
  'How the two documents stand to each other after the last write: in_sync, pending_seller and pending_buyer (that side is asked), diverged.';
comment on column public.interworkspace_orders.sync_reason is 'Why the two differ, as a code: all the other side reads about it.';
comment on column public.interworkspace_orders.sync_detail is 'The line and the bill behind the reason. Read by the buyer''s side alone.';
comment on column public.interworkspace_orders.line_matches is 'Which line of the purchase order belongs to which line of the seller, by their ids.';

create table public.interworkspace_changes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  order_id uuid not null references public.interworkspace_orders(id) on delete cascade,
  side text not null check (side in ('seller', 'buyer')),
  number integer not null check (number >= 1),
  kind text not null check (kind in ('revise', 'cancel')),
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  digest text not null,
  state text not null default 'pending' check (state in ('pending', 'applied', 'refused', 'superseded')),
  reason text not null default '' check (char_length(reason) <= 500),
  made_by uuid references public.members(id) on delete set null,
  made_at timestamptz not null default clock_timestamp(),
  request_id uuid,
  agreed_by uuid references public.members(id) on delete set null,
  agreed_at timestamptz,
  answered_by uuid references public.members(id) on delete set null,
  answered_at timestamptz,
  answered_request_id uuid,
  answer_reason text not null default '' check (char_length(answer_reason) <= 500),
  refusal text not null default '',
  terms_before jsonb,
  terms_after jsonb,
  first_line integer,
  applying_xact xid8,
  automatic boolean not null default false,
  unique (order_id, side, number)
);
select public.ensure_system_columns('interworkspace_changes');
select public.ensure_table_guards('public.interworkspace_changes', array['issueInvoices']);
-- read through counterparts_v1 alone, which gives each side what it may read of it
revoke all on public.interworkspace_changes from public, anon, authenticated;
create unique index interworkspace_changes_waiting_key on public.interworkspace_changes (order_id, side) where state = 'pending';
create index interworkspace_changes_workspace_idx on public.interworkspace_changes (workspace_id, state);

comment on table public.interworkspace_changes is
  'What one of two linked businesses changed or wishes to change on their order, and the answer. workspace_id is the side that made it. Written and read through functions alone.';
comment on column public.interworkspace_changes.reason is 'What the side that cancelled or closed the rest said about it; the other side reads it.';
comment on column public.interworkspace_changes.agreed_at is 'When the seller took a wish into a draft of its order; the wish waits on until that draft is confirmed.';
comment on column public.interworkspace_changes.refusal is 'Why an agreed change could not be written, as a code.';
comment on column public.interworkspace_changes.terms_before is 'The terms of the purchase order before the change was written into it; terms_after are those since. Neither is shown to the other side.';
comment on column public.interworkspace_changes.first_line is 'The number of the first line this change added to the purchase order.';
comment on column public.interworkspace_changes.applying_xact is 'The transaction that writes this change into the purchase order; the guards of the order ask for it.';

comment on column public.interworkspace_changes.automatic is
  'Whether it was agreed to by itself, for the member who switched that on. Read by the side that answered alone.';

-- audience: all row readers of the side that owns the link (the other side has no access to the row)
alter table public.interworkspace_orders add column automatic boolean not null default false;
comment on column public.interworkspace_orders.automatic is
  'Whether the proposal was accepted by itself, for the member who switched that on. Read by the side that answered alone.';
-- The member may be deleted while the setting is on; then nobody stands for it and everything waits for a person.
alter table public.billing_party_links
  add column auto_accept boolean not null default false,
  add column auto_accept_since timestamptz,
  add column auto_accept_by uuid references public.members(id) on delete set null,
  add constraint billing_party_links_auto_accept_check check (auto_accept = (auto_accept_since is not null) and (auto_accept or auto_accept_by is null));
comment on column public.billing_party_links.auto_accept is
  'Whether this business takes over by itself what the linked buyer sends about orders, since when and switched on by whom. A new link starts off.';
alter table public.party_links
  add column auto_accept boolean not null default false,
  add column auto_accept_since timestamptz,
  add column auto_accept_by uuid references public.members(id) on delete set null,
  add constraint party_links_auto_accept_check check (auto_accept = (auto_accept_since is not null) and (auto_accept or auto_accept_by is null)
    and (not auto_accept or subject_kind = 'supplier'));
comment on column public.party_links.auto_accept is
  'Whether this business takes over by itself what the linked supplier sends about orders, since when and switched on by whom. A new link starts off.';

-- audience: all row readers (how many lines the order had is as readable as the order itself)
alter table public.purchase_documents add column order_lines_to integer;
comment on column public.purchase_documents.order_lines_to is
  'The last line number its purchase order had when this bill was handed in: the bill charges those lines, and none added later. Null for a bill of before.';

-- the numbers of an order's lines only grow, so the number a bill was handed in at says which lines it knows. Holding the order
-- makes a bill that is handed in and a change that is written wait for each other.
create or replace function public.purchase_documents_order_lines()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if new.kind = 'bill' and new.purchase_order_id is not null and new.state in ('pending', 'approved')
     and (tg_op = 'INSERT' or old.state not in ('pending', 'approved') or old.purchase_order_id is distinct from new.purchase_order_id) then
    perform 1 from public.purchase_orders o where o.id = new.purchase_order_id for update;
    new.order_lines_to := coalesce((select max(l.line_no) from public.purchase_order_lines l where l.order_id = new.purchase_order_id), 0);
  end if;
  return new;
end;
$fn$;
revoke execute on function public.purchase_documents_order_lines() from public, anon, authenticated;
create trigger purchase_documents_order_lines before insert or update of state, purchase_order_id on public.purchase_documents
  for each row execute function public.purchase_documents_order_lines();

-- The bill that charges a line of a purchase order, by the reference it carries; null without one. A bill counts while it waits
-- or is approved. One of before knows no number: it charges every line but those that agreed changes added since.
create or replace function public.purchase_order_line_bill(p_order_id uuid, p_line_no integer)
returns text language sql stable security definer set search_path = '' as $fn$
  select coalesce(nullif(btrim(d.original_reference), ''), d.id::text) from public.purchase_documents d
   where d.purchase_order_id = p_order_id and d.kind = 'bill' and d.state in ('pending', 'approved')
     and p_line_no <= coalesce(d.order_lines_to, (select min(c.first_line) - 1 from public.interworkspace_changes c
           join public.interworkspace_orders o on o.id = c.order_id where o.purchase_order_id = p_order_id), 2147483647)
   order by d.id limit 1;
$fn$;
revoke execute on function public.purchase_order_line_bill(uuid, integer) from public, anon, authenticated;

-- ── a purchase order that was sent ──────────────────────────────────────────────────────────────────────

-- Whether an agreed change is being written into this purchase order right now: the setting names it, it belongs to the order,
-- still waits, and carries this very transaction. The setting alone says nothing.
create or replace function public.interworkspace_door(p_purchase_order_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select exists (select 1 from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id
    where c.id::text = current_setting('deskilo.interworkspace_change', true) and o.purchase_order_id = p_purchase_order_id
      and c.state = 'pending' and c.applying_xact = pg_current_xact_id());
$fn$;
revoke execute on function public.interworkspace_door(uuid) from public, anon, authenticated;

-- Whether an agreed change moves a line of a sent purchase order this way; false when none is being written. It never goes below
-- what arrived, a line something arrived on keeps what it names, and a line that is billed also keeps its price, its rate and at
-- least its quantity.
create or replace function public.interworkspace_line_moves(p_op text, p_old public.purchase_order_lines, p_new public.purchase_order_lines)
returns boolean language plpgsql security definer set search_path = '' as $fn$
declare
  v_order uuid := coalesce(p_new.order_id, p_old.order_id);
  -- rejected goods arrived too: the receipt counts them against the quantity ordered
  v_arrived numeric := p_old.received_quantity + p_old.rejected_quantity;
  v_other_thing boolean := p_op = 'DELETE' or (p_new.service_id, p_new.description, p_new.unit) is distinct from (p_old.service_id, p_old.description, p_old.unit);
  v_bill text;
begin
  if not public.interworkspace_door(v_order)
     or not exists (select 1 from public.purchase_orders o where o.id = v_order and o.state in ('sent', 'partly_received') and o.closed_at is null)
     or p_op = 'INSERT' and (p_new.received_quantity <> 0 or p_new.rejected_quantity <> 0)
     or p_op = 'UPDATE' and (p_new.workspace_id, p_new.order_id, p_new.line_no, p_new.received_quantity, p_new.rejected_quantity)
        is distinct from (p_old.workspace_id, p_old.order_id, p_old.line_no, p_old.received_quantity, p_old.rejected_quantity) then
    return false;
  end if;
  if p_op = 'INSERT' then return true; end if;
  if v_arrived > 0 and (v_other_thing or p_new.quantity < v_arrived) then
    raise exception 'line % was received', p_old.line_no using errcode = 'DKQ19',
      detail = jsonb_build_object('reason', 'received', 'line', p_old.line_no)::text;
  end if;
  v_bill := public.purchase_order_line_bill(p_old.order_id, p_old.line_no);
  if v_bill is not null and (v_other_thing or p_new.quantity < p_old.quantity
       or (p_new.unit_price_cents, p_new.vat_rate_percent) is distinct from (p_old.unit_price_cents, p_old.vat_rate_percent)) then
    raise exception 'line % is billed', p_old.line_no using errcode = 'DKQ19',
      detail = jsonb_build_object('reason', 'billed', 'line', p_old.line_no, 'bill', v_bill)::text;
  end if;
  return true;
end;
$fn$;
revoke execute on function public.interworkspace_line_moves(text, public.purchase_order_lines, public.purchase_order_lines) from public, anon, authenticated;

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- The guards of a purchase order let through what both linked businesses agreed: the day wanted of its head, and its lines.
do $do$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.purchase_orders_guard()'::regprocedure),
    'or new.expected_on is distinct from old.expected_on', 'or new.expected_on is distinct from old.expected_on and not public.interworkspace_door(old.id)');
  if v_def is null then raise exception 'purchase_orders_guard is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.purchase_order_lines_guard()'::regprocedure),
    $o$  raise exception 'the lines of a sent$o$, $n$  if public.interworkspace_line_moves(tg_op, old, new) then return coalesce(new, old); end if;
  raise exception 'the lines of a sent$n$);
  if v_def is null then raise exception 'purchase_order_lines_guard is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- The state of a purchase order that was sent, by what arrived of it: nothing, some, or all of every line.
create or replace function public.purchase_order_arrival_state(p_order_id uuid)
returns text language sql stable security definer set search_path = '' as $fn$
  select case when bool_and(l.received_quantity + l.rejected_quantity >= l.quantity) then 'received'
              when bool_or(l.received_quantity + l.rejected_quantity > 0) then 'partly_received' else 'sent' end
    from public.purchase_order_lines l where l.order_id = p_order_id;
$fn$;
revoke execute on function public.purchase_order_arrival_state(uuid) from public, anon, authenticated;

-- A delivery that arrived, line by line, with what was rejected and why; the order's state follows from what arrived of it.
-- with 1152 and 1193
-- restates 0684: 7 of 97 lines change
CREATE OR REPLACE FUNCTION public.record_purchase_order_receipt_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_received_on date, p_lines jsonb, p_note text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_order public.purchase_orders;
  v_receipt uuid;
  e jsonb;
  v_line public.purchase_order_lines;
  v_qty numeric;
  v_rejected numeric;
  v_reason text;
begin
  v_me := public.purchase_order_actor(p_workspace_id);
  if p_request_id is null or p_received_on is null then
    perform public.refuse('DKG32', '{"reason": "no_request"}', 'a delivery has its day and a request id');
  end if;
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) not between 1 and 200 then
    perform public.refuse('DKG32', '{"reason": "no_lines"}', 'a delivery brings at least one line');
  end if;
  v_digest := md5(p_order_id::text || coalesce(p_revision, 0)::text || p_received_on::text
                  || p_lines::text || coalesce(p_note, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_receipt', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_order from public.purchase_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_order.id is null then perform public.refuse('DKG32', '{"reason": "unknown"}', 'unknown purchase order'); end if;
  if v_order.state not in ('sent', 'partly_received') then
    perform public.refuse('DKG32', jsonb_build_object('state', v_order.state, 'reason', 'not_sent'), 'only a sent order receives its goods');
  end if;
  if v_order.revision <> coalesce(p_revision, -1) then
    raise exception 'stale revision' using errcode = '40001';
  end if;
  if p_received_on > (now() at time zone coalesce(
       (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date then
    perform public.refuse('DKG32', '{"reason": "future"}', 'a delivery is not dated in the future');
  end if;
  -- #4973: each order line once, each quantity at most six decimals: refused before anything is written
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
  insert into public.purchase_order_receipts (workspace_id, order_id, received_on, note, actor_member_id)
  values (p_workspace_id, v_order.id, p_received_on, left(btrim(coalesce(p_note, '')), 500), v_me)
  returning id into v_receipt;
  for e in select value from jsonb_array_elements(p_lines) loop
    select * into v_line from public.purchase_order_lines
     where order_id = v_order.id and line_no = (e ->> 'line_no')::int for update;
    if v_line.id is null then perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'unknown'), 'unknown order line'); end if;
    -- #4968: what was accepted, and what was rejected with its reason; only the accepted goods are received
    v_qty := coalesce(nullif(e ->> 'quantity', '')::numeric, 0);
    v_rejected := coalesce(nullif(e ->> 'rejected_quantity', '')::numeric, 0);
    v_reason := left(btrim(coalesce(e ->> 'rejection_reason', '')), 300);
    if v_qty < 0 or v_rejected < 0 or v_qty + v_rejected <= 0 then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'quantity'),
        format('line %s is received in a quantity above zero', v_line.line_no));
    end if;
    if v_rejected > 0 and v_reason = '' then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'reason'),
        format('line %s rejects goods without saying why', v_line.line_no));
    end if;
    if v_line.received_quantity + v_line.rejected_quantity + v_qty + v_rejected > v_line.quantity then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'more_than_ordered',
          'left', v_line.quantity - v_line.received_quantity - v_line.rejected_quantity),
        format('line %s would receive more than was ordered', v_line.line_no));
    end if;
    insert into public.purchase_order_receipt_lines
      (workspace_id, receipt_id, order_line_id, quantity, rejected_quantity, rejection_reason)
    values (p_workspace_id, v_receipt, v_line.id, v_qty, v_rejected, v_reason);
    update public.purchase_order_lines
       set received_quantity = received_quantity + v_qty, rejected_quantity = rejected_quantity + v_rejected
     where id = v_line.id;
  end loop;
  update public.purchase_orders
     set state = public.purchase_order_arrival_state(v_order.id),
         revision = revision + 1
   where id = v_order.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_receipt', v_digest,
    public.purchase_order_json(v_order.id) || jsonb_build_object('receipt_id', v_receipt));
end;
$function$;
revoke execute on function public.record_purchase_order_receipt_v1(uuid, uuid, integer, date, jsonb, text, uuid) from public, anon;


-- ── the two documents beside each other ─────────────────────────────────────────────────────────────────

-- The terms a side's own document states now. state: none (no document yet), draft, stands, cancelled, or unstated: it stands,
-- and a line has no price in whole cents to hand over. A purchase order whose rest was closed stands for what was kept.
create or replace function public.interworkspace_firm(p_order public.interworkspace_orders, p_side text, out state text, out terms jsonb)
language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_sale public.customer_orders;
  v_rev public.customer_order_revisions;
  v_purchase public.purchase_orders;
begin
  state := 'none';
  if p_side = 'seller' then
    select * into v_sale from public.customer_orders o where o.id = p_order.sales_order_id;
    if v_sale.id is null then return; end if;
    state := case v_sale.status when 'draft' then 'draft' when 'cancelled' then 'cancelled' else 'stands' end;
    select * into v_rev from public.customer_order_revisions r where r.order_id = v_sale.id and r.status = 'confirmed' and r.superseded_at is null;
    if v_rev.id is null then return; end if;
    begin
      terms := public.interworkspace_sales_terms(v_sale.workspace_id, v_sale.reference, v_rev.lines, v_rev.frozen, v_rev.ordered_on, null, v_rev.requested_on);
    exception when sqlstate 'DKQ19' then
      if state = 'stands' then state := 'unstated'; end if;
    end;
  else
    select * into v_purchase from public.purchase_orders o where o.id = p_order.purchase_order_id;
    if v_purchase.id is null then return; end if;
    state := case v_purchase.state when 'draft' then 'draft' when 'cancelled' then 'cancelled' else 'stands' end;
    terms := public.interworkspace_purchase_terms(v_purchase);
    if v_purchase.closed_at is not null then
      terms := terms || (select jsonb_build_object('net_cents', sum(round(l.received_quantity * l.unit_price_cents))::bigint,
          'lines', jsonb_agg(x.e || jsonb_build_object('quantity', trim_scale(l.received_quantity)::text) order by x.i))
        from jsonb_array_elements(terms -> 'lines') with ordinality x(e, i)
        join public.purchase_order_lines l on l.id = (x.e ->> 'id')::uuid and l.received_quantity > 0);
    end if;
  end if;
end;
$fn$;
revoke execute on function public.interworkspace_firm(p_order public.interworkspace_orders, p_side text, out state text, out terms jsonb) from public, anon, authenticated;

-- Whether two lines say the same words and unit. A unit the other business does not know stands in its text.
create or replace function public.interworkspace_same_text(p_a jsonb, p_b jsonb)
returns boolean language sql immutable set search_path = '' as $fn$
  select coalesce(case when p_a #>> '{unit,code}' is not distinct from p_b #>> '{unit,code}' then left(btrim(p_a ->> 'description'), 300) = left(btrim(p_b ->> 'description'), 300)
    when p_b -> 'unit' is null then left(public.interworkspace_line_text(p_a, false), 300) = left(btrim(p_b ->> 'description'), 300)
    when p_a -> 'unit' is null then left(public.interworkspace_line_text(p_b, false), 300) = left(btrim(p_a ->> 'description'), 300) end, false);
$fn$;
revoke execute on function public.interworkspace_same_text(jsonb, jsonb) from public, anon, authenticated;

-- The lines of the seller's terms beside those of the buyer's; the other half is null for a line only one of them has. They
-- belong together by the match that was kept or by one id. What is left goes by its words, first come first: a draft that was
-- saved again has new lines.
create or replace function public.interworkspace_paired(p_matches jsonb, p_sales jsonb, p_purchase jsonb)
returns table (sale jsonb, purchase jsonb) language plpgsql immutable set search_path = '' as $fn$
declare
  v_left jsonb := coalesce(p_purchase -> 'lines', '[]');
  v_alone jsonb := '[]';
  v_line jsonb;
  v_step int;
begin
  for v_step in 1 .. 2 loop
    for v_line in select e from jsonb_array_elements(case v_step when 1 then coalesce(p_sales -> 'lines', '[]') else v_alone end) with ordinality x(e, i) order by i loop
      sale := v_line;
      purchase := null;
      if v_step = 1 then
        select x.e into purchase from jsonb_array_elements(v_left) x(e)
         where x.e ->> 'id' in (p_matches ->> (v_line ->> 'id'), v_line ->> 'id') order by (x.e ->> 'id' = v_line ->> 'id') limit 1;
        if purchase is null then
          v_alone := v_alone || jsonb_build_array(v_line);
          continue;
        end if;
      else
        select x.e into purchase from jsonb_array_elements(v_left) with ordinality x(e, i)
         where public.interworkspace_same_text(v_line, x.e) order by x.i limit 1;
      end if;
      v_left := (select coalesce(jsonb_agg(x.e order by x.i), '[]') from jsonb_array_elements(v_left) with ordinality x(e, i)
                  where x.e ->> 'id' is distinct from purchase ->> 'id');
      return next;
    end loop;
  end loop;
  sale := null;
  for purchase in select e from jsonb_array_elements(v_left) with ordinality x(e, i) order by i loop
    return next;
  end loop;
end;
$fn$;
revoke execute on function public.interworkspace_paired(jsonb, jsonb, jsonb) from public, anon, authenticated;

-- Whether a line of the seller and one of the buyer name the same thing: the same words and unit, and article codes that are
-- equal or stand for one item of the seller. A side that knows no code says nothing about it.
create or replace function public.interworkspace_same_thing(p_order public.interworkspace_orders, p_sale jsonb, p_purchase jsonb)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select public.interworkspace_same_text(p_sale, p_purchase)
     and coalesce(p_sale ->> 'article_code' = p_purchase ->> 'article_code', true)
      or public.interworkspace_same_text(p_sale, p_purchase)
     and exists (select 1 from public.billing_party_links b
          cross join lateral public.interworkspace_seller_item(p_order.workspace_id, b.member_id, p_purchase ->> 'article_code') f
          where b.id = p_order.billing_link_id
            and public.interworkspace_seller_code(p_order.workspace_id, f.item_id, f.variant_id) = p_sale ->> 'article_code');
$fn$;
revoke execute on function public.interworkspace_same_thing(public.interworkspace_orders, jsonb, jsonb) from public, anon, authenticated;

-- Whether the seller's and the buyer's terms are the same, which they are only in one currency: the day wanted, and each line with
-- its quantity, unit, net price, words and article. VAT is each side's own and is not compared. A line without a price agrees
-- with none.
create or replace function public.interworkspace_agree(p_order public.interworkspace_orders, p_sales jsonb, p_purchase jsonb)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select p_sales is not null and p_purchase is not null and p_sales ->> 'currency' is not distinct from p_purchase ->> 'currency'
     and p_sales ->> 'wanted_on' is not distinct from p_purchase ->> 'wanted_on'
     and not exists (select 1 from public.interworkspace_paired(p_order.line_matches, p_sales, p_purchase) x
       where x.sale is null or x.purchase is null or (x.sale ->> 'quantity')::numeric <> (x.purchase ->> 'quantity')::numeric
          or x.sale ->> 'unit_price_cents' is distinct from x.purchase ->> 'unit_price_cents'
          or not public.interworkspace_same_thing(p_order, x.sale, x.purchase));
$fn$;
revoke execute on function public.interworkspace_agree(public.interworkspace_orders, jsonb, jsonb) from public, anon, authenticated;

-- How the two documents of an order stand to each other now: whoever is asked first while a change waits, else what comparing
-- them gives. A document one side has not made or not confirmed yet disagrees with nothing.
create or replace function public.interworkspace_sync(p_order public.interworkspace_orders, out state text, out reason text)
language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_side text;
  s record;
  b record;
begin
  state := 'in_sync';
  reason := '';
  if p_order.state <> 'linked' then return; end if;
  if public.interworkspace_stands(p_order) then
    select c.side into v_side from public.interworkspace_changes c where c.order_id = p_order.id and c.state = 'pending' order by c.made_at, c.side limit 1;
    if v_side is not null then
      state := case v_side when 'seller' then 'pending_buyer' else 'pending_seller' end;
      return;
    end if;
  end if;
  select * into s from public.interworkspace_firm(p_order, 'seller');
  select * into b from public.interworkspace_firm(p_order, 'buyer');
  if s.state = 'none' or b.state = 'none' then return; end if;
  if s.state = 'cancelled' or b.state = 'cancelled' then
    if s.state <> b.state then state := 'diverged'; reason := 'cancelled'; end if;
  elsif s.state = 'unstated' then
    state := 'diverged';
    reason := 'price';
  elsif s.state <> 'draft' and s.terms ->> 'currency' is distinct from b.terms ->> 'currency' then
    state := 'diverged';
    reason := 'currency';
  elsif s.state <> 'draft' and not public.interworkspace_agree(p_order, s.terms, b.terms) then
    state := 'diverged';
    reason := 'terms';
  end if;
end;
$fn$;
revoke execute on function public.interworkspace_sync(p_order public.interworkspace_orders, out state text, out reason text) from public, anon, authenticated;

-- Writes down how the two documents stand after something was said, answered or written; the reason why an agreed change could
-- not be written is kept while they differ.
create or replace function public.interworkspace_settle(p_id uuid, p_reason text default null, p_detail jsonb default '{}')
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_order public.interworkspace_orders;
  v_now record;
begin
  select * into v_order from public.interworkspace_orders o where o.id = p_id;
  select * into v_now from public.interworkspace_sync(v_order);
  update public.interworkspace_orders set sync_state = v_now.state,
    sync_reason = case when v_now.state = 'diverged' then coalesce(p_reason, v_now.reason) else '' end,
    sync_detail = case when v_now.state = 'diverged' and p_reason is not null then coalesce(p_detail, '{}') else '{}' end
   where id = p_id;
end;
$fn$;
revoke execute on function public.interworkspace_settle(uuid, text, jsonb) from public, anon, authenticated;

-- Which purchase order line belongs to which line of the terms its order was made from, by their place.
create or replace function public.interworkspace_match_places(p_payload jsonb, p_purchase_order_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select coalesce(jsonb_object_agg(x.e ->> 'id', l.id), '{}') from jsonb_array_elements(p_payload -> 'lines') with ordinality x(e, i)
    join public.purchase_order_lines l on l.order_id = p_purchase_order_id and l.line_no = x.i;
$fn$;
revoke execute on function public.interworkspace_match_places(jsonb, uuid) from public, anon, authenticated;

-- The orders linked before today. By place is right: accepting wrote the lines in the order of the terms and numbered them from
-- one, a purchase order that was proposed states its own lines in their order, and a sent order's lines never move. Only a draft
-- can have been written anew since; the comparison then shows what differs, as it does for any order.
update public.interworkspace_orders o set line_matches = public.interworkspace_match_places(o.payload, o.purchase_order_id)
 where o.state = 'linked' and o.purchase_order_id is not null;

-- ── what holds an order ─────────────────────────────────────────────────────────────────────────────────

-- Holds the pair and the linked order of a document before the document itself is held, for a command that changes it; nothing
-- without one. Every writer takes them in this order, so an acceptance and a cancellation wait for each other and never both.
create or replace function public.interworkspace_hold(p_workspace_id uuid, p_sales_order_id uuid, p_purchase_order_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_row public.interworkspace_orders;
begin
  select * into v_row from public.interworkspace_orders o where o.state in ('proposed', 'linked')
     and (o.workspace_id = p_workspace_id and o.sales_order_id = p_sales_order_id
          or o.buyer_workspace_id = p_workspace_id and o.purchase_order_id = p_purchase_order_id) limit 1;
  if v_row.id is null then return; end if;
  perform public.business_link_pair_lock(v_row.workspace_id, v_row.buyer_workspace_id);
  perform 1 from public.interworkspace_orders o where o.id = v_row.id for update;
end;
$fn$;
revoke execute on function public.interworkspace_hold(uuid, uuid, uuid) from public, anon, authenticated;

do $do$
declare
  v_patch record;
  v_def text;
begin
  for v_patch in select * from (values
      ('public.confirm_customer_order_v1(uuid,uuid,integer,integer)', '  v_actor := public.customer_order_actor(p_workspace_id);', 'p_order_id, null'),
      ('public.cancel_customer_order_v1(uuid,uuid,text)', '  v_actor := public.customer_order_actor(p_workspace_id);', 'p_order_id, null'),
      ('public.close_customer_order_rest_v1(uuid,uuid,integer,text,uuid)', '  v_actor := public.customer_order_actor(p_workspace_id);', 'p_order_id, null'),
      ('public.cancel_purchase_order_v1(uuid,uuid,integer,text,uuid)', '  perform public.purchase_order_actor(p_workspace_id);', 'null, p_order_id'),
      ('public.close_purchase_order_rest_v1(uuid,uuid,integer,text,uuid)', '  perform public.purchase_order_actor(p_workspace_id);', 'null, p_order_id')) x(fn, anchor, args) loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(v_patch.fn::regprocedure), v_patch.anchor || E'\n',
      v_patch.anchor || E'\n  perform public.interworkspace_hold(p_workspace_id, ' || v_patch.args || E');\n');
    if v_def is null then raise exception '% is not as expected', v_patch.fn using errcode = 'DKQ05'; end if;
    execute v_def;
  end loop;
end $do$;

-- ── the commands of an order, by the member they act for ────────────────────────────────────────────────

-- A command and its core: the command asks who is signed in, whether that person may write such orders and whether the function
-- is on, and hands the member to the core, which does the work. An answer that is given by itself calls the core with the member
-- who switched that on; nobody else is ever taken for the person signed in. The cores are made from the definitions as they
-- stand, with the one line that asks for the person taken out, so no body is copied and none can lose a rule on the way.
do $do$
declare
  v_patch record;
  v_def text;
begin
  for v_patch in select * from (values
      ('amend_customer_order', 'uuid,uuid', '  perform public.customer_order_actor(p_workspace_id);', ''),
      ('discard_customer_order_draft', 'uuid,uuid', '  perform public.customer_order_actor(p_workspace_id);', ''),
      ('cancel_customer_order', 'uuid,uuid,text', '  v_actor := public.customer_order_actor(p_workspace_id);', '  select * into v_actor from public.members m where m.id = p_actor;'),
      ('save_customer_order_draft', 'uuid,uuid,integer,uuid,date,date,text,text,jsonb,jsonb,jsonb,uuid', '  v_actor := public.customer_order_actor(p_workspace_id);', '  select * into v_actor from public.members m where m.id = p_actor;'),
      ('save_purchase_order', 'uuid,uuid,integer,jsonb', '  v_me := public.purchase_order_actor(p_workspace_id);', '  v_me := p_actor;'),
      ('cancel_purchase_order', 'uuid,uuid,integer,text,uuid', '  perform public.purchase_order_actor(p_workspace_id);', '')) x(fn, args, asks, takes) loop
    v_def := pg_get_functiondef(format('public.%s_v1(%s)', v_patch.fn, v_patch.args)::regprocedure);
    v_def := pg_temp.anchor_replace(v_def, format('public.%s_v1(p_workspace_id uuid, ', v_patch.fn), format('public.%s_core(p_workspace_id uuid, p_actor uuid, ', v_patch.fn));
    v_def := pg_temp.anchor_replace(v_def, v_patch.asks || E'\n', case v_patch.takes when '' then '' else v_patch.takes || E'\n' end);
    if v_def is null then raise exception '%_v1 is not as expected', v_patch.fn using errcode = 'DKQ05'; end if;
    execute v_def;
  end loop;
end $do$;
revoke execute on function public.amend_customer_order_core(uuid, uuid, uuid) from public, anon, authenticated;
revoke execute on function public.discard_customer_order_draft_core(uuid, uuid, uuid) from public, anon, authenticated;
revoke execute on function public.cancel_customer_order_core(uuid, uuid, uuid, text) from public, anon, authenticated;
revoke execute on function public.save_customer_order_draft_core(uuid, uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid) from public, anon, authenticated;
revoke execute on function public.save_purchase_order_core(uuid, uuid, uuid, integer, jsonb) from public, anon, authenticated;
revoke execute on function public.cancel_purchase_order_core(uuid, uuid, uuid, integer, text, uuid) from public, anon, authenticated;

-- Opens a revision of a confirmed order, for whoever writes the orders of the business.
-- restates 1338
create or replace function public.amend_customer_order_v1(p_workspace_id uuid, p_order_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $fn$
begin
  return public.amend_customer_order_core(p_workspace_id, (public.customer_order_actor(p_workspace_id)).id, p_order_id);
end;
$fn$;
revoke execute on function public.amend_customer_order_v1(uuid, uuid) from public, anon;

-- Drops the open draft of an order, and the order with it when it was never confirmed.
-- restates 1253
create or replace function public.discard_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $fn$
begin
  return public.discard_customer_order_draft_core(p_workspace_id, (public.customer_order_actor(p_workspace_id)).id, p_order_id);
end;
$fn$;
revoke execute on function public.discard_customer_order_draft_v1(uuid, uuid) from public, anon;

-- Cancels a confirmed order nothing was delivered of or invoiced from.
-- restates 1278
create or replace function public.cancel_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path to 'public' as $fn$
begin
  return public.cancel_customer_order_core(p_workspace_id, (public.customer_order_actor(p_workspace_id)).id, p_order_id, p_reason);
end;
$fn$;
revoke execute on function public.cancel_customer_order_v1(uuid, uuid, text) from public, anon;

-- Saves the draft of an order, a new one or the one that was read.
-- restates 1395
create or replace function public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_subject uuid, p_ordered_on date,
  p_requested_on date, p_buyer_reference text, p_notes text, p_lines jsonb, p_header jsonb default null, p_one_time_party jsonb default null, p_request_id uuid default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $fn$
begin
  return public.save_customer_order_draft_core(p_workspace_id, (public.customer_order_actor(p_workspace_id)).id, p_order_id, p_expected_version, p_subject,
    p_ordered_on, p_requested_on, p_buyer_reference, p_notes, p_lines, p_header, p_one_time_party, p_request_id);
end;
$fn$;
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid) from public, anon;

-- Saves a draft purchase order, a new one or the one that was read.
-- restates 1402
create or replace function public.save_purchase_order_v1(p_workspace_id uuid, p_request_id uuid, p_expected_revision integer, p_payload jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $fn$
begin
  return public.save_purchase_order_core(p_workspace_id, public.purchase_order_actor(p_workspace_id), p_request_id, p_expected_revision, p_payload);
end;
$fn$;
revoke execute on function public.save_purchase_order_v1(uuid, uuid, integer, jsonb) from public, anon;

-- Cancels a purchase order that is not received whole.
-- restates 0681
create or replace function public.cancel_purchase_order_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $fn$
begin
  return public.cancel_purchase_order_core(p_workspace_id, public.purchase_order_actor(p_workspace_id), p_order_id, p_revision, p_reason, p_request_id);
end;
$fn$;
revoke execute on function public.cancel_purchase_order_v1(uuid, uuid, integer, text, uuid) from public, anon;

-- The value of a setting for a business or the platform, whoever asks: a sales order that is made by itself takes the seller's way
-- of handing goods over while a person of the buyer is signed in. Made from setting_value as it stands, without its question
-- whether the person signed in belongs to the business; setting_value goes on asking it.
do $do$
declare
  -- an old function: a server may hold it with other line breaks, so the passage is found by its words
  v_core text := regexp_replace(replace(pg_get_functiondef('public.setting_value(uuid,text)'::regprocedure), 'public.setting_value(', 'public.setting_value_core('),
    -- the first quantifier decides for all of them: the shortest passage is taken
    'if\s+?auth\.uid\(\)\s+?is\s+?not\s+?null\s+?and\s+?p_workspace\s+?is\s+?not\s+?null.*?end\s+?if;', '');
begin
  if position('auth.uid()' in v_core) > 0 or position('public.setting_value_core(' in v_core) = 0 or position('d.default_value' in v_core) = 0 then raise exception 'setting_value is not as expected' using errcode = 'DKQ05'; end if;
  execute v_core;
end $do$;
revoke execute on function public.setting_value_core(uuid, text) from public, anon, authenticated;

-- The steps of a draft that read a setting of the business. None of them is called by an app, and every command that runs them
-- has asked for the right of the member it acts for.
do $do$
declare
  v_fn text;
  v_def text;
begin
  foreach v_fn in array array['document_handover_defaults(uuid,text)', 'customer_order_discount_check(uuid,uuid,jsonb)', 'document_lines_numbered(uuid,jsonb)',
      'sales_policy_effective(uuid,text,uuid,jsonb,jsonb)', 'item_group_business_default(uuid,text)'] loop
    v_def := pg_get_functiondef(('public.' || v_fn)::regprocedure);
    if position('public.setting_value(' in v_def) = 0 then raise exception '% is not as expected', v_fn using errcode = 'DKQ05'; end if;
    execute replace(replace(v_def, 'public.setting_value(', 'public.setting_value_core('), ' (setting_value refuses a signed-in caller of another business)', '');
  end loop;
end $do$;

-- ── saying and writing a change ─────────────────────────────────────────────────────────────────────────

-- Whether what happens to one document is told to the other side: the order is joined, its links stand and both have the function on.
create or replace function public.interworkspace_tells(p_order public.interworkspace_orders)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select coalesce(p_order.state = 'linked' and public.interworkspace_stands(p_order)
    and public.feature_effective(p_order.workspace_id, 'interWorkspaceOrders') and public.feature_effective(p_order.buyer_workspace_id, 'interWorkspaceOrders'), false);
$fn$;
revoke execute on function public.interworkspace_tells(public.interworkspace_orders) from public, anon, authenticated;

-- Writes a change of one side that waits for the other; the one of that side that waited gives way.
create or replace function public.interworkspace_say(p_order public.interworkspace_orders, p_side text, p_kind text, p_payload jsonb, p_reason text,
  p_by uuid, p_request_id uuid)
returns public.interworkspace_changes language plpgsql security definer set search_path = '' as $fn$
declare
  v_change public.interworkspace_changes;
  v_payload jsonb := coalesce(p_payload, '{}');
begin
  update public.interworkspace_changes c set state = 'superseded', answered_at = now()
   where c.order_id = p_order.id and c.side = p_side and c.state = 'pending';
  insert into public.interworkspace_changes (workspace_id, order_id, side, number, kind, payload, digest, reason, made_by, request_id)
  values (case p_side when 'seller' then p_order.workspace_id else p_order.buyer_workspace_id end, p_order.id, p_side,
    (select coalesce(max(c.number), 0) + 1 from public.interworkspace_changes c where c.order_id = p_order.id and c.side = p_side),
    p_kind, v_payload, encode(sha256(convert_to(v_payload::text, 'UTF8')), 'hex'), btrim(coalesce(p_reason, '')), p_by, p_request_id)
  returning * into v_change;
  return v_change;
end;
$fn$;
revoke execute on function public.interworkspace_say(public.interworkspace_orders, text, text, jsonb, text, uuid, uuid) from public, anon, authenticated;

-- A wish of the buyer names no price: when the prices of its order have changed, the wish that waits has the new ones, and one
-- that asks for nothing else than the order now says has come true.
create or replace function public.interworkspace_wish_follows(p_order_id uuid, p_terms jsonb)
returns void language sql security definer set search_path = '' as $fn$
  with w as (
    select c.id, (c.payload - 'net_cents') || jsonb_build_object('lines', (select jsonb_agg(l.e || case when t.e ? 'unit_price_cents' then jsonb_build_object('unit_price_cents', t.e -> 'unit_price_cents') else '{}' end order by l.i)
             from jsonb_array_elements(c.payload -> 'lines') with ordinality l(e, i) left join jsonb_array_elements(p_terms -> 'lines') t(e) on t.e ->> 'id' = l.e ->> 'id')) as terms
      from public.interworkspace_changes c where c.order_id = p_order_id and c.side = 'buyer' and c.kind = 'revise' and c.state = 'pending'
  ), n as (
    select w.id, w.terms || coalesce((select jsonb_build_object('net_cents', sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_cents')::bigint))::bigint)
             from jsonb_array_elements(w.terms -> 'lines') e having bool_and(e ? 'unit_price_cents')), '{}') as terms, w.terms = p_terms - 'net_cents' as done from w
  )
  update public.interworkspace_changes c set payload = n.terms, digest = encode(sha256(convert_to(n.terms::text, 'UTF8')), 'hex'),
    state = case when n.done then 'applied' else c.state end, agreed_at = case when n.done then coalesce(c.agreed_at, now()) else c.agreed_at end,
    answered_at = case when n.done then now() end from n where n.id = c.id;
$fn$;
revoke execute on function public.interworkspace_wish_follows(uuid, jsonb) from public, anon, authenticated;

-- Writes an agreed change into the buyer's purchase order, lines in place, and ends it as applied with the terms before and
-- after. The only way into an order that was sent: it names the change to the guards and takes the name back when it is done.
-- What the guards refuse leaves the order as it was and comes back as a code, with the line and the bill for the buyer.
create or replace function public.interworkspace_into_purchase_order(p_order public.interworkspace_orders, p_change_id uuid, p_terms jsonb,
  p_by uuid, p_request_id uuid, out refusal text, out detail jsonb)
language plpgsql security definer set search_path = '' as $fn$
declare
  v_order public.purchase_orders;
  v_supplier uuid;
  v_before jsonb;
  v_matches jsonb := '{}';
  v_next int;
  v_first int;
  v_said text;
  v_line uuid;
  x record;
  k record;
begin
  detail := '{}';
  select * into v_order from public.purchase_orders o where o.id = p_order.purchase_order_id for update;
  refusal := case when v_order.id is null or v_order.state = 'cancelled' then 'cancelled' when v_order.state = 'received' then 'received'
                  when v_order.closed_at is not null then 'closed' when v_order.currency is distinct from p_terms ->> 'currency' then 'currency' end;
  if refusal is not null then return; end if;
  begin
    perform public.purchase_order_no_send_in_flight(v_order.id);
  exception when sqlstate '55000' then
    refusal := 'sending';
    return;
  end;
  select l.supplier_id into v_supplier from public.party_links l where l.id = p_order.party_link_id;
  v_before := public.interworkspace_purchase_terms(v_order);
  -- a number once used is not used again, so a bill knows its lines by them
  v_next := 1 + greatest((select max(l.line_no) from public.purchase_order_lines l where l.order_id = v_order.id),
    (select max(d.order_lines_to) from public.purchase_documents d where d.purchase_order_id = v_order.id));
  begin
    update public.interworkspace_changes c set applying_xact = pg_current_xact_id(), terms_before = v_before where c.id = p_change_id;
    perform set_config('deskilo.interworkspace_change', p_change_id::text, true);
    for x in select * from public.interworkspace_paired(p_order.line_matches, p_terms, v_before) loop
      if x.sale is null then
        delete from public.purchase_order_lines l where l.id = (x.purchase ->> 'id')::uuid;
        continue;
      end if;
      if x.purchase is not null and public.interworkspace_same_thing(p_order, x.sale, x.purchase) then
        -- the buyer's own words, item and rate stay
        v_line := (x.purchase ->> 'id')::uuid;
        update public.purchase_order_lines l set quantity = (x.sale ->> 'quantity')::numeric, unit_price_cents = (x.sale ->> 'unit_price_cents')::bigint
         where l.id = v_line and (l.quantity, l.unit_price_cents) is distinct from ((x.sale ->> 'quantity')::numeric, (x.sale ->> 'unit_price_cents')::bigint);
      else
        select f.item_id, u.known, left(public.interworkspace_line_text(x.sale, u.known), 500) as said, case when u.known then coalesce(x.sale #>> '{unit,code}', '') else '' end as unit,
               r.id as rate_id, r.percent into k
          from (select 1) one
          left join lateral public.interworkspace_line_item(p_order.buyer_workspace_id, v_supplier, p_order.items, x.sale) f on true
          left join public.services s on s.id = f.item_id
          left join public.vat_rates r on r.id = s.vat_rate_id and r.active
         cross join lateral (select public.unit_is_pickable(p_order.buyer_workspace_id, x.sale #>> '{unit,code}', f.item_id)
                                and public.unit_is_convertible(p_order.buyer_workspace_id, f.item_id, x.sale #>> '{unit,code}') as known) u;
        if x.purchase is null then
          insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents, vat_rate_percent, vat_rate_id)
          values (v_order.workspace_id, v_order.id, v_next, k.item_id, k.said, (x.sale ->> 'quantity')::numeric, k.unit, (x.sale ->> 'unit_price_cents')::bigint, k.percent, k.rate_id)
          returning id into v_line;
          v_first := coalesce(v_first, v_next);
          v_next := v_next + 1;
        else
          v_line := (x.purchase ->> 'id')::uuid;
          update public.purchase_order_lines l set service_id = k.item_id, description = k.said, unit = k.unit, quantity = (x.sale ->> 'quantity')::numeric,
              unit_price_cents = (x.sale ->> 'unit_price_cents')::bigint,
              vat_rate_id = case when k.rate_id is null then l.vat_rate_id else k.rate_id end, vat_rate_percent = coalesce(k.percent, l.vat_rate_percent)
           where l.id = v_line;
        end if;
      end if;
      v_matches := v_matches || jsonb_build_object(x.sale ->> 'id', v_line);
    end loop;
    update public.purchase_orders o set expected_on = (p_terms ->> 'wanted_on')::date, revision = o.revision + 1,
      state = case o.state when 'draft' then 'draft' else public.purchase_order_arrival_state(o.id) end where o.id = v_order.id returning * into v_order;
    update public.interworkspace_orders o set line_matches = v_matches where o.id = p_order.id;
    update public.interworkspace_changes c set state = 'applied', first_line = v_first, terms_after = public.interworkspace_purchase_terms(v_order),
      agreed_by = coalesce(c.agreed_by, p_by), agreed_at = coalesce(c.agreed_at, now()), answered_by = p_by, answered_at = now(),
      answered_request_id = coalesce(p_request_id, c.answered_request_id) where c.id = p_change_id;
    perform set_config('deskilo.interworkspace_change', '', true);
    perform public.interworkspace_wish_follows(p_order.id, public.interworkspace_purchase_terms(v_order));
  exception
    when sqlstate 'DKQ19' then
      get stacked diagnostics v_said = pg_exception_detail;
      refusal := v_said::jsonb ->> 'reason';
      detail := v_said::jsonb - 'reason';
    -- a quantity or a price the order cannot hold: nothing the seller confirms is stopped by it
    when check_violation or sqlstate 'DKX12' then
      refusal := 'terms';
  end;
end;
$fn$;
revoke execute on function public.interworkspace_into_purchase_order(p_order public.interworkspace_orders, p_change_id uuid, p_terms jsonb, p_by uuid, p_request_id uuid, out refusal text, out detail jsonb) from public, anon, authenticated;

-- The person signed in, as a member of this business; null for a job of the server.
create or replace function public.interworkspace_me(p_workspace_id uuid)
returns uuid language sql stable security definer set search_path = '' as $fn$
  select m.id from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active' limit 1;
$fn$;
revoke execute on function public.interworkspace_me(uuid) from public, anon, authenticated;

-- The seller confirmed its order, closed its rest or cancelled it. Terms that equal the buyer's wish are agreed by both and go
-- into the purchase order; other terms that differ from it wait for the buyer. Terms that are the purchase order's already say
-- nothing new, which is also why carrying out what the buyer asked for writes no change of its own.
create or replace function public.interworkspace_sale_changed()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_order public.interworkspace_orders;
  v_wish public.interworkspace_changes;
  v_me uuid := public.interworkspace_me(new.workspace_id);
  v_said public.interworkspace_changes;
  s record;
  b record;
  r record;
begin
  select * into v_order from public.interworkspace_orders o where o.sales_order_id = new.id and o.state = 'linked' for update;
  if v_order.id is null or not public.interworkspace_tells(v_order) then return null; end if;
  select * into b from public.interworkspace_firm(v_order, 'buyer');
  select * into v_wish from public.interworkspace_changes c where c.order_id = v_order.id and c.side = 'buyer' and c.state = 'pending';
  update public.interworkspace_changes c set state = 'superseded', answered_at = now()
   where c.order_id = v_order.id and c.side = 'seller' and c.state = 'pending';
  if new.status = 'cancelled' then
    update public.interworkspace_changes c set state = case c.kind when 'cancel' then 'applied' else 'refused' end,
      refusal = case c.kind when 'cancel' then '' else 'cancelled' end, answered_by = v_me, answered_at = now() where c.id = v_wish.id;
    if b.state not in ('none', 'cancelled') then
      v_said := public.interworkspace_say(v_order, 'seller', 'cancel', null, new.cancel_reason, v_me, null);
    end if;
    perform public.interworkspace_settle(v_order.id);
    perform public.interworkspace_take_over(v_order.id, v_said.id);
    return null;
  end if;
  select * into s from public.interworkspace_firm(v_order, 'seller');
  if v_wish.kind = 'revise' and s.state = 'stands' and public.interworkspace_agree(v_order, s.terms, v_wish.payload) then
    if b.state <> 'cancelled' and public.interworkspace_agree(v_order, s.terms, b.terms) then
      update public.interworkspace_changes c set state = 'applied', agreed_by = coalesce(c.agreed_by, v_me), agreed_at = coalesce(c.agreed_at, now()),
        answered_by = v_me, answered_at = now(), terms_before = b.terms, terms_after = b.terms where c.id = v_wish.id;
    else
      select * into r from public.interworkspace_into_purchase_order(v_order, v_wish.id, s.terms, v_me, null);
      if r.refusal is not null then
        update public.interworkspace_changes c set state = 'refused', refusal = r.refusal, answered_by = v_me, answered_at = now() where c.id = v_wish.id;
        perform public.interworkspace_settle(v_order.id, r.refusal, r.detail);
        return null;
      end if;
    end if;
    perform public.interworkspace_settle(v_order.id);
    return null;
  end if;
  if v_wish.kind = 'revise' and v_wish.agreed_at is not null then
    -- the seller took the wish and confirmed something else: its own terms are what the buyer is asked about now
    update public.interworkspace_changes c set state = 'superseded', answered_by = v_me, answered_at = now() where c.id = v_wish.id;
  end if;
  if s.state = 'stands' and b.state not in ('none', 'cancelled') and not public.interworkspace_agree(v_order, s.terms, b.terms) then
    v_said := public.interworkspace_say(v_order, 'seller', 'revise', s.terms, new.close_reason, v_me, null);
  end if;
  perform public.interworkspace_settle(v_order.id);
  perform public.interworkspace_take_over(v_order.id, v_said.id);
  return null;
end;
$fn$;
revoke execute on function public.interworkspace_sale_changed() from public, anon, authenticated;
-- one trigger for the three commands, rather than a passage in each: they are restated often, and none can forget it
create trigger customer_orders_interworkspace_changed after update of status, closed_at on public.customer_orders
  for each row when (new.status = 'cancelled' and old.status <> 'cancelled' or new.status = 'confirmed' and old.status in ('draft', 'confirmed'))
  execute function public.interworkspace_sale_changed();

-- The buyer cancelled its purchase order or closed its rest: the seller is asked to follow, unless its order says so already.
create or replace function public.interworkspace_purchase_changed()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_order public.interworkspace_orders;
  v_theirs public.interworkspace_changes;
  v_me uuid := public.interworkspace_me(new.workspace_id);
  v_said public.interworkspace_changes;
  s record;
  b record;
begin
  select * into v_order from public.interworkspace_orders o where o.purchase_order_id = new.id and o.state = 'linked' for update;
  if v_order.id is null or not public.interworkspace_tells(v_order) then return null; end if;
  select * into s from public.interworkspace_firm(v_order, 'seller');
  select * into b from public.interworkspace_firm(v_order, 'buyer');
  select * into v_theirs from public.interworkspace_changes c where c.order_id = v_order.id and c.side = 'seller' and c.state = 'pending';
  update public.interworkspace_changes c set state = 'superseded', answered_at = now()
   where c.order_id = v_order.id and c.side = 'buyer' and c.state = 'pending';
  if new.state = 'cancelled' then
    update public.interworkspace_changes c set state = case c.kind when 'cancel' then 'applied' else 'refused' end,
      refusal = case c.kind when 'cancel' then '' else 'cancelled' end, answered_by = v_me, answered_at = now() where c.id = v_theirs.id;
    if s.state <> 'cancelled' then
      v_said := public.interworkspace_say(v_order, 'buyer', 'cancel', null, new.cancel_reason, v_me, null);
    end if;
  else
    if v_theirs.kind = 'revise' and public.interworkspace_agree(v_order, v_theirs.payload, b.terms) then
      update public.interworkspace_changes c set state = 'applied', answered_by = v_me, answered_at = now(), agreed_by = v_me, agreed_at = now(),
        terms_before = b.terms, terms_after = b.terms where c.id = v_theirs.id;
    end if;
    if s.state <> 'cancelled' and not public.interworkspace_agree(v_order, s.terms, b.terms) then
      v_said := public.interworkspace_say(v_order, 'buyer', 'revise', b.terms, new.close_reason, v_me, null);
    end if;
  end if;
  perform public.interworkspace_settle(v_order.id);
  perform public.interworkspace_take_over(v_order.id, v_said.id);
  return null;
end;
$fn$;
revoke execute on function public.interworkspace_purchase_changed() from public, anon, authenticated;
create trigger purchase_orders_interworkspace_changed after update of state, closed_at on public.purchase_orders
  for each row when (new.state = 'cancelled' and old.state <> 'cancelled' or new.closed_at is not null and old.closed_at is null)
  execute function public.interworkspace_purchase_changed();

-- ── the seller's draft ──────────────────────────────────────────────────────────────────────────────────

-- A line of the terms as a line of a draft sales order. The price is the one the terms state, open when they state none; the
-- item is the one behind the article code. An item kept in stock is sold as goods, any other as a service.
create or replace function public.interworkspace_sales_line(p_workspace_id uuid, p_customer uuid, p_line jsonb)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('line_id', p_line -> 'id',
      'description', left(public.interworkspace_line_text(p_line, k.known), 300),
      'quantity', p_line -> 'quantity', 'unit', case when k.known then p_line -> 'unit' end,
      'unit_price', trim_scale((p_line ->> 'unit_price_cents')::numeric / 100)::text, 'basis', 'net', 'base_quantity', '1',
      'supply', case when s.stockable then 'goods' else coalesce(s.supply_class, 'general') end,
      'item_id', case when s.stockable then s.id end, 'variant_id', case when s.stockable then f.variant_id end,
      'service_id', case when not s.stockable then s.id end,
      'vat_rate_id', (select r.id from public.vat_rates r where r.id = s.vat_rate_id and r.active), 'price_source', 'manual'))
    from (select 1) one
    left join lateral public.interworkspace_seller_item(p_workspace_id, p_customer, p_line ->> 'article_code') f on true
    left join public.services s on s.id = f.item_id
   cross join lateral (select public.unit_is_pickable(p_workspace_id, p_line #>> '{unit,code}', f.item_id) as known) k;
$fn$;
revoke execute on function public.interworkspace_sales_line(uuid, uuid, jsonb) from public, anon, authenticated;

-- A draft sales order of the terms, made for a member through the seller's own save and never confirmed. The price is the one
-- the buyer ordered at; a day already past is left out.
create or replace function public.interworkspace_make_sales_order_core(p_workspace_id uuid, p_actor uuid, p_customer uuid, p_terms jsonb, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_wanted date := (p_terms ->> 'wanted_on')::date;
begin
  return public.save_customer_order_draft_core(p_workspace_id, p_actor, null, null, p_customer, v_today,
    case when v_wanted between v_today and v_today + 366 then v_wanted end, left(p_terms ->> 'reference', 120), '',
    (select jsonb_agg(public.interworkspace_sales_line(p_workspace_id, p_customer, l.e) order by l.i)
      from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)),
    null, null, p_request_id);
end;
$fn$;
revoke execute on function public.interworkspace_make_sales_order_core(uuid, uuid, uuid, jsonb, uuid) from public, anon, authenticated;

-- A draft purchase order of the terms, made for a member through the buyer's own save, with the buyer's items, units and rates.
do $do$
declare v_def text := pg_get_functiondef('public.interworkspace_make_purchase_order(uuid,uuid,jsonb,jsonb,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, 'public.interworkspace_make_purchase_order(p_workspace_id uuid, ', 'public.interworkspace_make_purchase_order_core(p_workspace_id uuid, p_actor uuid, ');
  v_def := pg_temp.anchor_replace(v_def, 'public.save_purchase_order_v1(p_workspace_id, ', 'public.save_purchase_order_core(p_workspace_id, p_actor, ');
  if v_def is null then raise exception 'interworkspace_make_purchase_order is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;
revoke execute on function public.interworkspace_make_purchase_order_core(uuid, uuid, uuid, jsonb, jsonb, uuid) from public, anon, authenticated;

-- The two as they were called before, for the person signed in. Nothing calls them any more.
-- restates 1411
create or replace function public.interworkspace_make_sales_order(p_workspace_id uuid, p_customer uuid, p_terms jsonb, p_request_id uuid)
returns jsonb language sql security definer set search_path = '' as $fn$
  select public.interworkspace_make_sales_order_core(p_workspace_id, (public.customer_order_actor(p_workspace_id)).id, p_customer, p_terms, p_request_id);
$fn$;
revoke execute on function public.interworkspace_make_sales_order(uuid, uuid, jsonb, uuid) from public, anon, authenticated;
-- restates 1411
create or replace function public.interworkspace_make_purchase_order(p_workspace_id uuid, p_supplier uuid, p_terms jsonb, p_items jsonb, p_request_id uuid)
returns jsonb language sql security definer set search_path = '' as $fn$
  select public.interworkspace_make_purchase_order_core(p_workspace_id, public.purchase_order_actor(p_workspace_id), p_supplier, p_terms, p_items, p_request_id);
$fn$;
revoke execute on function public.interworkspace_make_purchase_order(uuid, uuid, jsonb, jsonb, uuid) from public, anon, authenticated;

-- Takes the buyer's terms into an amended draft of the seller's confirmed order, with the seller's own commands and never
-- confirmed, for the member named. A line the order has keeps all of its own but the quantity, and the price where the terms state another one.
create or replace function public.interworkspace_into_sales_draft(p_order public.interworkspace_orders, p_actor uuid, p_terms jsonb, p_request_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_sale public.customer_orders;
  v_rev public.customer_order_revisions;
  v_wanted date := (p_terms ->> 'wanted_on')::date;
  v_now jsonb;
  v_lines jsonb;
begin
  select * into v_sale from public.customer_orders o where o.id = p_order.sales_order_id for update;
  if v_sale.id is null then
    raise exception 'the seller has not made its order yet' using errcode = 'DKQ20', detail = 'no_order';
  end if;
  if exists (select 1 from public.customer_order_revisions r where r.order_id = v_sale.id and r.status = 'draft') then
    raise exception 'a change of the order is open: confirm or discard it first' using errcode = 'DKQ20', detail = 'draft_open';
  end if;
  if v_sale.status <> 'confirmed' or v_sale.closed_at is not null then
    raise exception 'the order takes no change any more' using errcode = 'DKQ20', detail = 'not_open';
  end if;
  if p_terms ->> 'currency' is distinct from (select public.customer_order_revision_currency(r) from public.customer_order_revisions r
       where r.order_id = v_sale.id and r.status = 'confirmed' order by r.revision desc limit 1) then
    raise exception 'the two orders are not in the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;
  v_now := (select f.terms from public.interworkspace_firm(p_order, 'seller') f);
  perform public.amend_customer_order_core(v_sale.workspace_id, p_actor, v_sale.id);
  select * into v_rev from public.customer_order_revisions r where r.order_id = v_sale.id and r.status = 'draft';
  -- a confirmed line without a price in whole cents has no terms to compare: its words and its id still tell it
  v_now := coalesce(v_now, jsonb_build_object('lines', (select jsonb_agg(e || jsonb_build_object('id', e -> 'line_id')) from jsonb_array_elements(v_rev.lines) e)));
  select jsonb_agg(case when own.e is null then public.interworkspace_sales_line(v_sale.workspace_id, v_sale.subject_member_id, w.e)
      when public.interworkspace_same_text(x.sale, w.e) and (w.e ->> 'unit_price_cents' is null or w.e ->> 'unit_price_cents' = x.sale ->> 'unit_price_cents')
        then own.e || jsonb_build_object('quantity', w.e -> 'quantity')
      else public.interworkspace_sales_line(v_sale.workspace_id, v_sale.subject_member_id, w.e)
        || (select coalesce(jsonb_object_agg(o.key, o.value), '{}') from jsonb_each(own.e) o where o.key in ('line_id', 'supply', 'item_id', 'variant_id', 'service_id', 'vat_rate_id')) end order by w.i)
    into v_lines
    from jsonb_array_elements(p_terms -> 'lines') with ordinality w(e, i)
    left join public.interworkspace_paired(p_order.line_matches, v_now, p_terms) x on x.purchase ->> 'id' = w.e ->> 'id'
    left join jsonb_array_elements(v_rev.lines) own(e) on own.e ->> 'line_id' = x.sale ->> 'id';
  perform public.save_customer_order_draft_core(v_sale.workspace_id, p_actor, v_sale.id, v_rev.draft_version, v_sale.subject_member_id, v_rev.ordered_on,
    case when v_wanted between v_rev.ordered_on and v_rev.ordered_on + 366 then v_wanted end, v_rev.buyer_reference, v_rev.notes, v_lines, null, null, p_request_id);
end;
$fn$;
revoke execute on function public.interworkspace_into_sales_draft(public.interworkspace_orders, uuid, jsonb, uuid) from public, anon, authenticated;

-- ── answering ───────────────────────────────────────────────────────────────────────────────────────────

-- What must hold for a side to write anything on a joined order: its own switch, both links, and the other side's switches.
-- The seller's customer comes back, the one of the order's own link.
create or replace function public.interworkspace_open(p_workspace_id uuid, p_order public.interworkspace_orders)
returns uuid language plpgsql security definer set search_path = '' as $fn$
declare
  v_pair record;
begin
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if p_order.state <> 'linked' then raise exception 'the order is not joined' using errcode = 'DKQ20', detail = 'not_open'; end if;
  if not public.interworkspace_stands(p_order) then
    raise exception 'the link of the order has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  select * into v_pair from public.interworkspace_pair(p_order.workspace_id, p_order.buyer_workspace_id, false,
    (select l.member_id from public.billing_party_links l where l.id = p_order.billing_link_id),
    (select l.supplier_id from public.party_links l where l.id = p_order.party_link_id));
  return v_pair.member_id;
end;
$fn$;
revoke execute on function public.interworkspace_open(uuid, public.interworkspace_orders) from public, anon, authenticated;

-- What two businesses agree is said by a person in the app, not by an assistant, and every command names its request, so that the
-- same one sent twice acts once.
create or replace function public.interworkspace_request(p_request_id uuid)
returns void language plpgsql stable security definer set search_path = '' as $fn$
begin
  if public.mcp_is_delegated() then
    raise exception 'a linked order is changed in the app by whoever writes such orders' using errcode = 'DKN01';
  end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
end;
$fn$;
revoke execute on function public.interworkspace_request(uuid) from public, anon, authenticated;

-- One side's own joined order, held to the end, for whoever writes that side: the right first, then the pair's lock, then the row.
create or replace function public.interworkspace_own(p_workspace_id uuid, p_id uuid, out me uuid, out side text, out found_order public.interworkspace_orders)
language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.interworkspace_writer(p_workspace_id);
  select * into found_order from public.interworkspace_orders o where o.id = p_id and p_workspace_id in (o.workspace_id, o.buyer_workspace_id);
  if found_order.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  side := case p_workspace_id when found_order.workspace_id then 'seller' else 'buyer' end;
  me := case side when 'seller' then (public.customer_order_actor(p_workspace_id)).id else public.purchase_order_actor(p_workspace_id) end;
  perform public.business_link_pair_lock(found_order.workspace_id, found_order.buyer_workspace_id);
  select * into found_order from public.interworkspace_orders o where o.id = p_id for update;
end;
$fn$;
revoke execute on function public.interworkspace_own(uuid, uuid) from public, anon, authenticated;

-- What a side is told after it said or answered something: the change, how the documents stand now, and its own document.
create or replace function public.interworkspace_told(p_workspace_id uuid, p_id uuid, p_change_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('id', o.id, 'change_id', c.id, 'side', c.side, 'number', c.number, 'kind', c.kind, 'state', c.state,
      'refusal', nullif(c.refusal, ''), 'sync_state', o.sync_state, 'sync_reason', nullif(o.sync_reason, ''),
      'sync_detail', case when p_workspace_id = o.buyer_workspace_id and o.sync_detail <> '{}' then o.sync_detail end,
      'document_id', case p_workspace_id when o.workspace_id then o.sales_order_id else o.purchase_order_id end))
    from public.interworkspace_orders o left join public.interworkspace_changes c on c.id = p_change_id and c.order_id = o.id where o.id = p_id;
$fn$;
revoke execute on function public.interworkspace_told(uuid, uuid, uuid) from public, anon, authenticated;

-- Carries out what the other side's change asks of this one, as this side: the buyer's purchase order is changed at once, the
-- seller's order gets an amended draft, and a cancellation runs this side's own command. What cannot be done leaves the
-- document as it is and is said by a code. A person's acceptance and one that is given by itself (p_automatic) run it alike, for
-- the member p_me.
create or replace function public.interworkspace_carry_out(p_workspace_id uuid, p_order public.interworkspace_orders, p_change public.interworkspace_changes,
  p_me uuid, p_request_id uuid, p_automatic boolean)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_sale public.customer_orders;
  v_purchase public.purchase_orders;
  v_refusal text;
  v_detail jsonb := '{}';
  r record;
begin
  if p_change.side = 'seller' then
    -- an e-mail that may be on its way is decided first; the change waits on
    perform public.purchase_order_no_send_in_flight(p_order.purchase_order_id);
    if p_change.kind = 'revise' then
      select * into r from public.interworkspace_into_purchase_order(p_order, p_change.id, p_change.payload, p_me, p_request_id);
      v_refusal := r.refusal;
      v_detail := r.detail;
    else
      select * into v_purchase from public.purchase_orders o where o.id = p_order.purchase_order_id for update;
      if v_purchase.id is not null and v_purchase.state <> 'cancelled' then
        begin
          perform public.cancel_purchase_order_core(p_workspace_id, p_me, v_purchase.id, v_purchase.revision,
            coalesce(nullif(left(p_change.reason, 300), ''), p_order.payload ->> 'reference', '-'), md5(p_request_id::text || ':cancel')::uuid);
        exception when sqlstate '22023' or sqlstate 'DKG32' then
          v_refusal := case v_purchase.state when 'received' then 'received' else 'closed' end;
        end;
      end if;
    end if;
  elsif p_change.kind = 'revise' then
    perform public.interworkspace_into_sales_draft(p_order, p_me, p_change.payload, p_request_id);
    update public.interworkspace_changes c set agreed_by = p_me, agreed_at = now(), answered_request_id = p_request_id, automatic = p_automatic where c.id = p_change.id;
    perform public.interworkspace_settle(p_order.id);
    return public.interworkspace_told(p_workspace_id, p_order.id, p_change.id);
  else
    select * into v_sale from public.customer_orders o where o.id = p_order.sales_order_id for update;
    if v_sale.status = 'draft' then
      perform public.discard_customer_order_draft_core(p_workspace_id, p_me, v_sale.id);
    elsif v_sale.status <> 'cancelled' then
      begin
        perform public.cancel_customer_order_core(p_workspace_id, p_me, v_sale.id, p_change.reason);
      exception when sqlstate 'DKQ03' then
        v_refusal := case v_sale.status when 'invoiced' then 'invoiced' else 'delivered' end;
      end;
    end if;
  end if;
  update public.interworkspace_changes c set state = case when v_refusal is null then 'applied' else 'refused' end, refusal = coalesce(v_refusal, ''),
    agreed_by = p_me, agreed_at = coalesce(c.agreed_at, now()), answered_by = p_me, answered_at = now(), answered_request_id = p_request_id,
    automatic = p_automatic where c.id = p_change.id;
  perform public.interworkspace_settle(p_order.id, v_refusal, v_detail);
  return public.interworkspace_told(p_workspace_id, p_order.id, p_change.id);
end;
$fn$;
revoke execute on function public.interworkspace_carry_out(uuid, public.interworkspace_orders, public.interworkspace_changes, uuid, uuid, boolean) from public, anon, authenticated;

-- The change this side is asked about, held to the end with its order, for whoever writes that side.
create or replace function public.interworkspace_asked(p_workspace_id uuid, p_change_id uuid, p_number integer, out me uuid, out found_order public.interworkspace_orders,
  out found_change public.interworkspace_changes)
language plpgsql security definer set search_path = '' as $fn$
declare
  v_id uuid;
  v_own record;
begin
  perform public.interworkspace_writer(p_workspace_id);
  select o.id into v_id from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id
   where c.id = p_change_id and p_workspace_id = case c.side when 'seller' then o.buyer_workspace_id else o.workspace_id end;
  if v_id is null then raise exception 'unknown change' using errcode = 'DKQ01'; end if;
  select * into v_own from public.interworkspace_own(p_workspace_id, v_id);
  me := v_own.me;
  found_order := v_own.found_order;
  select * into found_change from public.interworkspace_changes c where c.id = p_change_id for update;
  if found_change.number is distinct from p_number or found_change.state = 'superseded' then
    raise exception 'the change was replaced since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
end;
$fn$;
revoke execute on function public.interworkspace_asked(uuid, uuid, integer) from public, anon, authenticated;

-- Agrees to the other side's change that was read. At the buyer it is written into the purchase order; at the seller it becomes
-- a draft, and the change waits until that is confirmed. The same answer again comes back as it was and does nothing.
create or replace function public.accept_counterpart_change_v1(p_workspace_id uuid, p_change_id uuid, p_number integer, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_got record;
  c public.interworkspace_changes;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select * into v_got from public.interworkspace_asked(p_workspace_id, p_change_id, p_number);
  c := v_got.found_change;
  if c.state = 'applied' or c.answered_request_id = p_request_id
     or c.state = 'pending' and c.agreed_at is not null and exists (select 1 from public.customer_order_revisions r
          where r.order_id = (v_got.found_order).sales_order_id and r.status = 'draft') then
    return public.interworkspace_told(p_workspace_id, (v_got.found_order).id, c.id);
  end if;
  if c.state <> 'pending' then raise exception 'the change was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  perform public.interworkspace_open(p_workspace_id, v_got.found_order);
  return public.interworkspace_carry_out(p_workspace_id, v_got.found_order, c, v_got.me, p_request_id, false);
end;
$fn$;
revoke execute on function public.accept_counterpart_change_v1(uuid, uuid, integer, uuid) from public, anon;
grant execute on function public.accept_counterpart_change_v1(uuid, uuid, integer, uuid) to authenticated;

-- Refuses the other side's change that was read, with a reason. Neither document is written: a wish refused leaves the two
-- equal, what the seller had confirmed leaves them different.
create or replace function public.refuse_counterpart_change_v1(p_workspace_id uuid, p_change_id uuid, p_number integer, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_got record;
  c public.interworkspace_changes;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select * into v_got from public.interworkspace_asked(p_workspace_id, p_change_id, p_number);
  c := v_got.found_change;
  if char_length(v_reason) not between 1 and 500 then
    raise exception 'refusing a change needs a reason' using errcode = 'DKQ06', detail = 'reason';
  end if;
  if c.state = 'refused' and c.answered_request_id = p_request_id then
    return public.interworkspace_told(p_workspace_id, (v_got.found_order).id, c.id);
  end if;
  if c.state <> 'pending' then raise exception 'the change was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  perform public.interworkspace_open(p_workspace_id, v_got.found_order);
  update public.interworkspace_changes x set state = 'refused', answer_reason = v_reason, answered_by = v_got.me, answered_at = now(),
    answered_request_id = p_request_id where x.id = c.id;
  perform public.interworkspace_settle(c.order_id);
  return public.interworkspace_told(p_workspace_id, c.order_id, c.id);
end;
$fn$;
revoke execute on function public.refuse_counterpart_change_v1(uuid, uuid, integer, text, uuid) from public, anon;
grant execute on function public.refuse_counterpart_change_v1(uuid, uuid, integer, text, uuid) to authenticated;

-- The buyer wishes its sent order changed: the lines it wants with their quantities, new ones by their words, and the day. A
-- line that is left out goes. It names no price: a line keeps its own, and of a new one the seller says it. The order itself
-- stays as it was sent. A wish that equals the order takes back the one that waits.
create or replace function public.change_counterpart_v1(p_workspace_id uuid, p_id uuid, p_revision integer, p_lines jsonb, p_wanted_on date, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_own record;
  o public.interworkspace_orders;
  v_purchase public.purchase_orders;
  v_change public.interworkspace_changes;
  v_now jsonb;
  v_lines jsonb := '[]';
  v_wish jsonb;
  v_was jsonb;
  v_line public.purchase_order_lines;
  v_unit text;
  e jsonb;
  n int := 0;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select * into v_own from public.interworkspace_own(p_workspace_id, p_id);
  o := v_own.found_order;
  if v_own.side <> 'buyer' then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_change from public.interworkspace_changes c where c.order_id = o.id and c.side = 'buyer' and c.request_id = p_request_id;
  if v_change.id is not null then return public.interworkspace_told(p_workspace_id, o.id, v_change.id); end if;
  perform public.interworkspace_open(p_workspace_id, o);
  select * into v_purchase from public.purchase_orders p where p.id = o.purchase_order_id for update;
  if v_purchase.state is null or v_purchase.state not in ('sent', 'partly_received') or v_purchase.closed_at is not null then
    raise exception 'only an order that was sent and is not complete is changed this way' using errcode = 'DKQ20', detail = 'not_open';
  end if;
  if v_purchase.revision is distinct from p_revision then
    raise exception 'the order changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) not between 1 and 100 then
    raise exception 'an order has between 1 and 100 lines' using errcode = 'DKQ06', detail = 'lines';
  end if;
  v_now := public.interworkspace_purchase_terms(v_purchase);
  for e in select x.value from jsonb_array_elements(p_lines) with ordinality x order by x.ordinality loop
    n := n + 1;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,7}([.][0-9]{1,6})?$' or (e ->> 'quantity')::numeric not between 0.000001 and 1000000 then
      raise exception 'line % has no quantity', n using errcode = 'DKQ06', detail = 'line_' || n || '_quantity';
    end if;
    if e ->> 'id' is not null then
      select x.l into v_was from jsonb_array_elements(v_now -> 'lines') x(l) where x.l ->> 'id' = e ->> 'id';
      if v_was is null or exists (select 1 from jsonb_array_elements(v_lines) x(l) where x.l ->> 'id' = e ->> 'id') then
        raise exception 'line % is not one of the order', n using errcode = 'DKQ06', detail = 'line_' || n || '_id';
      end if;
      v_lines := v_lines || jsonb_build_array(v_was || jsonb_build_object('quantity', trim_scale((e ->> 'quantity')::numeric)::text));
    else
      if char_length(btrim(coalesce(e ->> 'description', ''))) not between 1 and 300 then
        raise exception 'line % says nothing', n using errcode = 'DKQ06', detail = 'line_' || n || '_description';
      end if;
      v_unit := nullif(btrim(e ->> 'unit'), '');
      if not public.unit_is_pickable(p_workspace_id, v_unit, null) then
        raise exception 'line % has an unknown unit', n using errcode = 'DKQ06', detail = 'line_' || n || '_unit';
      end if;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id', gen_random_uuid(), 'description', btrim(e ->> 'description'),
        'quantity', trim_scale((e ->> 'quantity')::numeric)::text, 'article_code', nullif(left(btrim(e ->> 'article_code'), 64), ''),
        'unit', case when v_unit is not null then jsonb_build_object('code', v_unit, 'label', coalesce(
          (select u.label from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = v_unit), v_unit)) end)));
    end if;
  end loop;
  -- what can never be written into the order is refused at once, by its line; the guards say the same when it is written
  for v_line in select l.* from public.purchase_order_lines l where l.order_id = v_purchase.id order by l.line_no loop
    select (x.l ->> 'quantity')::numeric into v_line.quantity from (select 1) one left join jsonb_array_elements(v_lines) x(l) on x.l ->> 'id' = v_line.id::text;
    if coalesce(v_line.quantity, 0) < v_line.received_quantity + v_line.rejected_quantity then
      raise exception 'line % was received', v_line.line_no using errcode = 'DKQ19', detail = 'line_' || v_line.line_no || '_received';
    end if;
    if public.purchase_order_line_bill(v_purchase.id, v_line.line_no) is not null
       and coalesce(v_line.quantity, 0) < (select l.quantity from public.purchase_order_lines l where l.id = v_line.id) then
      raise exception 'line % is billed', v_line.line_no using errcode = 'DKQ19', detail = 'line_' || v_line.line_no || '_billed:'
        || public.purchase_order_line_bill(v_purchase.id, v_line.line_no);
    end if;
  end loop;
  v_wish := jsonb_strip_nulls((v_now - 'net_cents') || jsonb_build_object('lines', v_lines, 'wanted_on', p_wanted_on));
  if v_wish = v_now - 'net_cents' then
    update public.interworkspace_changes c set state = 'superseded', answered_at = now() where c.order_id = o.id and c.side = 'buyer' and c.state = 'pending';
  else
    v_change := public.interworkspace_say(o, 'buyer', 'revise', v_wish || case when (select bool_and(x.l ? 'unit_price_cents') from jsonb_array_elements(v_lines) x(l))
      then jsonb_build_object('net_cents', (select sum(round((x.l ->> 'quantity')::numeric * (x.l ->> 'unit_price_cents')::bigint))::bigint from jsonb_array_elements(v_lines) x(l)))
      else '{}' end, '', v_own.me, p_request_id);
  end if;
  perform public.interworkspace_settle(o.id);
  perform public.interworkspace_take_over(o.id, v_change.id);
  return public.interworkspace_told(p_workspace_id, o.id, v_change.id);
end;
$fn$;
revoke execute on function public.change_counterpart_v1(uuid, uuid, integer, jsonb, date, uuid) from public, anon;
grant execute on function public.change_counterpart_v1(uuid, uuid, integer, jsonb, date, uuid) to authenticated;

-- A fingerprint of what a side's document states, which an answer to it names.
create or replace function public.interworkspace_seen(p_state text, p_terms jsonb)
returns text language sql immutable set search_path = '' as $fn$
  select encode(sha256(convert_to(p_state || coalesce(p_terms::text, ''), 'UTF8')), 'hex');
$fn$;
revoke execute on function public.interworkspace_seen(text, jsonb) from public, anon, authenticated;

-- For an order whose documents differ and where nothing waits. Taking theirs: what the other document states now, as it was read
-- (p_digest), is taken into this side's own, as though the other side had just sent it. Sending mine: what one's own document
-- states waits for the other side.
create or replace function public.interworkspace_settle_difference(p_workspace_id uuid, p_id uuid, p_take boolean, p_digest text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_own record;
  o public.interworkspace_orders;
  v_side text;
  v_change public.interworkspace_changes;
  f record;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select * into v_own from public.interworkspace_own(p_workspace_id, p_id);
  o := v_own.found_order;
  v_side := case when p_take then case v_own.side when 'seller' then 'buyer' else 'seller' end else v_own.side end;
  select * into v_change from public.interworkspace_changes c where c.order_id = o.id and c.side = v_side
     and p_request_id = case when p_take then c.answered_request_id else c.request_id end;
  if v_change.id is not null then return public.interworkspace_told(p_workspace_id, o.id, v_change.id); end if;
  perform public.interworkspace_open(p_workspace_id, o);
  if (select s.state from public.interworkspace_sync(o) s) <> 'diverged' then
    raise exception 'the two documents do not differ, or a change waits' using errcode = 'DKQ20', detail = 'stale';
  end if;
  select * into f from public.interworkspace_firm(o, v_side);
  if p_take and public.interworkspace_seen(f.state, f.terms) is distinct from p_digest then
    raise exception 'the other document changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if f.state = 'unstated' then
    raise exception 'the lines of the document cannot be handed over' using errcode = 'DKQ19', detail = 'document';
  elsif f.state not in ('stands', 'cancelled') then
    raise exception 'only a document that was sent or confirmed is handed over' using errcode = 'DKQ20', detail = 'not_open';
  end if;
  v_change := public.interworkspace_say(o, v_side, case f.state when 'cancelled' then 'cancel' else 'revise' end,
    case f.state when 'cancelled' then null else f.terms end, '', case when not p_take then v_own.me end, case when not p_take then p_request_id end);
  if p_take then return public.interworkspace_carry_out(p_workspace_id, o, v_change, v_own.me, p_request_id, false); end if;
  perform public.interworkspace_settle(o.id);
  perform public.interworkspace_take_over(o.id, v_change.id);
  return public.interworkspace_told(p_workspace_id, o.id, v_change.id);
end;
$fn$;
revoke execute on function public.interworkspace_settle_difference(uuid, uuid, boolean, text, uuid) from public, anon, authenticated;

-- Takes the other side's terms, as they were read, into one's own document: at the buyer into the purchase order, at the seller
-- into an amended draft.
create or replace function public.take_counterpart_v1(p_workspace_id uuid, p_id uuid, p_digest text, p_request_id uuid)
returns jsonb language sql security definer set search_path = '' as $fn$
  select public.interworkspace_request(p_request_id);
  select public.interworkspace_writer(p_workspace_id);
  select public.interworkspace_settle_difference(p_workspace_id, p_id, true, p_digest, p_request_id);
$fn$;
revoke execute on function public.take_counterpart_v1(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.take_counterpart_v1(uuid, uuid, text, uuid) to authenticated;

-- Sends one's own terms to the other side, as a change that waits for it.
create or replace function public.send_counterpart_v1(p_workspace_id uuid, p_id uuid, p_request_id uuid)
returns jsonb language sql security definer set search_path = '' as $fn$
  select public.interworkspace_request(p_request_id);
  select public.interworkspace_writer(p_workspace_id);
  select public.interworkspace_settle_difference(p_workspace_id, p_id, false, null, p_request_id);
$fn$;
revoke execute on function public.send_counterpart_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.send_counterpart_v1(uuid, uuid, uuid) to authenticated;

-- ── taking over by itself ───────────────────────────────────────────────────────────────────────────────

-- Accepts a proposal for a member of the side that received it, whose order is held: a person's acceptance and one that is given
-- by itself (p_automatic) run this alike. The other side's document is linked to a draft made through one's own commands.
create or replace function public.interworkspace_accept(p_row public.interworkspace_orders, p_me uuid, p_version integer, p_request_id uuid, p_automatic boolean)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_mine uuid := case p_row.origin when 'purchase_order' then p_row.workspace_id else p_row.buyer_workspace_id end;
  v_kind text := case p_row.origin when 'purchase_order' then 'sales_order' else 'purchase_order' end;
  v_pair record;
  v_made uuid;
begin
  if p_row.state in ('linked', 'refused') then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(p_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the customer and the supplier are those of the row's own two links, never of another link of the same businesses
  select * into v_pair from public.interworkspace_pair(p_row.workspace_id, p_row.buyer_workspace_id, p_row.origin = 'quote',
    (select l.member_id from public.billing_party_links l where l.id = p_row.billing_link_id),
    (select l.supplier_id from public.party_links l where l.id = p_row.party_link_id));
  if v_pair.billing_link_id <> p_row.billing_link_id or v_pair.party_link_id <> p_row.party_link_id then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the document itself is held before it is judged, so that a revision or a cancellation comes before this or after it
  if p_row.origin = 'quote' then perform 1 from public.customer_quotes q where q.id = p_row.quote_id for update;
  elsif p_row.origin = 'sales_order' then perform 1 from public.customer_orders o where o.id = p_row.sales_order_id for update;
  else perform 1 from public.purchase_orders o where o.id = p_row.purchase_order_id for update; end if;
  if p_row.version is distinct from p_version or not public.interworkspace_current(p_row) then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if exists (select 1 from public.workspaces w where w.id = v_mine and w.currency_code is distinct from p_row.payload ->> 'currency') then
    raise exception 'the two businesses do not use the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;

  if v_kind = 'sales_order' then
    v_made := (public.interworkspace_make_sales_order_core(v_mine, p_me, v_pair.member_id, p_row.payload, p_request_id) ->> 'order_id')::uuid;
  else
    if p_row.origin = 'quote' then
      perform public.customer_quote_decide(p_row.workspace_id, p_row.quote_id, p_row.document_revision, 'accepted',
        public.workspace_today(p_row.workspace_id), 'linked_business', '', null);
    end if;
    v_made := (public.interworkspace_make_purchase_order_core(v_mine, p_me, v_pair.supplier_id, p_row.payload, p_row.items, p_request_id) ->> 'id')::uuid;
    if p_row.origin = 'quote' then
      update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'linked', revision = revision + 1 where id = v_made;
    end if;
    if (select sum(round(l.quantity * l.unit_price_cents)) from public.purchase_order_lines l where l.order_id = v_made)
       is distinct from (p_row.payload ->> 'net_cents')::numeric then
      raise exception 'the order does not give the total of the terms' using errcode = 'DKQ19', detail = 'document';
    end if;
  end if;
  update public.interworkspace_orders set state = 'linked', answered_by = p_me, answered_at = now(), answered_request_id = p_request_id, automatic = p_automatic,
    sales_order_id = case v_kind when 'sales_order' then v_made else sales_order_id end,
    purchase_order_id = case v_kind when 'purchase_order' then v_made else purchase_order_id end,
    line_matches = public.interworkspace_match_places(p_row.payload, case v_kind when 'purchase_order' then v_made else p_row.purchase_order_id end)
   where id = p_row.id;
  return jsonb_build_object('id', p_row.id, 'state', 'linked', 'version', p_row.version, 'kind', v_kind, 'document_id', v_made);
end;
$fn$;
revoke execute on function public.interworkspace_accept(public.interworkspace_orders, uuid, integer, uuid, boolean) from public, anon, authenticated;

-- Accepts a proposal as it was read, by whoever writes such orders in the app. The same answer again comes back as it was.
-- restates 1411
create or replace function public.accept_counterpart_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_got record;
  v_row public.interworkspace_orders;
begin
  if auth.uid() is null then raise exception 'a proposal is answered by whoever writes such orders' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'a proposal is answered in the app by whoever writes such orders' using errcode = 'DKN01';
  end if;
  v_got := public.interworkspace_received(p_workspace_id, p_id);
  v_row := v_got.found_order;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  if v_row.state = 'linked' and v_row.version = p_version then
    return jsonb_build_object('id', v_row.id, 'state', 'linked', 'version', v_row.version,
      'kind', case v_row.origin when 'purchase_order' then 'sales_order' else 'purchase_order' end,
      'document_id', case v_row.origin when 'purchase_order' then v_row.sales_order_id else v_row.purchase_order_id end);
  end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  return public.interworkspace_accept(v_row, v_got.me, p_version, p_request_id, false);
end;
$fn$;
revoke execute on function public.accept_counterpart_v1(uuid, uuid, integer, uuid) from public, anon;

-- The member for whom a side takes over by itself what comes in on an order: whoever switched that on at the side's own link of
-- it, while they are active there and hold the right that side's orders ask for. Null: a person answers.
create or replace function public.interworkspace_auto(p_order public.interworkspace_orders, p_side text)
returns uuid language sql stable security definer set search_path = '' as $fn$
  select m.id
    from (select l.workspace_id, l.auto_accept_by, 'issueInvoices' as needs from public.billing_party_links l
           where p_side = 'seller' and l.id = p_order.billing_link_id and l.state = 'confirmed' and l.auto_accept
          union all
          select l.workspace_id, l.auto_accept_by, 'managePurchases' from public.party_links l
           where p_side = 'buyer' and l.id = p_order.party_link_id and l.state = 'confirmed' and l.auto_accept) s
    join public.members m on m.id = s.auto_accept_by and m.workspace_id = s.workspace_id and m.status = 'active'
   where public.member_has_permission(m.id, s.needs);
$fn$;
revoke execute on function public.interworkspace_auto(public.interworkspace_orders, text) from public, anon, authenticated;

-- Takes over what was just sent, a proposal or the change p_change_id, when the side it is sent to has that switched on; the
-- order comes back as it stands then. It is called by the command that sends, in its transaction, with the pair and the order
-- held. A quote waits for a person, for accepting it places an order; so does a cancellation once anything arrived or a bill
-- waits or is approved, and everything that is refused: then all of it is undone here, and what was sent waits as it would have.
-- The sender's command goes through either way.
--
-- At the seller's side the sender holds its purchase order and a sales order is taken after it, against the usual order. No
-- other writer can hold that sales order and wait for this purchase order: whoever takes both documents of a pair (a proposal,
-- an acceptance, a change, and the confirmation, closing or cancellation of a linked order) holds the pair before either of them,
-- and the pair is held here; a delivery, an invoice, a receipt or a bill takes the one document of its own side and no other.
create or replace function public.interworkspace_take_over(p_id uuid, p_change_id uuid)
returns public.interworkspace_orders language plpgsql security definer set search_path = '' as $fn$
declare
  v_row public.interworkspace_orders;
  v_change public.interworkspace_changes;
  v_side text;
  v_me uuid;
  v_told jsonb;
begin
  select * into v_row from public.interworkspace_orders o where o.id = p_id;
  if v_row.state = 'proposed' and p_change_id is null and v_row.origin <> 'quote' then
    v_side := case v_row.origin when 'purchase_order' then 'seller' else 'buyer' end;
  elsif v_row.state = 'linked' and p_change_id is not null then
    select * into v_change from public.interworkspace_changes c where c.id = p_change_id and c.state = 'pending' and c.agreed_at is null;
    v_side := case v_change.side when 'seller' then 'buyer' when 'buyer' then 'seller' end;
  end if;
  v_me := public.interworkspace_auto(v_row, v_side);
  if v_me is null then return v_row; end if;
  begin
    if v_change.id is null then
      perform public.interworkspace_accept(v_row, v_me, v_row.version, md5(v_row.id::text || ':' || v_row.version || ':auto')::uuid, true);
    else
      if v_change.side = 'seller' and v_change.kind = 'cancel' then
        -- held first, so that a receipt or a bill that is being written is seen
        perform 1 from public.purchase_orders o where o.id = v_row.purchase_order_id for update;
        if exists (select 1 from public.purchase_order_lines l where l.order_id = v_row.purchase_order_id and l.received_quantity + l.rejected_quantity > 0)
           or exists (select 1 from public.purchase_documents d where d.purchase_order_id = v_row.purchase_order_id and d.kind = 'bill' and d.state in ('pending', 'approved')) then
          return v_row;
        end if;
      end if;
      perform public.interworkspace_open(case v_side when 'seller' then v_row.workspace_id else v_row.buyer_workspace_id end, v_row);
      v_told := public.interworkspace_carry_out(case v_side when 'seller' then v_row.workspace_id else v_row.buyer_workspace_id end, v_row, v_change, v_me,
        md5(v_change.id::text || ':auto')::uuid, true);
      if v_told ->> 'state' = 'refused' then
        raise exception 'the change is not taken over: %', v_told ->> 'refusal' using errcode = 'DKQ19';
      end if;
    end if;
  -- each code that ends in 000 stands for its whole class: a refusal of the business rules, a value or a state that does not fit,
  -- a missing right. Two transactions that meet (class 40) are not among them: the server settles those with the whole command.
  exception when sqlstate 'DK000' or plpgsql_error or data_exception or integrity_constraint_violation or object_not_in_prerequisite_state
      or insufficient_privilege then
    raise log 'linked order % waits for a person: % %', p_id, sqlstate, sqlerrm;
  end;
  select * into v_row from public.interworkspace_orders o where o.id = p_id;
  return v_row;
end;
$fn$;
revoke execute on function public.interworkspace_take_over(uuid, uuid) from public, anon, authenticated;

-- A proposal that is new or says something new is taken over at once where that is switched on, and the command says so; the same
-- command sent again finds its counterpart and answers the same.
do $do$
declare v_def text := pg_get_functiondef('public.propose_counterpart_v1(uuid,text,uuid,uuid,integer,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, E'v_me, p_request_id)\n    returning * into v_row;', E'v_me, p_request_id)\n    returning * into v_row;\n    v_row := public.interworkspace_take_over(v_row.id, null);');
  v_def := pg_temp.anchor_replace(v_def, 'where o.id = v_row.id returning * into v_row;', E'where o.id = v_row.id returning * into v_row;\n    v_row := public.interworkspace_take_over(v_row.id, null);');
  v_def := pg_temp.anchor_replace(v_def, E'  if exists (select 1 from public.interworkspace_orders o where o.state = ''linked''\n', $n$  select * into v_row from public.interworkspace_orders o where o.state = 'linked' and o.automatic and o.proposed_request_id = p_request_id
     and (o.workspace_id, o.buyer_workspace_id, o.document_revision) = (v_seller, v_buyer, p_revision)
     and p_document_id = case p_kind when 'quote' then o.quote_id when 'sales_order' then o.sales_order_id else o.purchase_order_id end;
  if v_row.id is not null then return jsonb_build_object('id', v_row.id, 'state', v_row.state, 'version', v_row.version); end if;
  if exists (select 1 from public.interworkspace_orders o where o.state = 'linked'
$n$);
  if v_def is null then raise exception 'propose_counterpart_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- Switches on or off, at a link of one's own, that what the linked business sends about orders is taken over by itself: at the
-- link of a customer for whoever issues invoices, at the link of a supplier for whoever purchases, always a person in the app.
-- On asks for the function and a confirmed link; off is always possible. It answers nothing that waits already: that stays for a
-- person, and what comes in from then on is taken over in the name of whoever switched it on. Switched on again it stays with
-- that member, unless they can no longer stand for it.
create or replace function public.set_counterpart_auto_v1(p_workspace_id uuid, p_link_id uuid, p_on boolean, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_me uuid := public.interworkspace_me(p_workspace_id);
  v_side text;
  v_other uuid;
  v_needs text;
  v_was record;
  v_by uuid;
  v_since timestamptz;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select x.side, x.other into v_side, v_other
    from (select 'seller' as side, l.target_workspace_id as other from public.billing_party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id
          union all
          select 'buyer', l.target_workspace_id from public.party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id and l.subject_kind = 'supplier') x;
  if v_side is null then raise exception 'unknown link' using errcode = 'DKQ01'; end if;
  v_needs := case v_side when 'seller' then 'issueInvoices' else 'managePurchases' end;
  if v_me is null or public.has_permission(p_workspace_id, v_needs) is not true then
    raise exception 'what comes in by itself is settled by whoever writes these orders' using errcode = 'DKN01';
  end if;
  if p_on is null then raise exception 'on or off is required' using errcode = 'DKQ06', detail = 'on'; end if;
  if p_on then perform public.require_feature(p_workspace_id, 'interWorkspaceOrders'); end if;
  -- the pair first, as everything that takes over reads the setting with the pair held
  perform public.business_link_pair_lock(case v_side when 'seller' then p_workspace_id else v_other end, case v_side when 'seller' then v_other else p_workspace_id end);
  if v_side = 'seller' then select l.state, l.auto_accept_since as since, l.auto_accept_by as by_member into v_was from public.billing_party_links l where l.id = p_link_id for update;
  else select l.state, l.auto_accept_since as since, l.auto_accept_by as by_member into v_was from public.party_links l where l.id = p_link_id for update; end if;
  if p_on and v_was.state <> 'confirmed' then raise exception 'the link is not confirmed' using errcode = 'DKQ22', detail = 'no_link'; end if;
  if p_on then
    if exists (select 1 from public.members m where m.id = v_was.by_member and m.status = 'active' and public.member_has_permission(m.id, v_needs)) then
      v_by := v_was.by_member;
      v_since := v_was.since;
    else
      v_by := v_me;
      v_since := now();
    end if;
  end if;
  if v_side = 'seller' then
    update public.billing_party_links l set auto_accept = p_on, auto_accept_since = v_since, auto_accept_by = v_by
     where l.id = p_link_id and (l.auto_accept, l.auto_accept_since, l.auto_accept_by) is distinct from (p_on, v_since, v_by);
  else
    update public.party_links l set auto_accept = p_on, auto_accept_since = v_since, auto_accept_by = v_by
     where l.id = p_link_id and (l.auto_accept, l.auto_accept_since, l.auto_accept_by) is distinct from (p_on, v_since, v_by);
  end if;
  return jsonb_build_object('link_id', p_link_id, 'side', v_side) || public.interworkspace_auto_said(p_on, v_since, v_by);
end;
$fn$;
revoke execute on function public.set_counterpart_auto_v1(uuid, uuid, boolean, uuid) from public, anon;
grant execute on function public.set_counterpart_auto_v1(uuid, uuid, boolean, uuid) to authenticated;

-- What a business reads of the setting at its own link: whether it is on, since when, and the name of who switched it on.
create or replace function public.interworkspace_auto_said(p_on boolean, p_since timestamptz, p_by uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_build_object('auto_accept', p_on) || jsonb_strip_nulls(jsonb_build_object('auto_accept_since', p_since,
    'auto_accept_by', (select nullif(public.profile_full_name(p), '') from public.members m join public.profiles p on p.id = m.user_id where m.id = p_by)));
$fn$;
revoke execute on function public.interworkspace_auto_said(boolean, timestamptz, uuid) from public, anon, authenticated;

-- The two lists of a business's own links say it too; what the business asked reads of a link does not.
do $do$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.billing_party_links_v1(uuid)'::regprocedure), $o$'business', case when l.state = 'confirmed' then w.name end)$o$,
    $n$'business', case when l.state = 'confirmed' then w.name end) || public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)$n$);
  if v_def is null then raise exception 'billing_party_links_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.party_links_v1(uuid,text)'::regprocedure), $o$'hours_shared', l.hours_shared_at is not null)$o$,
    $n$'hours_shared', l.hours_shared_at is not null)
                     || case when l.subject_kind = 'supplier' then public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by) else '{}' end$n$);
  if v_def is null then raise exception 'party_links_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- ── reading ─────────────────────────────────────────────────────────────────────────────────────────────

-- One side's terms for a reader, each line with the id of the other side's line it belongs to (match); null stays null.
create or replace function public.interworkspace_matched(p_matches jsonb, p_side text, p_terms jsonb, p_other jsonb)
returns jsonb language sql immutable set search_path = '' as $fn$
  select p_terms || jsonb_build_object('lines', (select jsonb_agg(l.e || case when m.id is null then '{}' else jsonb_build_object('match', m.id) end order by l.i)
    from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)
    left join lateral (select case p_side when 'seller' then x.purchase ->> 'id' else x.sale ->> 'id' end as id
      from public.interworkspace_paired(p_matches, case p_side when 'seller' then p_terms else p_other end, case p_side when 'seller' then p_other else p_terms end) x
      where l.e ->> 'id' = case p_side when 'seller' then x.sale ->> 'id' else x.purchase ->> 'id' end) m on true));
$fn$;
revoke execute on function public.interworkspace_matched(jsonb, text, jsonb, jsonb) from public, anon, authenticated;

-- What a side reads of a joined order besides the proposal: how the two documents stand, its own terms and the other's, what
-- waits and what was answered last. Each side reads the other's terms while the link stands and both have the function on: those
-- it sent or confirmed, never a draft. Otherwise there are none (theirs is missing), how the two stand is what was last written
-- down, and what was exchanged stays readable without an answer. Why the two differ is a code; the line and the bill behind it
-- are the buyer's alone, and that something was taken over by itself is read by the side that took it. No id of the other document, no person and no note of it.
create or replace function public.interworkspace_side(p_order public.interworkspace_orders, p_side text)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_runs boolean := public.interworkspace_tells(p_order);
  v_state text := p_order.sync_state;
  v_reason text := p_order.sync_reason;
  v_detail jsonb := p_order.sync_detail;
  v_theirs jsonb;
  s record;
  m record;
  t record;
begin
  if p_order.state not in ('linked', 'ended') or p_order.answered_at is null then
    return jsonb_build_object('sync_state', p_order.sync_state);
  end if;
  select * into m from public.interworkspace_firm(p_order, p_side);
  if v_runs then
    select * into s from public.interworkspace_sync(p_order);
    -- the reason an agreed change was not written is kept while the two still differ
    if s.state <> 'diverged' or v_state <> 'diverged' or v_reason = '' then
      v_reason := s.reason;
      v_detail := '{}';
    end if;
    v_state := s.state;
    select * into t from public.interworkspace_firm(p_order, case p_side when 'seller' then 'buyer' else 'seller' end);
    if t.state = 'draft' then t.terms := null; end if;
    v_theirs := jsonb_build_object('state', t.state, 'digest', public.interworkspace_seen(t.state, t.terms),
      'terms', public.interworkspace_matched(p_order.line_matches, case p_side when 'seller' then 'buyer' else 'seller' end, t.terms, m.terms));
  end if;
  return jsonb_strip_nulls(jsonb_build_object('sync_state', v_state, 'sync_reason', nullif(v_reason, ''),
      'sync_detail', case when p_side = 'buyer' and v_detail <> '{}' then v_detail end,
      'automatic', case when p_order.automatic and p_side = case p_order.origin when 'purchase_order' then 'seller' else 'buyer' end then true end,
      'mine', jsonb_build_object('state', m.state, 'terms', m.terms), 'theirs', v_theirs))
    || jsonb_build_object('changes', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', c.id, 'number', c.number, 'side', c.side, 'kind', c.kind,
          'made_at', c.made_at, 'reason', nullif(c.reason, ''), 'agreed_at', c.agreed_at, 'automatic', case when c.automatic and c.side <> p_side then true end,
          'can_answer', v_runs and c.side <> p_side,
          'terms', case when c.kind = 'revise' then case when c.side = p_side then c.payload else public.interworkspace_matched(p_order.line_matches, c.side, c.payload, m.terms) end end)) order by c.made_at, c.side), '[]')
        from public.interworkspace_changes c where c.order_id = p_order.id and c.state = 'pending'),
      'answered', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('number', c.number, 'side', c.side, 'kind', c.kind, 'state', c.state,
          'refusal', nullif(c.refusal, ''), 'reason', nullif(c.answer_reason, ''), 'answered_at', c.answered_at,
          'automatic', case when c.automatic and c.state = 'applied' and c.side <> p_side then true end)) order by c.side), '[]')
        from (select distinct on (x.side) x.* from public.interworkspace_changes x where x.order_id = p_order.id and x.state in ('applied', 'refused') order by x.side, x.number desc) c));
end;
$fn$;
revoke execute on function public.interworkspace_side(public.interworkspace_orders, text) from public, anon, authenticated;

do $do$
declare v_def text := pg_get_functiondef('public.counterparts_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, 'select jsonb_agg(jsonb_build_object(' || E'\n', 'select jsonb_agg(public.interworkspace_side(x.o, x.side) || jsonb_build_object(' || E'\n');
  v_def := pg_temp.anchor_replace(v_def, E'''sync_state'', (x.o).sync_state, ', '');
  if v_def is null then raise exception 'counterparts_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- What waits for the person signed in, per business and kind: among the orders the proposals and the changes to answer.
-- with 1325 and 1411
-- restates 1313: 11 of 138 lines change
CREATE OR REPLACE FUNCTION public.my_waiting_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_requests jsonb;
  v_joins jsonb;
  v_links jsonb;
  v_invoices jsonb;
  v_orders jsonb;
begin
  -- a personal read across businesses: no one, or an assistant acting for someone, reads nothing
  if auth.uid() is null then
    return '[]'::jsonb;
  end if;
  if public.mcp_is_delegated() then
    return '[]'::jsonb;
  end if;

  -- each kind is one statement over all the businesses; one that is refused leaves its variable null and the others stand
  begin
    -- reading a request depends on its type and on being one of its two people: asked once for each, not once per request
    with readable as materialized (
      select k.me, k.type, k.involved,
             public.event_readable_by(k.me, k.workspace_id, k.type, case when k.involved then k.me end, null) as yes
        from (select distinct m.id as me, m.workspace_id, e.type,
                     coalesce(m.id in (e.actor_member_id, e.subject_member_id), false) as involved
                from public.members m
                join public.events e on e.workspace_id = m.workspace_id and e.status = 'pending'
               where m.user_id = auth.uid() and m.status = 'active') k)
    select coalesce(jsonb_object_agg(x.ws, x.said) filter (where not x.joining), '{}'::jsonb),
           coalesce(jsonb_object_agg(x.ws, x.said) filter (where x.joining), '{}'::jsonb)
      into v_requests, v_joins
      from (select e.workspace_id as ws, e.type = 'member_join' as joining,
                   jsonb_build_object('count', count(*), 'since', min(e.created_at)) as said
              from public.members me
              join public.events e on e.workspace_id = me.workspace_id and e.status = 'pending'
              join readable r on r.me = me.id and r.type = e.type and r.yes
                   and r.involved = coalesce(me.id in (e.actor_member_id, e.subject_member_id), false)
             where me.user_id = auth.uid() and me.status = 'active'
               -- an older one is settled by sweep_pending_events the moment its business opens: nobody would find it there
               and e.created_at >= now() - make_interval(days => 7)
               and public.event_type_waits_for_decision(e.type) is true
               and not exists (select 1 from public.event_decisions d where d.event_id = e.id and d.member_id = me.id)
               and public.booking_event_visible(e.workspace_id, e.reservation_id)
               and (exists (select 1 from public.request_deciders(e) d where d.member_id = me.id)
                    or public.request_decided_alone(e, me.id)
                    -- the owner decides their own where the rule of the business lets them; what is about themselves not
                    -- where the rule asks one person after another, and never through an assistant
                    or (me.is_owner and e.actor_member_id = me.id
                        and coalesce((select vp.owner_may_self_validate
                                         and (e.subject_member_id <> me.id
                                              or (not coalesce(vp.sequential, false) and not public.mcp_is_delegated()))
                                        from public.effective_validation_policy(e.workspace_id, e.type) vp), false)))
             group by 1, 2) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_requests := null;
    v_joins := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_links
      from (select l.target_workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(l.requested_at)) as said
              from (select b.target_workspace_id, b.requested_at from public.billing_party_links b where b.state = 'requested'
                    union all
                    select p.target_workspace_id, p.requested_at from public.party_links p where p.state = 'requested') l
              join public.members me on me.workspace_id = l.target_workspace_id
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_links := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_invoices
      from (select i.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(i.created_datetime)) as said
              from public.members me
              cross join lateral public.einvoice_inbox_rights(me.workspace_id) r
              join public.einvoice_inbox i on i.workspace_id = me.workspace_id and i.status = 'received'
                   and (i.origin = 'file' and r.files
                        or i.source_invoice_id is not null and r.linked and not exists (
                             select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
                              where s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id
                                and d.state in ('draft', 'pending')))
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_invoices := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_orders
      from (select me.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(w.since)) as said
              from public.members me
              cross join lateral public.interworkspace_rights(me.workspace_id) r
              cross join lateral (
                select o.proposed_at as since from public.interworkspace_orders o
                 where o.state = 'proposed'
                   and (r.sells and o.workspace_id = me.workspace_id and o.origin = 'purchase_order'
                        or r.buys and o.buyer_workspace_id = me.workspace_id and o.origin <> 'purchase_order')
                   and public.interworkspace_stands(o) and public.interworkspace_current(o)
                union all
                -- a wish the seller took into its draft was answered
                select c.made_at from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id
                 where c.state = 'pending' and c.agreed_at is null and o.state = 'linked'
                   and (r.sells and o.workspace_id = me.workspace_id and c.side = 'buyer'
                        or r.buys and o.buyer_workspace_id = me.workspace_id and c.side = 'seller')
                   and public.interworkspace_tells(o)) w
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_orders := null;
  end;

  -- the rights decide here, once per business, what of the above leaves the server
  return coalesce((
    with b as materialized (
      select me.workspace_id as id,
             (me.is_admin or me.is_owner) and public.has_permission(me.workspace_id, 'manageMembers') as links,
             (select r.files or r.linked from public.einvoice_inbox_rights(me.workspace_id) r) as invoices,
             (select r.sells or r.buys from public.interworkspace_rights(me.workspace_id) r) as orders
        from public.members me
       where me.user_id = auth.uid() and me.status = 'active')
    select jsonb_agg(jsonb_build_object('workspace_id', b.id, 'failed', (
               select coalesce(jsonb_agg(k.kind order by k.at), '[]'::jsonb)
                 from (values (1, 'requests', true, v_requests), (2, 'joins', true, v_joins),
                              (3, 'links', b.links, v_links), (4, 'invoices', b.invoices, v_invoices), (5, 'orders', b.orders, v_orders)) k(at, kind, mine, read)
                where k.mine and k.read is null))
             || (select coalesce(jsonb_object_agg(k.kind, coalesce(k.read -> b.id::text, '{"count": 0}'::jsonb)), '{}'::jsonb)
                   from (values ('requests', true, v_requests), ('joins', true, v_joins),
                                ('links', b.links, v_links), ('invoices', b.invoices, v_invoices), ('orders', b.orders, v_orders)) k(kind, mine, read)
                  where k.mine and k.read is not null)
             order by b.id)
      from b), '[]'::jsonb);
end;
$function$;
revoke execute on function public.my_waiting_v1() from public, anon;

select public.set_deskilo_schema_version(1423);
