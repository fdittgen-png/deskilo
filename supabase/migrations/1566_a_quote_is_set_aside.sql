-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function for apps, set_aside_customer_quote_v1; one new key in the answer of a quote)
--
-- An accepted quote that comes to nothing is set aside, with a reason.
--   * Until now an accepted quote went on in one of two ways only: it became an order or an invoice. A quote whose order was cancelled
--     stayed accepted for good and went on offering both.
--   * Set aside, its status is 'cancelled', the state of a quote the business took back: every reader that asks for an accepted quote
--     (order, invoice, deposit, delivery, service) refuses it already, and an app installed before shows it as cancelled and offers
--     nothing. What the customer answered stays in customer_quote_decisions; the new columns say when it was set aside, why and by whom.
--   * It is refused (DKQ26, the detail names what stands in the way) while an order, an invoice, a deposit, a delivery, a service or the
--     order of a linked business made from it stands. The unfinished draft of an invoice is refused as well, unless the caller says that
--     it goes too: nothing else removes such a draft.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- audience: all row readers (whoever reads a quote reads that it was set aside, when, why and by whom)
alter table public.customer_quotes
  add column set_aside_at timestamptz,
  add column set_aside_reason text,
  add column set_aside_by_member_id uuid,
  add constraint customer_quotes_set_aside check (
    (set_aside_at is null) = (set_aside_reason is null) and (set_aside_at is null or status = 'cancelled')),
  add constraint customer_quotes_set_aside_reason check (char_length(set_aside_reason) between 1 and 500);
comment on column public.customer_quotes.set_aside_at is 'When an accepted quote was set aside; null for every other quote.';
comment on column public.customer_quotes.set_aside_reason is 'Why an accepted quote was set aside, in the words of the business.';
comment on column public.customer_quotes.set_aside_by_member_id is
  'The member who set the quote aside: an account of what happened, kept as it was, so it is no foreign key.';

-- What was made from a quote and still stands, the first thing found: {"reason": ..., and the document by its id and number}; null when
-- nothing does. The caller holds the quote's row, so what it reads cannot change before it writes.
create function public.customer_quote_kept_by(p_quote public.customer_quotes) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select f.found from (
    select 1 as rank, jsonb_build_object('reason', 'invoice', 'invoice_id', i.id, 'number', i.number) as found
      from public.customer_quote_conversions c join public.invoices i on i.id = c.invoice_id where c.quote_id = p_quote.id
    union all
    select 1, jsonb_build_object('reason', 'invoice', 'invoice_id', i.id, 'number', i.number)
      from public.standalone_invoice_drafts d join public.invoices i on i.id = d.issued_invoice_id
     where d.origin_quote_id = p_quote.id and d.status = 'issued'
    union all
    select 2, jsonb_build_object('reason', 'order', 'order_id', o.id, 'reference', o.reference)
      from public.customer_orders o where o.origin_quote_id = p_quote.id and o.status <> 'cancelled'
    union all
    -- asked or paid, on the quote or on the order that was cancelled since; credited in full it stands no longer
    select 3, jsonb_build_object('reason', 'deposit', 'invoice_id', i.id, 'number', i.number)
      from public.order_deposits_standing(
             (select o.id from public.customer_orders o where o.origin_quote_id = p_quote.id), p_quote.id) d
      join public.invoices i on i.id = d.invoice_id
    union all
    -- goods handed over from the quote itself that did not all come back
    select 4, jsonb_build_object('reason', 'delivery', 'delivery_id', d.id)
      from public.goods_deliveries d
     where d.workspace_id = p_quote.workspace_id and d.source_kind = 'quote' and d.source_id = p_quote.id
       and (select bool_and(gl.quantity <= public.goods_delivery_line_again(gl)) from public.goods_delivery_lines gl
             where gl.workspace_id = d.workspace_id and gl.delivery_id = d.id) is not true
    union all
    select 5, jsonb_build_object('reason', 'service', 'fulfilment_id', s.id)
      from public.service_fulfilments s
     where s.workspace_id = p_quote.workspace_id and s.source_kind = 'quote' and s.source_id = p_quote.id and s.state <> 'cancelled'
    union all
    -- the linked business that accepted the quote holds an order of its own; its number is that business's to tell
    select 6, jsonb_build_object('reason', 'partner_order')
      from public.interworkspace_orders l join public.purchase_orders p on p.id = l.purchase_order_id
     where l.workspace_id = p_quote.workspace_id and l.quote_id = p_quote.id and p.state <> 'cancelled'
    union all
    select 7, jsonb_build_object('reason', 'draft')
      from public.standalone_invoice_drafts d
     where (d.origin_quote_id = p_quote.id or d.deposit_quote_id = p_quote.id) and d.status = 'draft'
  ) f order by f.rank limit 1
