-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table and new columns; every command an app calls keeps its name, its arguments and its answer)
--
-- What an order that two linked businesses share needs before a change of it can pass between them (1437 is the exchange).
--
--   * interworkspace_changes keeps what one side changed or wishes: the terms, who agreed and when, and the purchase order's
--     terms before and after. At most one waits per side. Nothing writes it yet.
--   * The two guards of a purchase order that was sent let an agreed change through, and say what it may move: never below what
--     was received, and what a bill that waits or is approved charges keeps item, unit, price, rate and quantity.
--   * What writes one of the two documents holds the pair, then their order, then the sales order, then the purchase order.
--   * A command that writes an order asks who is signed in; its core does the work for the member it is handed.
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

select public.set_deskilo_schema_version(1436);
