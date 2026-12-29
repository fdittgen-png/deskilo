-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release sees a purchase order that went this way as sent, and one that came back as a draft again; it
-- offers none of the new commands, and the function is off by default)
--
-- One purchase order and its answer between two businesses on different servers.
--   remote_orders   one row on each server under the same order_ref: the terms as sent, their fingerprint, the state, the answer.
-- The buyer's server sends order.place and later perhaps order.withdraw; the supplier's server order.confirmed or order.declined.
-- All of them go through business_outbox and are taken by business_inbox_accept, under the lock of the link. What the supplier's
-- server answers to order.place says that it was received; to order.withdraw, which came first, the withdrawal or the confirmation.
-- The purchase order is held as one sent to a linked business on this server is: it is 'sent', so its content is frozen, and
-- interworkspace_hold, which every command on either order calls, refuses while the order is under way.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with each pair [old, new] of [p_pairs] put in; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── the table ────────────────────────────────────────────────────────────────
alter table public.purchase_orders add constraint purchase_orders_workspace_id_id_key unique (workspace_id, id);

create table public.remote_orders (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  link_id uuid not null,
  order_ref uuid not null default gen_random_uuid(),
  generation integer not null check (generation >= 1),
  side text not null check (side in ('buyer', 'seller')),
  purchase_order_id uuid,
  sales_order_id uuid,
  state text not null,
  reason text,
  terms jsonb not null default '{}',
  fingerprint text not null default '',
  lines jsonb not null default '[]',
  answer jsonb,
  request_id uuid,
  place_event_id uuid,
  acted_by uuid,
  acted_at timestamptz not null default now(),
  seen_by uuid,
  seen_at timestamptz,
  check (case side when 'buyer' then state in ('sending', 'received', 'confirmed', 'declined', 'withdrawing', 'withdrawn', 'check') and sales_order_id is null
                   else state in ('open', 'confirmed', 'declined', 'withdrawn', 'check') and purchase_order_id is null end),
  check ((state = 'check') = (reason is not null)),
  unique (workspace_id, link_id, order_ref),
  unique (workspace_id, request_id),
  foreign key (workspace_id, link_id) references public.remote_business_links(workspace_id, link_id) on delete cascade,
  foreign key (workspace_id, purchase_order_id) references public.purchase_orders(workspace_id, id) on delete set null (purchase_order_id),
  foreign key (workspace_id, sales_order_id) references public.customer_orders(workspace_id, id) on delete set null (sales_order_id),
  foreign key (workspace_id, acted_by) references public.members(workspace_id, id) on delete set null (acted_by),
  foreign key (workspace_id, seen_by) references public.members(workspace_id, id) on delete set null (seen_by)
);
create unique index remote_orders_one_under_way on public.remote_orders (purchase_order_id)
  where state in ('sending', 'received', 'confirmed', 'withdrawing');
create unique index remote_orders_one_draft on public.remote_orders (sales_order_id) where sales_order_id is not null;
create index remote_orders_link on public.remote_orders (link_id, state);
comment on table public.remote_orders is
  'A purchase order sent to a business on another server, or received from one, with the terms as sent and the answer; the other server holds its own row under the same order_ref.';
comment on column public.remote_orders.lines is
  'The supplier''s side: for each line of the terms the item it was found to be, why it cannot be told (why) and what a person chose (choice).';

-- Closed to every client: the commands below answer for it.
select public.ensure_system_columns('remote_orders');
select public.ensure_table_guards('public.remote_orders', array['managePurchases', 'issueInvoices']);
drop policy remote_orders_select on public.remote_orders;
revoke all on public.remote_orders from authenticated;

insert into public.member_column_decisions (table_name, column_name, decision, reason) values
('remote_orders', 'acted_by', 'stays', 'says who did it, not whose it is'),
('remote_orders', 'seen_by', 'stays', 'says who did it, not whose it is');
select public.member_column_guards_set();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('remote_orders', null);
-- END EXPORT TABLE ROWS

-- ── the terms ────────────────────────────────────────────────────────────────
-- How many lines an order between two servers has at most. Both servers know the same number, so it is no setting.
create function public.remote_order_max_lines()
returns integer language sql immutable set search_path = '' as $fn$ select 100 $fn$;
revoke execute on function public.remote_order_max_lines() from public, anon, authenticated;

-- What the other business is told of a purchase order, and nothing else: what a linked business on this server is told, with the
-- buyer's own code, the tax rate and the address the goods go to. No stock, no cost, no note, no name of a person.
create function public.remote_order_terms(p_order public.purchase_orders)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select t.said || jsonb_strip_nulls(jsonb_build_object(
      'delivery', (select jsonb_build_object('name', c.card -> 'legal_name', 'street', c.card -> 'street', 'postal_code', c.card -> 'postal_code',
                          'city', c.card -> 'city', 'country', c.card -> 'country_code') from (select public.business_card_of(p_order.workspace_id) as card) c),
      'lines', (select jsonb_agg(e || jsonb_strip_nulls(jsonb_build_object('vat_rate_percent', trim_scale(l.vat_rate_percent)::text,
                          'buyer_code', public.interworkspace_seller_code(l.workspace_id, l.service_id, null))) order by l.line_no)
                  from jsonb_array_elements(t.said -> 'lines') e join public.purchase_order_lines l on l.id = (e ->> 'id')::uuid)))
    from (select public.interworkspace_purchase_terms(p_order) as said) t
$fn$;
revoke execute on function public.remote_order_terms(public.purchase_orders) from public, anon, authenticated;

-- The fingerprint of terms. jsonb writes the same content always as the same text, so both servers come to the same.
create function public.remote_order_fingerprint(p_terms jsonb)
returns text language sql immutable set search_path = '' as $fn$ select encode(sha256(convert_to(p_terms::text, 'UTF8')), 'hex') $fn$;
revoke execute on function public.remote_order_fingerprint(jsonb) from public, anon, authenticated;