$fn$;
revoke execute on function public.customer_quote_kept_by(public.customer_quotes) from public, anon, authenticated;

-- Sets an accepted quote aside with a reason. The same request again gets the same answer: the first reason and moment stand.
-- [p_drop_drafts] deletes the unfinished invoice drafts of the quote with it.
create function public.set_aside_customer_quote_v1(p_workspace_id uuid, p_quote_id uuid, p_reason text, p_drop_drafts boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_kept jsonb;
  v_draft uuid;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  -- the order first, as invoicing it and asking a deposit take its row before the quote's
  perform 1 from public.customer_orders o
    where o.workspace_id = p_workspace_id and o.origin_quote_id = p_quote_id order by o.id for update;
  -- the quote row is the lock an order, an invoice, a deposit, a delivery and a service from it take as well
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then perform public.refuse('DKQ01', null, 'unknown quote'); end if;
  if v_q.set_aside_at is not null then
    return jsonb_build_object('quote_id', v_q.id, 'status', v_q.status, 'at', v_q.set_aside_at, 'reason', v_q.set_aside_reason,
                              'replayed', true);
  end if;
  if v_q.status not in ('accepted', 'converted') then
    perform public.refuse('DKQ03', null, 'only an accepted quote is set aside');
  end if;
  if char_length(v_reason) not between 1 and 500 then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'reason'), 'a reason of at most 500 characters is needed');
  end if;
  v_kept := public.customer_quote_kept_by(v_q);
  if v_kept ->> 'reason' = 'draft' and p_drop_drafts is true then
    for v_draft in select d.id from public.standalone_invoice_drafts d
                    where (d.origin_quote_id = v_q.id or d.deposit_quote_id = v_q.id) and d.status = 'draft' for update loop
      perform set_config('deskilo.quote_conversion', v_draft::text, true);
      delete from public.standalone_invoice_drafts d where d.id = v_draft;
    end loop;
    perform set_config('deskilo.quote_conversion', '', true);
    v_kept := null;
  end if;
  if v_kept is not null then
    perform public.refuse('DKQ26', v_kept, 'something made from this quote still stands');
  end if;
  update public.customer_quotes
     set status = 'cancelled', set_aside_at = public.business_now(p_workspace_id), set_aside_reason = v_reason,
         set_aside_by_member_id = v_actor.id
   where id = v_q.id returning * into v_q;
  return jsonb_build_object('quote_id', v_q.id, 'status', v_q.status, 'at', v_q.set_aside_at, 'reason', v_q.set_aside_reason,
                            'replayed', false);
end
$fn$;
revoke execute on function public.set_aside_customer_quote_v1(uuid, uuid, text, boolean) from public, anon;
grant execute on function public.set_aside_customer_quote_v1(uuid, uuid, text, boolean) to authenticated;

do $patch$
declare v_def text;
begin
  -- the answer of a quote says when and why it was set aside; the key is there for every quote, so an app knows this server can do it
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.customer_quote_json(public.customer_quotes)'::regprocedure),
    $a$'reference', q.reference, 'status', q.status,$a$,
    $a$'reference', q.reference, 'status', q.status,
    -- an accepted quote that was set aside: when and why; null for every other
    'set_aside', case when q.set_aside_at is not null then jsonb_build_object('at', q.set_aside_at, 'reason', q.set_aside_reason) end,$a$);
  if v_def is null then raise exception 'customer_quote_json is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
  -- a service opened from a quote waits for the quote's row, as an order does
  v_def := pg_temp.anchor_replace(pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace
                                                         and p.proname = 'open_service_fulfilment_v1')::regprocedure),
    $a$    v_src := public.service_fulfilment_source(p_workspace_id, v_kind, v_id, v_line);
  else$a$,
    $a$    -- the quote cannot be set aside while a service is opened from it
    if v_kind = 'quote' then
      perform 1 from public.customer_quotes q where q.id = v_id and q.workspace_id = p_workspace_id for share;
    end if;
    v_src := public.service_fulfilment_source(p_workspace_id, v_kind, v_id, v_line);
  else$a$);
  if v_def is null then raise exception 'open_service_fulfilment_v1 is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- what becomes of the new column when two records of one person are joined
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('customer_quotes', 'set_aside_by_member_id', 'stays', null, 'says who did it, not whose it is');
select public.member_column_guards_set();

select public.set_deskilo_schema_version(1566);
