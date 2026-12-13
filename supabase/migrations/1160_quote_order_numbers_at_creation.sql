-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an app of the last release drafts, sends and confirms as before; a draft it reads now carries its number, which it
-- shows where it already shows a sent quote's or a confirmed order's)
--
-- 1160 (#4996, scope 1) -- a quotation and a sales order take their number when they are created.
--
--   Quotations and sales orders already had their own series in number_sequences (journals 'quote' and 'order', the
--   defaults QUO- and ORD- of number_sequence_defaults), with the same prefix, date part, width and restart rules as
--   invoices, but drew their number only when a quote was first sent or an order first confirmed. From this file a
--   new quote or order draws it when its row is inserted, whichever command inserts it (a drafted quote, a drafted
--   order, an order made from an accepted quote): one BEFORE INSERT trigger per table calls next_document_number,
--   the same gap-safe draw as every other series (the series row locked inside the creating transaction, so two
--   creations at once get two consecutive numbers and a refused creation rolls its number back). A row inserted
--   with a number keeps it. Sending and confirming keep the number the document already has.
--
--   Existing quotes and orders without a number (drafts) are numbered here, per business, in creation order
--   (created_datetime, then id), from their series as it stands; documents that already carry a number keep it.
--
--   A never-sent draft that is discarded is still deleted (discard_customer_quote_draft_v1 and
--   discard_customer_order_draft_v1 are unchanged): its number is not given again, as a series only moves forward.

create or replace function public.customer_document_number_at_creation()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if new.reference is null then
    new.reference := public.next_document_number(new.workspace_id, tg_argv[0]);
  end if;
  return new;
end;
$fn$;
revoke execute on function public.customer_document_number_at_creation() from public, anon, authenticated;

drop trigger if exists customer_quotes_number on public.customer_quotes;
create trigger customer_quotes_number
  before insert on public.customer_quotes
  for each row execute function public.customer_document_number_at_creation('quote');

drop trigger if exists customer_orders_number on public.customer_orders;
create trigger customer_orders_number
  before insert on public.customer_orders
  for each row execute function public.customer_document_number_at_creation('order');

-- the drafts created before this file, numbered in creation order, business by business
do $backfill$
declare r record;
begin
  for r in select q.id, q.workspace_id from public.customer_quotes q
            where q.reference is null order by q.workspace_id, q.created_datetime, q.id loop
    update public.customer_quotes set reference = public.next_document_number(r.workspace_id, 'quote')
     where id = r.id;
  end loop;
  for r in select o.id, o.workspace_id from public.customer_orders o
            where o.reference is null order by o.workspace_id, o.created_datetime, o.id loop
    update public.customer_orders set reference = public.next_document_number(r.workspace_id, 'order')
     where id = r.id;
  end loop;
end
$backfill$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1160);