-- Whether what another server sent can be read as an order: each field that is used has its form and a size.
create function public.remote_order_terms_ok(p_terms jsonb)
returns boolean language sql stable set search_path = '' as $fn$
  select case when jsonb_typeof(p_terms) is distinct from 'object' or jsonb_typeof(p_terms -> 'lines') is distinct from 'array' then false
    else coalesce(p_terms ->> 'currency', '') ~ '^[A-Z]{3}$' and coalesce(length(p_terms ->> 'reference'), 0) <= 200
     and pg_input_is_valid(coalesce(p_terms ->> 'wanted_on', '2000-01-01'), 'date')
     and jsonb_array_length(p_terms -> 'lines') > 0
     and case coalesce(jsonb_typeof(p_terms -> 'delivery'), 'none') when 'none' then true
           when 'object' then not exists (select 1 from jsonb_each(p_terms -> 'delivery') d where jsonb_typeof(d.value) <> 'string' or length(d.value #>> '{}') > 500)
           else false end
     and (select count(distinct e ->> 'id') = count(*) and bool_and(coalesce(jsonb_typeof(e) = 'object'
             and pg_input_is_valid(coalesce(e ->> 'id', ''), 'uuid') and length(coalesce(e ->> 'description', '')) <= 500
             and coalesce(jsonb_typeof(e -> 'description'), 'string') = 'string' and coalesce(jsonb_typeof(e -> 'article_code'), 'string') = 'string'
             and coalesce(e ->> 'quantity', '') ~ '^[0-9]{1,9}([.][0-9]{1,9})?$' and (e ->> 'quantity') ~ '[1-9]'
             and coalesce(e ->> 'unit_price_cents', '') ~ '^[0-9]{1,12}$'
             and length(coalesce(e ->> 'article_code', '')) <= 200 and length(coalesce(e ->> 'buyer_code', '')) <= 200
             and (e -> 'unit' is null or length(coalesce(e #>> '{unit,code}', '')) between 1 and 20 and length(coalesce(e #>> '{unit,label}', '')) <= 100), false))
            from jsonb_array_elements(p_terms -> 'lines') e) end
$fn$;
revoke execute on function public.remote_order_terms_ok(jsonb) from public, anon, authenticated;

-- ── the hold ─────────────────────────────────────────────────────────────────
-- Refuses what would touch an order that is under way with another server, in the lock every message of its link takes too. A
-- command of this file opens it for its own transaction by naming the row in deskilo.remote_order.
create function public.remote_order_hold(p_workspace_id uuid, p_sales_order_id uuid, p_purchase_order_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where o.workspace_id = p_workspace_id and o.state in ('sending', 'received', 'withdrawing', 'open')
     and (o.sales_order_id = p_sales_order_id or o.purchase_order_id = p_purchase_order_id);
  if r.id is null or current_setting('deskilo.remote_order', true) = r.id::text then return; end if;
  perform 1 from public.remote_business_links l where l.link_id = r.link_id for update;
  select * into r from public.remote_orders o where o.id = r.id;
  if r.state in ('sending', 'received', 'withdrawing', 'open') then
    perform public.refuse('DKR19', jsonb_build_object('state', r.state), 'this order is under way with a business on another server');
  end if;
end;
$fn$;
revoke execute on function public.remote_order_hold(uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1436: 1 of 13 lines changes
-- Holds a linked order while a command changes one of its two documents; the row of an order with another server is held here too.
create or replace function public.interworkspace_hold(p_workspace_id uuid, p_sales_order_id uuid, p_purchase_order_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_row public.interworkspace_orders;
begin
  perform public.remote_order_hold(p_workspace_id, p_sales_order_id, p_purchase_order_id);
  select * into v_row from public.interworkspace_orders o where o.state in ('proposed', 'linked')
     and (o.workspace_id = p_workspace_id and o.sales_order_id = p_sales_order_id
          or o.buyer_workspace_id = p_workspace_id and o.purchase_order_id = p_purchase_order_id) limit 1;
  if v_row.id is null then return; end if;
  perform public.business_link_pair_lock(v_row.workspace_id, v_row.buyer_workspace_id);
  perform 1 from public.interworkspace_orders o where o.id = v_row.id for update;
end;
$fn$;
revoke execute on function public.interworkspace_hold(uuid, uuid, uuid) from public, anon, authenticated;

-- Refuses a second way for a purchase order that is with a supplier on another server, confirmed or not yet.
create function public.remote_order_no_other_way(p_purchase_order_id uuid)
returns void language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_state text := (select o.state from public.remote_orders o where o.purchase_order_id = p_purchase_order_id
                      and o.state in ('sending', 'received', 'confirmed', 'withdrawing'));
begin
  if v_state is not null then
    perform public.refuse('DKR19', jsonb_build_object('state', v_state), 'this order is under way with a business on another server');
  end if;
end;
$fn$;
revoke execute on function public.remote_order_no_other_way(uuid) from public, anon, authenticated;

select pg_temp.patch(f, array[[$a$  if v_order.state <> 'draft' then$a$,
$a$  perform public.remote_order_no_other_way(v_order.id);
  if v_order.state <> 'draft' then$a$]])
  from unnest(array['public.begin_purchase_order_send_v1(uuid,uuid,integer,uuid)', 'public.mark_purchase_order_sent_v1(uuid,uuid,integer,uuid)']) f;

-- Holds the documents where no command of theirs calls the hold: the draft of an order under way is not discarded, a confirmed one
-- is not changed while the link lives, and neither goes to a linked business on this server as well.
create function public.remote_order_kept()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if tg_table_name = 'customer_orders' then
    -- the row of the business is gone already when all of it is deleted
    if exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      perform public.remote_order_hold(old.workspace_id, old.id, null);
    end if;
    return old;
  elsif tg_table_name = 'customer_order_revisions' then
    if exists (select 1 from public.remote_orders o join public.remote_business_links l on l.link_id = o.link_id
                where o.sales_order_id = new.order_id and o.state = 'confirmed' and l.ended_at is null) then
      perform public.refuse('DKR22', '{"state": "confirmed"}', 'an order confirmed to a business on another server is not changed');
    end if;
    return new;
  end if;
  if new.purchase_order_id is not null then
    perform public.remote_order_no_other_way(new.purchase_order_id);
  end if;
  if exists (select 1 from public.remote_orders o where o.sales_order_id = new.sales_order_id and o.state in ('open', 'confirmed')) then
    perform public.refuse('DKR19', null, 'this order is under way with a business on another server');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.remote_order_kept() from public, anon, authenticated;
create trigger customer_orders_remote_kept before delete on public.customer_orders for each row execute function public.remote_order_kept();
create trigger customer_order_revisions_remote_kept before insert on public.customer_order_revisions for each row execute function public.remote_order_kept();
create trigger interworkspace_orders_remote_kept before insert on public.interworkspace_orders for each row execute function public.remote_order_kept();

-- Marks an order whose two sides a person has to compare; nothing else of it changes.
create function public.remote_order_check(p_id uuid, p_reason text)
returns void language sql security definer set search_path = '' as $fn$
  update public.remote_orders set state = 'check', reason = left(p_reason, 60), acted_at = now(), seen_at = null, seen_by = null
   where id = p_id and state <> 'check'
$fn$;
revoke execute on function public.remote_order_check(uuid, text) from public, anon, authenticated;

-- A confirmed order somebody cancels on one side: the other server is not told yet, so a person has to.
create function public.remote_order_cancelled()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.remote_order_check(o.id, 'cancelled_here') from public.remote_orders o
   where o.workspace_id = new.workspace_id and new.id in (o.purchase_order_id, o.sales_order_id) and o.state = 'confirmed';
  return null;
end;
$fn$;
revoke execute on function public.remote_order_cancelled() from public, anon, authenticated;
create trigger purchase_orders_remote_cancelled after update of state on public.purchase_orders
  for each row when (new.state = 'cancelled' and old.state <> 'cancelled') execute function public.remote_order_cancelled();
create trigger customer_orders_remote_cancelled after update of status on public.customer_orders
  for each row when (new.status = 'cancelled' and old.status <> 'cancelled') execute function public.remote_order_cancelled();

-- Whether a purchase order may become a draft again: the supplier's server has no order of it, which the command says by naming the row.
create function public.remote_order_comes_back(p_purchase_order_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select exists (select 1 from public.remote_orders o where o.purchase_order_id = p_purchase_order_id
                    and o.state in ('declined', 'withdrawn', 'check') and o.id::text = current_setting('deskilo.remote_order', true))
     and not exists (select 1 from public.remote_orders o where o.purchase_order_id = p_purchase_order_id
                        and o.state in ('sending', 'received', 'confirmed', 'withdrawing'))
$fn$;
revoke execute on function public.remote_order_comes_back(uuid) from public, anon, authenticated;

select pg_temp.patch('public.purchase_orders_guard()', array[[$a$       (old.state = 'draft' and new.state in ('sent', 'cancelled'))$a$,
$a$       (old.state = 'draft' and new.state in ('sent', 'cancelled'))
    or (old.state = 'sent' and new.state = 'draft' and public.remote_order_comes_back(old.id))$a$]]);

-- Makes the purchase order of a row a draft again, with the number it has, so that it can be changed or sent another way.
create function public.remote_order_reopen(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
begin
  perform set_config('deskilo.remote_order', p_id::text, true);
  update public.purchase_orders p set state = 'draft', sent_at = null, sent_via = null, revision = p.revision + 1
    from public.remote_orders o where o.id = p_id and p.id = o.purchase_order_id and p.state = 'sent'
     and not exists (select 1 from public.purchase_documents d where d.purchase_order_id = p.id);
  perform set_config('deskilo.remote_order', '', true);
end;
$fn$;
revoke execute on function public.remote_order_reopen(uuid) from public, anon, authenticated;

-- ── what a person reads ──────────────────────────────────────────────────────
-- A row as the app shows it.
create function public.remote_order_json(o public.remote_orders)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('id', o.id, 'link_id', o.link_id, 'order_ref', o.order_ref, 'side', o.side, 'state', o.state, 'reason', o.reason,
    'purchase_order_id', o.purchase_order_id, 'sales_order_id', o.sales_order_id, 'party_id', coalesce(l.supplier_id, l.member_id), 'name', l.peer_name, 'link_state', l.state,
    'fingerprint', o.fingerprint, 'terms', o.terms, 'lines', case o.side when 'seller' then o.lines end, 'answer', o.answer,
    'sent_at', o.created_datetime, 'acted_by', o.acted_by, 'acted_at', o.acted_at, 'seen_at', o.seen_at))
    from public.remote_business_links l where l.link_id = o.link_id
$fn$;
revoke execute on function public.remote_order_json(public.remote_orders) from public, anon, authenticated;

-- The orders with businesses on other servers a person may read, the last first: those of one purchase or sales order, or the
-- last hundred, and before all others those that wait for somebody here, so that an old one is not lost behind newer ones.
create function public.remote_orders_v1(p_workspace_id uuid, p_document_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_buys boolean := public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, 'managePurchases');
  v_sells boolean := public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, 'issueInvoices');
begin
  if public.mcp_is_delegated() or (v_buys or v_sells) is not true then
    raise exception 'not allowed to read the orders with other servers' using errcode = 'DKN01';
  end if;
  return coalesce((select jsonb_agg(public.remote_order_json(o) order by o.created_datetime desc, o.id)
    from (select r.* from public.remote_orders r where r.workspace_id = p_workspace_id and (r.side = 'buyer' and v_buys or r.side = 'seller' and v_sells)
             and (p_document_id is null or p_document_id in (r.purchase_order_id, r.sales_order_id))
           order by (r.state = 'open' or r.state = 'check' and r.seen_at is null) desc, r.created_datetime desc, r.id limit 100) o), '[]');
end;
$fn$;
revoke execute on function public.remote_orders_v1(uuid, uuid) from public, anon;
grant execute on function public.remote_orders_v1(uuid, uuid) to authenticated;

-- Since when each order of a link waits for a person here: one to answer, or one to look at that nobody has looked at.
create function public.remote_orders_waiting(p_link_id uuid)
returns setof timestamptz language sql stable security definer set search_path = '' as $fn$
  select case o.state when 'open' then o.created_datetime else o.acted_at end from public.remote_orders o
   where o.link_id = p_link_id and (o.state = 'open' or o.state = 'check' and o.seen_at is null)
$fn$;
revoke execute on function public.remote_orders_waiting(uuid) from public, anon, authenticated;

select pg_temp.patch('public.my_waiting_v1()', array[
  ['l.workspace_id = me.workspace_id and l.ended_at is null', 'l.workspace_id = me.workspace_id and (l.ended_at is null or exists (select 1 from public.remote_orders_waiting(l.link_id)))'],
  ['(values (l.attention is not null, l.attention_at)', '(values (l.attention is not null and l.ended_at is null, l.attention_at)'],
  ['(h.link_id is not null and public.is_admin_of(l.workspace_id), null)) w(waits, since)', '(h.link_id is not null and l.ended_at is null and public.is_admin_of(l.workspace_id), null)
                                 union all select true, r from public.remote_orders_waiting(l.link_id) r) w(waits, since)']]);

-- ── the buyer's side ─────────────────────────────────────────────────────────
-- Finds the order a person acts on, with its link and then its row held, or refuses.
create function public.remote_order_mine(p_document_id uuid)
returns public.remote_orders language plpgsql security definer set search_path = '' as $fn$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where p_document_id in (o.purchase_order_id, o.sales_order_id)
   order by o.state in ('sending', 'received', 'confirmed', 'withdrawing', 'open') desc, o.created_datetime desc, o.id limit 1;
  if r.id is null or not public.is_member_of(r.workspace_id) then
    raise exception 'unknown order with a business on another server' using errcode = 'DKU04';
  end if;
  perform 1 from public.remote_business_links l where l.link_id = r.link_id for update;
  select * into r from public.remote_orders o where o.id = r.id for update;
  return r;
end;
$fn$;
revoke execute on function public.remote_order_mine(uuid) from public, anon, authenticated;

-- Sends a draft purchase order to its supplier's business on another server: the order, its row and its message in one step. The
-- same request answers with what it did the first time.
create function public.remote_order_send_v1(p_purchase_order_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_order public.purchase_orders;
  l public.remote_business_links;
  r public.remote_orders;
  v_me uuid;
  v_theirs text;
  v_count integer;
begin
  select * into v_order from public.purchase_orders o where o.id = p_purchase_order_id;
  if v_order.id is null or not public.is_member_of(v_order.workspace_id) then
    raise exception 'unknown purchase order' using errcode = 'DKU04';
  end if;
  v_me := public.purchase_order_actor(v_order.workspace_id);
  perform public.interworkspace_writer(v_order.workspace_id);
  perform public.require_feature(v_order.workspace_id, 'businessesOnOtherServers');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKU07';
  end if;
  select * into l from public.remote_business_links k where k.workspace_id = v_order.workspace_id and k.supplier_id = v_order.supplier_id
   order by k.ended_at is null desc, k.created_datetime desc limit 1 for update;
  select * into v_order from public.purchase_orders o where o.id = v_order.id for update;
  select * into r from public.remote_orders o where o.workspace_id = v_order.workspace_id and o.request_id = p_request_id;
  if r.purchase_order_id = v_order.id then
    return public.remote_order_json(r) || '{"replayed": true}';
  elsif r.id is not null then
    raise exception 'this request id was used for another order' using errcode = 'DKU07';
  end if;
  perform public.remote_order_no_other_way(v_order.id);
  if v_order.state <> 'draft' then
    perform public.refuse('DKR22', jsonb_build_object('state', v_order.state), 'only a draft purchase order is sent');
  elsif exists (select 1 from public.purchase_order_sends s where s.order_id = v_order.id and s.state in ('pending', 'unconfirmed')) then
    perform public.refuse('DKR19', '{"state": "email"}', 'an e-mail of this order may be on its way');
  elsif l.state is distinct from 'active' then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'the supplier has no active connection');
  elsif public.business_environment(l.workspace_id) is distinct from l.peer_environment then
    perform public.refuse('DKR09', null, 'a live business and a test business exchange nothing');
  end if;
  -- what the supplier's server said of its currency counts until the two make new keys
  select o.answer ->> 'currency' into v_theirs from public.remote_orders o
   where o.link_id = l.link_id and o.generation = l.generation and o.answer ->> 'currency' is not null order by o.created_datetime desc, o.id limit 1;
  if v_theirs <> v_order.currency then
    perform public.refuse('DKR17', jsonb_build_object('currency', v_theirs), 'the supplier takes orders in another currency');
  end if;
  select count(*) into v_count from public.purchase_order_lines x where x.order_id = v_order.id;
  if v_count not between 1 and public.remote_order_max_lines() then
    perform public.refuse('DKR18', jsonb_build_object('problem', 'lines', 'max', public.remote_order_max_lines()), 'an order between two servers has one to a hundred lines');
  end if;
  update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'linked', revision = revision + 1
   where id = v_order.id returning * into v_order;
  insert into public.remote_orders (workspace_id, link_id, generation, side, purchase_order_id, state, terms, request_id, acted_by)
  values (l.workspace_id, l.link_id, l.generation, 'buyer', v_order.id, 'sending', public.remote_order_terms(v_order), p_request_id, v_me) returning * into r;
  -- the text round the terms has room in the last two thousand bytes
  if octet_length(r.terms::text) > 262144 - 2000 then
    perform public.refuse('DKR18', '{"problem": "bytes"}', 'the order is too large for one message');
  end if;
  update public.remote_orders o set fingerprint = public.remote_order_fingerprint(r.terms), place_event_id = public.business_outbox_put(l.link_id, 'order.place',
           jsonb_build_object('order_ref', r.order_ref, 'fingerprint', public.remote_order_fingerprint(r.terms), 'terms', r.terms))
   where o.id = r.id returning * into r;
  update public.remote_orders o set seen_at = now(), seen_by = v_me where o.purchase_order_id = v_order.id and o.state = 'check' and o.seen_at is null;
  perform public.business_outbox_tick();
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$fn$;
revoke execute on function public.remote_order_send_v1(uuid, uuid) from public, anon;
grant execute on function public.remote_order_send_v1(uuid, uuid) to authenticated;

-- Takes an order back that nobody confirmed yet. One whose message never left is back at once; else the supplier's server decides
-- whether its confirmation came first, and both sides read what it decided.
create function public.remote_order_withdraw_v1(p_purchase_order_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  r public.remote_orders := public.remote_order_mine(p_purchase_order_id);
  v_me uuid := public.purchase_order_actor(r.workspace_id);
begin
  if r.state in ('withdrawing', 'withdrawn') then
    return public.remote_order_json(r) || '{"replayed": true}';
  elsif r.state not in ('sending', 'received') then
    perform public.refuse('DKR22', jsonb_build_object('state', r.state), 'this order cannot be taken back any more');
  end if;
  update public.business_outbox set state = 'cancelled', settled_at = now()
   where event_id = r.place_event_id and state = 'pending' and attempts = 0;
  if found then
    update public.remote_orders set state = 'withdrawn', acted_by = v_me, acted_at = now() where id = r.id returning * into r;
    perform public.remote_order_reopen(r.id);
  else
    update public.remote_orders set state = 'withdrawing', acted_by = v_me, acted_at = now() where id = r.id returning * into r;
    perform public.business_outbox_put(r.link_id, 'order.withdraw', jsonb_build_object('order_ref', r.order_ref));
    perform public.business_outbox_tick();
  end if;
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$fn$;
revoke execute on function public.remote_order_withdraw_v1(uuid) from public, anon;
grant execute on function public.remote_order_withdraw_v1(uuid) to authenticated;

-- Applies the supplier's answer to the buyer's row when it fits: the terms as sent, and a state it can follow. It also proves that
-- the order was received. Any other answer changes nothing and is shown to a person.
create function public.remote_order_answer(p_id uuid, p_state text, p_fingerprint text, p_content jsonb)
returns text language plpgsql security definer set search_path = '' as $fn$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where o.id = p_id for update;
  if r.id is null then
    return 'unknown_order';
  elsif r.fingerprint = p_fingerprint and r.state = p_state then
    return 'applied';
  elsif r.fingerprint is distinct from p_fingerprint or r.state not in ('sending', 'received', 'withdrawing') then
    perform public.remote_order_check(r.id, case when r.fingerprint is distinct from p_fingerprint then 'terms_differ' else 'answer_does_not_fit' end);
    return 'order_differs';
  end if;
  update public.remote_orders o set state = p_state, acted_by = null, acted_at = now(), answer = coalesce(o.answer, '{}') || case p_state
      when 'declined' then jsonb_build_object('reason', left(coalesce(p_content ->> 'reason', ''), 300))
      -- only what this server knows how to show is kept of another server's words
      else jsonb_build_object('lines', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', left(e ->> 'id', 40), 'choice', left(e ->> 'choice', 20),
             'name', left(e ->> 'name', 300), 'variant', left(e ->> 'variant', 300), 'code', left(e ->> 'code', 200)))) from jsonb_path_query(p_content, 'lax $.lines[0 to 99]') e), '[]')) end
   where o.id = r.id;
  if p_state = 'declined' then
    perform public.remote_order_reopen(r.id);
  end if;
  return 'applied';
end;
$fn$;
revoke execute on function public.remote_order_answer(uuid, text, text, jsonb) from public, anon, authenticated;

-- ── the supplier's side ──────────────────────────────────────────────────────
-- The code by which a line of another server is looked for: the supplier's own, else the buyer's when the supplier keeps it for
-- this customer. A buyer's code that happens to be a code of the supplier's own tells nothing.
create function public.remote_order_line_code(p_workspace_id uuid, p_customer uuid, p_line jsonb)
returns text language sql stable security definer set search_path = '' as $fn$
  select coalesce(p_line ->> 'article_code', (select p_line ->> 'buyer_code' where p_line -> 'several_codes' is null
     and exists (select 1 from public.customer_item_codes c where c.workspace_id = p_workspace_id and c.customer_id = p_customer and c.active and c.code = btrim(p_line ->> 'buyer_code'))
     and not exists (select 1 from public.item_codes c where c.workspace_id = p_workspace_id and c.code = btrim(p_line ->> 'buyer_code'))))
$fn$;
revoke execute on function public.remote_order_line_code(uuid, uuid, jsonb) from public, anon, authenticated;

-- Whether a unit another server names can be used here for an item: it is one of this business, and goods are counted in it.
create function public.remote_order_unit_known(p_workspace_id uuid, p_item uuid, p_unit text)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select btrim(coalesce(p_unit, '')) = '' or public.unit_is_pickable(p_workspace_id, p_unit, p_item)
     and (not exists (select 1 from public.services s where s.id = p_item and s.stockable) or exists (select 1 from public.stock_unit_factor(p_item, btrim(p_unit))))
$fn$;
revoke execute on function public.remote_order_unit_known(uuid, uuid, text) from public, anon, authenticated;

-- A line of the terms as the maker of drafts reads it: by the code it is looked for here, and a known unit under its name here.
create function public.remote_order_line_here(p_workspace_id uuid, p_customer uuid, p_line jsonb)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_strip_nulls((p_line - 'article_code' - 'unit') || jsonb_build_object('article_code', public.remote_order_line_code(p_workspace_id, p_customer, p_line),
    'unit', case when p_line #>> '{unit,code}' is not null then jsonb_build_object('code', p_line #>> '{unit,code}', 'label', left(coalesce(
      (select nullif(btrim(w.label), '') from public.workspace_units w where w.workspace_id = p_workspace_id and w.code = btrim(p_line #>> '{unit,code}')),
      nullif(btrim(p_line #>> '{unit,label}'), ''), p_line #>> '{unit,code}'), 20)) end))
$fn$;
revoke execute on function public.remote_order_line_here(uuid, uuid, jsonb) from public, anon, authenticated;

-- What a line of the terms is here: the item and variant it names, and why it cannot be told exactly.
create function public.remote_order_line_found(p_workspace_id uuid, p_customer uuid, p_line jsonb)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('id', p_line ->> 'id', 'item_id', f.item_id, 'variant_id', f.variant_id,
      'why', to_jsonb(array_remove(array[
        case when s.id is null then case when p_line -> 'several_codes' is not null
               or (select count(distinct (c.item_id, c.variant_id)) from public.customer_item_codes c
                    where c.workspace_id = p_workspace_id and c.customer_id = p_customer and c.active and c.code = btrim(k.code)) > 1 then 'several_items' else 'no_item' end
             when f.variant_id is null and public.item_has_variants(s.id) then 'variant_missing' end,
        case when not public.remote_order_unit_known(p_workspace_id, f.item_id, p_line #>> '{unit,code}') then 'unit_unknown' end], null))))
    from (select public.remote_order_line_code(p_workspace_id, p_customer, p_line) as code) k
    left join lateral public.interworkspace_seller_item(p_workspace_id, p_customer, k.code) f on true
    left join public.services s on s.id = f.item_id and s.active
$fn$;
revoke execute on function public.remote_order_line_found(uuid, uuid, jsonb) from public, anon, authenticated;

-- Takes the charges the business adds by itself out of the draft of an order under way: only the terms as sent are confirmed.
create function public.remote_order_draft_plain(p_sales_order_id uuid)
returns public.customer_order_revisions language plpgsql security definer set search_path = '' as $fn$
declare
  v_rev public.customer_order_revisions;
begin
  select * into v_rev from public.customer_order_revisions r where r.order_id = p_sales_order_id and r.status = 'draft' for update;
  if jsonb_path_exists(v_rev.lines, '$[*] ? (@.charge.auto == true)') then
    update public.customer_order_revisions r set lines = (select coalesce(jsonb_agg(e order by i), '[]') from jsonb_array_elements(v_rev.lines) with ordinality x(e, i)
                                                           where (e #>> '{charge,auto}')::boolean is not true)
     where r.id = v_rev.id returning * into v_rev;
  end if;
  return v_rev;
end;
$fn$;
revoke execute on function public.remote_order_draft_plain(uuid) from public, anon, authenticated;

-- Takes order.place: makes one draft from the terms alone and marks what a person has to choose. The same order again finds the
-- first draft; the same order with other terms changes nothing and is shown to a person.
create function public.remote_order_placed(l public.remote_business_links, p_ref uuid, p_body jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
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
$fn$;
revoke execute on function public.remote_order_placed(public.remote_business_links, uuid, jsonb) from public, anon, authenticated;

-- What the confirmation of an order says: its terms by their fingerprint, and each choice in words.
create function public.remote_order_confirmation(o public.remote_orders)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_build_object('order_ref', o.order_ref, 'fingerprint', o.fingerprint, 'lines', coalesce((
    select jsonb_agg((e -> 'choice') - 'by' - 'at' || jsonb_build_object('id', e -> 'id') order by i)
      from jsonb_array_elements(o.lines) with ordinality x(e, i) where e ? 'choice'), '[]'))
$fn$;
revoke execute on function public.remote_order_confirmation(public.remote_orders) from public, anon, authenticated;

-- Discards the draft of an order that was declined or taken back. The row keeps the terms.
create function public.remote_order_draft_goes(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
begin
  perform set_config('deskilo.remote_order', p_id::text, true);
  perform public.discard_customer_order_draft_core(o.workspace_id, o.acted_by, o.sales_order_id) from public.remote_orders o where o.id = p_id and o.sales_order_id is not null;
  perform set_config('deskilo.remote_order', '', true);
end;
$fn$;
revoke execute on function public.remote_order_draft_goes(uuid) from public, anon, authenticated;

-- Takes order.withdraw, in the same lock as a confirmation: the first of the two decides, and the answer says which it was.
create function public.remote_order_withdrawn(l public.remote_business_links, p_ref uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where o.workspace_id = l.workspace_id and o.link_id = l.link_id and o.order_ref = p_ref for update;
  if r.id is null then
    -- remembered, so that the order itself makes no draft when it comes later
    insert into public.remote_orders (workspace_id, link_id, order_ref, generation, side, state) values (l.workspace_id, l.link_id, p_ref, l.generation, 'seller', 'withdrawn');
  elsif r.state = 'open' then
    update public.remote_orders set state = 'withdrawn', acted_by = null, acted_at = now() where id = r.id;
    perform public.remote_order_draft_goes(r.id);
  elsif r.state in ('confirmed', 'declined') then
    return jsonb_build_object('outcome', r.state || '_already', 'answer', case r.state when 'confirmed' then public.remote_order_confirmation(r)
      else jsonb_build_object('fingerprint', r.fingerprint, 'reason', r.answer ->> 'reason') end);
  elsif r.state = 'check' then
    return '{"outcome": "order_differs"}';
  end if;
  return '{"outcome": "applied"}';
end;
$fn$;
revoke execute on function public.remote_order_withdrawn(public.remote_business_links, uuid) from public, anon, authenticated;

-- Takes one message about an order, for the side it is meant for.
create function public.remote_order_taken(l public.remote_business_links, p_body jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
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
$fn$;
revoke execute on function public.remote_order_taken(public.remote_business_links, jsonb) from public, anon, authenticated;

select pg_temp.patch('public.remote_link_told(uuid,jsonb)', array[[$a$  elsif v_kind not in ('link.agreed', 'link.paused', 'link.resumed') then$a$,
$a$  elsif v_kind like 'order.%' and l.state = 'active' then
    return public.remote_order_taken(l, p_body);
  elsif v_kind not in ('link.agreed', 'link.paused', 'link.resumed') then$a$]]);

-- ── the other server's answers ───────────────────────────────────────────────
-- Books what the other server answered to a message about an order, on its row and in the outgoing list. False when nothing was
-- decided: then the message goes again, or the end of the link is taken as for every message.
create function public.remote_order_settled(o public.business_outbox, p_outcome text, p_answer jsonb)
returns boolean language plpgsql security definer set search_path = '' as $fn$
declare
  r public.remote_orders;
  v_taken boolean := p_outcome in ('applied', 'duplicate', 'confirmed_already', 'declined_already');
begin
  if not v_taken and p_outcome not in ('malformed', 'unknown_method', 'other_business', 'bad_digest', 'event_conflict', 'unknown_kind', 'environment_differs', 'wrong_side',
      'not_available', 'currency_differs', 'too_many_lines', 'order_refused', 'terms_differ', 'unknown_order', 'order_differs') then
    return false;
  end if;
  update public.business_outbox set state = case when v_taken then 'delivered' else 'refused' end, outcome = p_outcome, settled_at = now(), lease_token = null, lease_until = null
   where event_id = o.event_id;
  update public.remote_business_links set attention = nullif(attention, 'undelivered') where link_id = o.link_id and v_taken;
  select * into r from public.remote_orders x where x.workspace_id = o.workspace_id and x.link_id = o.link_id and x.order_ref = (o.body::jsonb ->> 'order_ref')::uuid for update;
  if o.kind = 'order.place' then
    if p_answer ->> 'currency' ~ '^[A-Z]{3}$' then
      update public.remote_orders x set answer = coalesce(x.answer, '{}') || jsonb_build_object('currency', p_answer ->> 'currency') where x.id = r.id;
    end if;
    if v_taken then
      update public.remote_orders set state = 'received', acted_at = now() where id = r.id and state = 'sending';
    elsif p_outcome in ('terms_differ', 'event_conflict') then
      -- the other server has an order under this name: what it holds is not known here
      perform public.remote_order_check(r.id, p_outcome);
    elsif r.state = 'withdrawing' then
      -- there is nothing to take back
      update public.business_outbox x set state = 'cancelled', settled_at = now() where x.link_id = o.link_id and x.kind = 'order.withdraw' and x.state = 'pending'
         and x.body::jsonb ->> 'order_ref' = r.order_ref::text;
      update public.remote_orders set state = 'withdrawn', acted_at = now() where id = r.id;
      perform public.remote_order_reopen(r.id);
    elsif r.state = 'sending' then
      perform public.remote_order_check(r.id, p_outcome);
      perform public.remote_order_reopen(r.id);
    end if;
  elsif p_outcome in ('confirmed_already', 'declined_already') then
    perform public.remote_order_answer(r.id, split_part(p_outcome, '_', 1), p_answer ->> 'fingerprint', p_answer);
  elsif o.kind = 'order.withdraw' and v_taken then
    if r.state = 'withdrawing' then
      update public.remote_orders set state = 'withdrawn', acted_at = now() where id = r.id;
      perform public.remote_order_reopen(r.id);
    elsif r.state <> 'withdrawn' then
      perform public.remote_order_check(r.id, 'answer_does_not_fit');
    end if;
  elsif not v_taken then
    perform public.remote_order_check(r.id, p_outcome);
  end if;
  return true;
end;
$fn$;
revoke execute on function public.remote_order_settled(public.business_outbox, text, jsonb) from public, anon, authenticated;

select pg_temp.patch('public.business_outbox_settle(uuid,uuid,jsonb)', array[[$a$  if v_outcome in ('applied', 'duplicate', 'superseded') then
    update public.business_outbox set state = 'delivered'$a$, $a$  if o.kind like 'order.%' and public.remote_order_settled(o, v_outcome, v_answer) then
    null;
  elsif v_outcome in ('applied', 'duplicate', 'superseded') then
    update public.business_outbox set state = 'delivered'$a$]]);

-- A pause and its end do not wait behind the orders the pause holds back: the other server would never hear that it is over.
select pg_temp.patch('public.business_outbox_take(integer,uuid)', array[[$a$(e.kind <> 'link.claim' and e.sequence < b.sequence)$a$,
$a$(e.kind <> 'link.claim' and e.sequence < b.sequence and not (b.kind like 'link.%' and e.kind like 'order.%'))$a$]]);

-- When a connection ends, a person looks at the orders nobody answered. One whose message never left is a draft again.
create function public.remote_orders_link_ended()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  r public.remote_orders;
begin
  for r in select * from public.remote_orders o where o.link_id = new.link_id and o.state in ('sending', 'received', 'withdrawing', 'open') order by o.id for update loop
    perform public.remote_order_check(r.id, 'link_ended');
    if exists (select 1 from public.business_outbox b where b.event_id = r.place_event_id and b.attempts = 0) then
      perform public.remote_order_reopen(r.id);
    end if;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.remote_orders_link_ended() from public, anon, authenticated;
create trigger remote_orders_link_ended after update of ended_at on public.remote_business_links
  for each row when (new.ended_at is not null and old.ended_at is null) execute function public.remote_orders_link_ended();

-- ── the supplier answers ─────────────────────────────────────────────────────
-- Holds the open order a person answers, checks the right to write sales orders, and refuses one that was answered.
create function public.remote_order_to_answer(p_sales_order_id uuid)
returns public.remote_orders language plpgsql security definer set search_path = '' as $fn$
declare
  r public.remote_orders := public.remote_order_mine(p_sales_order_id);
begin
  perform public.customer_order_actor(r.workspace_id);
  if r.side <> 'seller' or r.state <> 'open' then
    perform public.refuse('DKR22', jsonb_build_object('state', r.state), 'this order was answered or taken back');
  end if;
  return r;
end;
$fn$;
revoke execute on function public.remote_order_to_answer(uuid) from public, anon, authenticated;

-- A person says what a line is that cannot be told: an item, with its variant where it has some, or 'as_written' for no item.
create function public.remote_order_line_choose_v1(p_sales_order_id uuid, p_line_id text, p_choice text, p_item_id uuid default null, p_variant_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  r public.remote_orders := public.remote_order_to_answer(p_sales_order_id);
  v_me uuid := (public.customer_order_actor(r.workspace_id)).id;
  v_sale public.customer_orders;
  v_rev public.customer_order_revisions;
  v_customer uuid := (select l.member_id from public.remote_business_links l where l.link_id = r.link_id);
  v_line jsonb;
  v_item public.services;
  v_problem text;
begin
  select * into v_item from public.services s where s.workspace_id = r.workspace_id and s.id = p_item_id and s.active;
  select e into v_line from jsonb_array_elements(r.terms -> 'lines') e where e ->> 'id' = p_line_id;
  v_problem := case when p_choice is null or p_choice not in ('item', 'as_written') then 'choice'
    when not exists (select 1 from jsonb_array_elements(r.lines) e where e ->> 'id' = p_line_id and jsonb_array_length(e -> 'why') > 0) then 'line'
    when p_choice = 'as_written' then case when p_item_id is not null or p_variant_id is not null then 'choice' end
    when v_item.id is null then 'item'
    when p_variant_id is null and public.item_has_variants(v_item.id) then 'variant_missing'
    when p_variant_id is not null and not exists (select 1 from public.item_variants x where x.id = p_variant_id and x.item_id = v_item.id and x.active) then 'variant' end;
  if v_problem is not null then
    perform public.refuse('DKR23', jsonb_build_object('problem', v_problem), 'this cannot be chosen for the line');
  end if;
  v_line := public.interworkspace_sales_line(r.workspace_id, v_customer, public.remote_order_line_here(r.workspace_id, v_customer, v_line))
            - '{item_id,variant_id,service_id,vat_rate_id,supply}'::text[]
    || jsonb_strip_nulls(jsonb_build_object('supply', case when v_item.stockable then 'goods' else coalesce(v_item.supply_class, 'general') end,
         case when v_item.stockable then 'item_id' else 'service_id' end, v_item.id, 'variant_id', p_variant_id,
         'vat_rate_id', (select v.id from public.vat_rates v where v.id = v_item.vat_rate_id and v.active)));
  v_rev := public.remote_order_draft_plain(p_sales_order_id);
  if not exists (select 1 from jsonb_array_elements(v_rev.lines) e where e ->> 'line_id' = p_line_id) then
    perform public.refuse('DKR21', '{"problem": "draft"}', 'the draft has not the lines of the order any more');
  end if;
  select * into v_sale from public.customer_orders o where o.id = p_sales_order_id for update;
  perform public.save_customer_order_draft_core(r.workspace_id, v_me, v_sale.id, v_rev.draft_version, v_sale.subject_member_id, v_rev.ordered_on, v_rev.requested_on,
    v_rev.buyer_reference, v_rev.notes, (select jsonb_agg(case when e ->> 'line_id' = p_line_id then (e - '{item_id,variant_id,service_id,vat_rate_id,supply}'::text[]) || v_line else e end order by i)
                                           from jsonb_array_elements(v_rev.lines) with ordinality x(e, i)), null, null, null);
  perform public.remote_order_draft_plain(p_sales_order_id);
  update public.remote_orders o set lines = (select jsonb_agg(case when e ->> 'id' <> p_line_id then e else (e - 'item_id' - 'variant_id')
        || jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', p_variant_id, 'choice', jsonb_build_object('choice', p_choice, 'name', v_item.name,
             'variant', public.stock_variant_label(p_variant_id), 'code', public.interworkspace_seller_code(r.workspace_id, v_item.id, p_variant_id), 'by', v_me, 'at', now()))) end order by i)
      from jsonb_array_elements(o.lines) with ordinality x(e, i)) where o.id = r.id returning * into r;
  return public.remote_order_json(r);
end;
$fn$;
revoke execute on function public.remote_order_line_choose_v1(uuid, text, text, uuid, uuid) from public, anon;
grant execute on function public.remote_order_line_choose_v1(uuid, text, text, uuid, uuid) to authenticated;

-- Whether the draft still says the terms as sent: the same lines with their text, quantity, unit and price, of the item each was
-- found or chosen to be, for the same customer and without a discount. The tax rate, the address and the notes are the supplier's.
create function public.remote_order_draft_same(o public.remote_orders, p_rev public.customer_order_revisions)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select coalesce((select s.subject_member_id = l.member_id from public.customer_orders s join public.remote_business_links l on l.link_id = o.link_id where s.id = o.sales_order_id), false)
     and coalesce((p_rev.header ->> 'discount_percent')::numeric, 0) = 0
     and jsonb_array_length(p_rev.lines) = jsonb_array_length(o.terms -> 'lines')
     and not exists (select 1 from jsonb_array_elements(o.terms -> 'lines') t
       left join jsonb_array_elements(p_rev.lines) d on d ->> 'line_id' = t ->> 'id'
       left join jsonb_array_elements(o.lines) f on f ->> 'id' = t ->> 'id'
      where ((d ->> 'quantity')::numeric = (t ->> 'quantity')::numeric and (d ->> 'unit_price')::numeric = (t ->> 'unit_price_cents')::numeric / 100
             and coalesce(d ->> 'basis', 'net') = 'net' and coalesce((d ->> 'base_quantity')::numeric, 1) = 1 and coalesce((d ->> 'discount_percent')::numeric, 0) = 0
             -- a unit the terms do not name, or one that cannot be used here, is the supplier's to say in the draft
             and btrim(d ->> 'description') in (btrim(left(t ->> 'description', 300)), btrim(left(public.interworkspace_line_text(public.remote_order_line_here(o.workspace_id, null, t), false), 300)))
             and (d #>> '{unit,code}' is not distinct from t #>> '{unit,code}'
                  or t -> 'unit' is null or not public.remote_order_unit_known(o.workspace_id, (f ->> 'item_id')::uuid, t #>> '{unit,code}'))
             and coalesce(d ->> 'item_id', d ->> 'service_id') is not distinct from f ->> 'item_id'
             and nullif(d ->> 'variant_id', '') is not distinct from f ->> 'variant_id') is not true)
$fn$;
revoke execute on function public.remote_order_draft_same(public.remote_orders, public.customer_order_revisions) from public, anon, authenticated;

-- Confirms the order as it was sent, named by the fingerprint of the terms the person read, and tells the buyer what was chosen.
create function public.remote_order_confirm_v1(p_sales_order_id uuid, p_fingerprint text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  r public.remote_orders := public.remote_order_mine(p_sales_order_id);
  v_me uuid := (public.customer_order_actor(r.workspace_id)).id;
  v_rev public.customer_order_revisions;
  v_open jsonb;
begin
  if r.side = 'seller' and r.state = 'confirmed' and r.fingerprint = p_fingerprint then
    return public.remote_order_json(r) || '{"replayed": true}';
  end if;
  r := public.remote_order_to_answer(p_sales_order_id);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKU07';
  elsif r.fingerprint is distinct from p_fingerprint then
    perform public.refuse('DKR21', '{"problem": "fingerprint"}', 'these are not the terms of the order');
  end if;
  select jsonb_agg(e ->> 'id' order by i) into v_open from jsonb_array_elements(r.lines) with ordinality x(e, i) where jsonb_array_length(e -> 'why') > 0 and not e ? 'choice';
  if v_open is not null then
    perform public.refuse('DKR20', jsonb_build_object('lines', v_open), 'a line of the order cannot be told exactly: choose first');
  end if;
  v_rev := public.remote_order_draft_plain(p_sales_order_id);
  if not public.remote_order_draft_same(r, v_rev) then
    perform public.refuse('DKR21', '{"problem": "draft"}', 'the draft says something else than the order as it was sent');
  end if;
  perform set_config('deskilo.remote_order', r.id::text, true);
  perform public.confirm_customer_order_v1(r.workspace_id, p_sales_order_id, v_rev.revision, v_rev.draft_version);
  perform set_config('deskilo.remote_order', '', true);
  update public.remote_orders set state = 'confirmed', request_id = p_request_id, acted_by = v_me, acted_at = now() where id = r.id returning * into r;
  perform public.business_outbox_put(r.link_id, 'order.confirmed', public.remote_order_confirmation(r));
  perform public.business_outbox_tick();
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$fn$;
revoke execute on function public.remote_order_confirm_v1(uuid, text, uuid) from public, anon;
grant execute on function public.remote_order_confirm_v1(uuid, text, uuid) to authenticated;

-- Declines an order with a reason the buyer reads. The draft goes; the row keeps what was asked.
create function public.remote_order_decline_v1(p_sales_order_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  r public.remote_orders;
  v_me uuid;
begin
  -- the draft of a declined order is gone, so a repeat is found by its request
  select * into r from public.remote_orders o where o.request_id = p_request_id and o.side = 'seller' and o.state = 'declined' and public.is_member_of(o.workspace_id);
  if r.id is not null then
    perform public.customer_order_actor(r.workspace_id);
    return public.remote_order_json(r) || '{"replayed": true}';
  end if;
  r := public.remote_order_to_answer(p_sales_order_id);
  v_me := (public.customer_order_actor(r.workspace_id)).id;
  if p_request_id is null or length(btrim(coalesce(p_reason, ''))) not between 1 and 300 then
    raise exception 'an order is declined with a request id and a reason' using errcode = 'DKU07';
  end if;
  update public.remote_orders set state = 'declined', answer = jsonb_build_object('reason', btrim(p_reason)), request_id = p_request_id, acted_by = v_me, acted_at = now()
   where id = r.id;
  perform public.remote_order_draft_goes(r.id);
  select * into r from public.remote_orders o where o.id = r.id;
  perform public.business_outbox_put(r.link_id, 'order.declined', jsonb_build_object('order_ref', r.order_ref, 'fingerprint', r.fingerprint, 'reason', btrim(p_reason)));
  perform public.business_outbox_tick();
  return public.remote_order_json(r) || '{"replayed": false}';
end;
$fn$;
revoke execute on function public.remote_order_decline_v1(uuid, text, uuid) from public, anon;
grant execute on function public.remote_order_decline_v1(uuid, text, uuid) to authenticated;

-- A person has looked at an order that reads "please check": it waits no longer.
create function public.remote_order_seen_v1(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  r public.remote_orders;
  v_me uuid;
begin
  select * into r from public.remote_orders o where o.id = p_id for update;
  if r.id is null or not public.is_member_of(r.workspace_id) then
    raise exception 'unknown order with a business on another server' using errcode = 'DKU04';
  end if;
  v_me := case r.side when 'buyer' then public.purchase_order_actor(r.workspace_id) else (public.customer_order_actor(r.workspace_id)).id end;
  update public.remote_orders set seen_at = now(), seen_by = v_me where id = r.id and state = 'check' and seen_at is null;
  select * into r from public.remote_orders o where o.id = p_id;
  return public.remote_order_json(r);
end;
$fn$;
revoke execute on function public.remote_order_seen_v1(uuid) from public, anon;
grant execute on function public.remote_order_seen_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1493);
