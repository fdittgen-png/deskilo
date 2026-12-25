-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three new columns and an array on take_on_rows, new functions; the answer of the take_on calls gets one field more)
--
-- A file with customers, suppliers, items or opening stock is taken back, and may come again.
--
--   * take_on_undo_v1 takes back what a file brought, 200 lines a call: customers and suppliers go to the archive, items
--     are switched off, an opening goes out by a counter movement. Nothing is deleted. As long as one record of the file
--     is in use, nothing changes, and the answer names the lines and what uses them.
--   * take_on_uses is the one place that says what "in use" means. It asks the catalogue for the foreign keys, so a
--     table of tomorrow counts by itself; take_on_describing names the few tables that only describe a record.
--   * A line that comes again, in the same or in a corrected file, brings the record back that its key had: the same
--     customer with the same number, not a second one. take_on_give_free makes room for a VAT number, a supplier number
--     or a barcode that only a taken back record still holds.
--   * take_on_stage_v1 opens a file that was taken back when it is brought again; until then check and apply refuse it.

-- ── what a line remembers ────────────────────────────────────────────────────────────────────────────────

alter table public.take_on_batches drop constraint take_on_batches_state_check,
  add constraint take_on_batches_state_check check (state in ('staged', 'applying', 'applied', 'undoing', 'undone'));

-- audience: all row readers: whoever may read a line may read which record it had
alter table public.take_on_rows
  add column former_id uuid,
  add column taken_back_at timestamptz,
  add column counter_id uuid,
  add column undone_ids uuid[] not null default '{}',
  add constraint take_on_rows_former_dated check ((former_id is null) = (taken_back_at is null));
create index take_on_rows_former_key on public.take_on_rows (workspace_id, key) where former_id is not null;
create index take_on_rows_former on public.take_on_rows (former_id) where former_id is not null;
create index take_on_rows_undone on public.take_on_rows (workspace_id) where undone_ids <> '{}';

comment on column public.take_on_rows.former_id is
  'The record the line made before its file was taken back, the latest one. It stands in the archive until a line with its key brings it back.';
comment on column public.take_on_rows.taken_back_at is
  'When the record in former_id was taken back.';
comment on column public.take_on_rows.counter_id is
  'The stock movement that took the opening in former_id out again.';
comment on column public.take_on_rows.undone_ids is
  'Every opening this line made and took back, each with its counter movement. A file may come and go several times; none of these movements is a use of the item.';

-- ── what stands, and what was taken back ─────────────────────────────────────────────────────────────────

-- Those of the named records that are there, and whether each is in the archive or switched off. A customer who has left
-- is not there any more. An opening is there and never archived: it goes out by a counter movement.
create function public.take_on_standing(p_kind text, p_ids uuid[])
returns table (id uuid, archived boolean) language sql stable security definer set search_path = public as $fn$
  select p.member_id, p.archived_at is not null
    from public.billing_parties p join public.members m on m.id = p.member_id
   where p_kind = 'customers' and p.member_id = any (p_ids) and m.status <> 'exited'
  union all
  select s.id, s.status = 'archived' from public.suppliers s where p_kind = 'suppliers' and s.id = any (p_ids)
  union all
  select i.id, not i.active from public.services i where p_kind = 'items' and i.id = any (p_ids)
  union all
  select m.id, false from public.stock_movements m where p_kind = 'stock' and m.id = any (p_ids);
$fn$;
revoke execute on function public.take_on_standing(text, uuid[]) from public, anon, authenticated;

-- The record each of the named keys had before its file was taken back, when it is still there. Where a key had several,
-- one that stands comes before one in the archive, and then the one taken back last. An opening never comes back as it
-- was: its line makes a new one.
create function public.take_on_former(p_workspace uuid, p_kind text, p_keys text[])
returns table (key text, record_id uuid, archived boolean) language sql stable security definer set search_path = public as $fn$
  with had as (
    select r.key, r.former_id, r.taken_back_at, r.id
      from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id
     where r.workspace_id = p_workspace and b.kind = p_kind and p_kind <> 'stock'
       and r.former_id is not null and r.key = any (p_keys)
  )
  select distinct on (h.key) h.key, s.id, s.archived
    from had h join public.take_on_standing(p_kind, (select array_agg(former_id) from had)) s on s.id = h.former_id
   order by h.key, s.archived, h.taken_back_at desc, h.id;
$fn$;
revoke execute on function public.take_on_former(uuid, text, text[]) from public, anon, authenticated;

-- The records of a kind that a file brought, that were taken back and that still stand in the archive; with p_ids only
-- those of them. A record that a line brought back, or that somebody archived by hand, is none of them. Both questions
-- are asked by a list of ids, so that the index on them answers and not every line the business ever brought is read.
create function public.take_on_withdrawn(p_workspace uuid, p_kind text, p_ids uuid[] default null)
returns setof uuid language sql stable security definer set search_path = public as $fn$
  with had as (
    select distinct r.former_id id
      from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id
     where r.workspace_id = p_workspace and b.kind = p_kind and r.former_id is not null
       and r.former_id = any (coalesce(p_ids,
             array(select a.former_id from public.take_on_rows a where a.workspace_id = p_workspace and a.former_id is not null)))
       and not exists (select 1 from public.take_on_rows s where s.record_id = r.former_id and s.verdict = 'accepted')
  )
  select s.id from public.take_on_standing(p_kind, (select array_agg(id) from had)) s where s.archived;
$fn$;
revoke execute on function public.take_on_withdrawn(uuid, text, uuid[]) from public, anon, authenticated;

-- ── what "in use" means ──────────────────────────────────────────────────────────────────────────────────

-- The tables that only describe a record of a kind and so are no use of it. Every other table that points to it is one.
create function public.take_on_describing(p_kind text)
returns text[] language sql immutable set search_path = public as $fn$
  select case p_kind
    when 'customers' then array[
      'billing_parties',         -- the name, address and numbers of the customer
      'customer_addresses',      -- further addresses of the customer
      'customer_contacts']       -- the people to ask there
    when 'suppliers' then array[
      'supplier_contacts',       -- the people to ask there
      'supplier_bank_revisions', -- the account the supplier is paid to
      'supplier_item_mappings']  -- under which number and terms the supplier sells an item
    when 'items' then array[
      'item_units',              -- the units the item is counted in
      'item_codes',              -- its barcodes
      'item_variants',           -- its sizes and colours
      'stock_balances',          -- the sum of its movements, which are asked themselves
      'stock_lots',              -- what a movement brought in, with its cost
      'stock_reorder_points',    -- when to order it again
      'supplier_item_mappings']  -- from whom and on which terms it is bought
    when 'stock' then array[
      'stock_balances']          -- the sum of the movements of the lot
  end;
$fn$;
revoke execute on function public.take_on_describing(text) from public, anon, authenticated;

-- The word a person reads for a use of a record by a table: the kind of paper or work, never the table's name. A table
-- nobody has named here is "other".
create function public.take_on_use_word(p_table text)
returns text language sql immutable set search_path = public as $fn$
  select case
    when p_table in ('invoices', 'standalone_invoice_drafts') then 'invoice'
    when p_table in ('customer_quotes', 'customer_quote_revisions') then 'quote'
    when p_table in ('customer_orders', 'customer_order_revisions') then 'order'
    when p_table = 'freelance_projects' then 'project'
    when p_table ~ '^(stock_|goods_)' then 'stock'
    when p_table ~ '^(purchase_|einvoice_inbox|expense_)' then 'purchase'
    when p_table ~ '^(ledger_|payment_|bank_line_|member_credits|credit_note_refunds|outgoing_payments|counter_)' then 'payment'
    when p_table ~ '^(reservation|session|class_|guest_passes|usage_records)' then 'booking'
    else 'other' end;
$fn$;
revoke execute on function public.take_on_use_word(text) from public, anon, authenticated;

-- What uses the named records of a kind: a record and a word per use, each pair perhaps several times. A record is used
-- by every row of every table with a foreign key to it, found in the catalogue, except the tables that describe it. An
-- item is used also by a line of a document, which names it without a key, and an opening by all that touches its lot.
-- One question per foreign key for all records together, because a file has thousands.
create function public.take_on_uses(p_workspace uuid, p_kind text, p_ids uuid[])
returns table (record_id uuid, used_by text) language plpgsql stable security definer set search_path = public as $fn$
declare
  v_target constant regclass := case p_kind when 'customers' then 'public.members' when 'suppliers' then 'public.suppliers'
                                            when 'items' then 'public.services' else 'public.stock_movements' end;
  v_ref record;
begin
  for v_ref in
    select distinct c.conrelid::regclass::text tbl, t.relname::text name, a.attname::text col,
           c.confrelid = 'public.stock_lots'::regclass by_lot
      from pg_constraint c
     cross join lateral unnest(c.conkey, c.confkey) k(own, ref)
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.own
      join pg_attribute r on r.attrelid = c.confrelid and r.attnum = k.ref
      join pg_class t on t.oid = c.conrelid
     where c.contype = 'f' and c.conparentid = 0 and r.attname = 'id'
       and (c.confrelid = v_target or (p_kind = 'stock' and c.confrelid = 'public.stock_lots'::regclass))
       and t.relname <> all (public.take_on_describing(p_kind))
       -- the movements are asked below: those that were taken back do not count
       and c.conrelid <> 'public.stock_movements'::regclass
  loop
    if v_ref.by_lot then
      return query execute format('select distinct m.id, $2 from %s t join public.stock_movements m on m.lot_id = t.%I where m.id = any ($1)',
        v_ref.tbl, v_ref.col) using p_ids, public.take_on_use_word(v_ref.name);
    else
      return query execute format('select distinct t.%2$I, $2 from %1$s t where t.%2$I = any ($1)',
        v_ref.tbl, v_ref.col) using p_ids, public.take_on_use_word(v_ref.name);
    end if;
  end loop;
  if p_kind = 'customers' then
    -- who became a member since is more than a customer of a file
    return query select m.id, 'other' from public.members m
                  where m.id = any (p_ids) and m.status not in ('customer', 'exited');
  elsif p_kind = 'items' then
    return query select distinct m.item_id, 'stock' from public.stock_movements m
                  where m.item_id = any (p_ids)
                    and m.id not in (select unnest(r.undone_ids) from public.take_on_rows r
                                      where r.workspace_id = p_workspace and r.undone_ids <> '{}');
    -- every text of a line is compared, whatever its field is called: the documents do not name an item alike
    return query
      select distinct i.id, d.word
        from (select 'invoice' word, x.lines from public.invoices x where x.workspace_id = p_workspace
              union all select 'invoice', x.lines from public.standalone_invoice_drafts x where x.workspace_id = p_workspace
              union all select 'quote', x.lines from public.customer_quote_revisions x where x.workspace_id = p_workspace
              union all select 'order', x.lines from public.customer_order_revisions x where x.workspace_id = p_workspace) d
       cross join lateral jsonb_path_query(d.lines, 'strict $.** ? (@.type() == "string")') v(value)
        join unnest(p_ids) i(id) on i.id::text = v.value #>> '{}';
  elsif p_kind = 'stock' then
    return query select distinct m.id, 'stock'
                   from public.stock_movements m join public.stock_movements o on o.lot_id = m.lot_id and o.id <> m.id
                  where m.id = any (p_ids);
  end if;
end;
$fn$;
revoke execute on function public.take_on_uses(uuid, text, uuid[]) from public, anon, authenticated;

-- Which lines of a file have a record in use, all of them or only the named ones: how many, and the first 200 with the
-- key, the record and the words for what uses it.
create function public.take_on_in_use(p_batch public.take_on_batches, p_rows uuid[] default null)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with asked as (
    select r.line, r.key, r.record_id from public.take_on_rows r
     where r.batch_id = p_batch.id and r.verdict = 'accepted' and r.record_id is not null
       and (p_rows is null or r.id = any (p_rows))
  ), there as (
    select array_agg(s.id) ids from public.take_on_standing(p_batch.kind, (select array_agg(record_id) from asked)) s
  ), used as (
    select x.record_id, jsonb_agg(x.used_by order by x.used_by collate "C") words
      from (select distinct u.record_id, u.used_by
              from there cross join lateral public.take_on_uses(p_batch.workspace_id, p_batch.kind, there.ids) u) x
     group by x.record_id
  ), named as (
    select a.line, a.key, a.record_id, u.words, row_number() over (order by a.line) n
      from asked a join used u on u.record_id = a.record_id
  )
  select jsonb_build_object('in_use_count', count(*), 'in_use', coalesce(jsonb_agg(jsonb_build_object(
           'line', line, 'key', key, 'record_id', record_id, 'used_by', words) order by line) filter (where n <= 200), '[]'::jsonb))
    from named;
$fn$;
revoke execute on function public.take_on_in_use(public.take_on_batches, uuid[]) from public, anon, authenticated;

-- ── a file is taken back ─────────────────────────────────────────────────────────────────────────────────

-- Holds the named records until the transaction ends, in the order of their ids. Whoever writes a document for one of
-- them waits, or is seen by the question that follows: a record is never archived beside an invoice made at that moment.
create function public.take_on_hold(p_kind text, p_ids uuid[])
returns void language plpgsql security definer set search_path = public as $fn$
begin
  case p_kind
    when 'customers' then perform 1 from public.members where id = any (p_ids) order by id for update;
    when 'suppliers' then perform 1 from public.suppliers where id = any (p_ids) order by id for update;
    when 'items' then perform 1 from public.services where id = any (p_ids) order by id for update;
    -- an opening is held by its item, as everyone who moves stock does
    when 'stock' then perform 1 from public.services where id in (select m.item_id from public.stock_movements m where m.id = any (p_ids))
                        order by id for update;
  end case;
end;
$fn$;
revoke execute on function public.take_on_hold(text, uuid[]) from public, anon, authenticated;

-- Takes the opening of a line out again, from its place to where openings come from, with its own lot, so its cost goes
-- with it. Answers the counter movement.
create function public.take_on_counter(p_row public.take_on_rows)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  m public.stock_movements;
begin
  select * into m from public.stock_movements where id = p_row.record_id;
  return (public.stock_move_v1(p_row.workspace_id, md5(p_row.id::text || ':back:' || m.id::text)::uuid,
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
      'quantity', trim_scale(m.quantity)::text, 'from', m.to_location_id, 'to', m.from_location_id,
      -- a day somebody gave the lot since does not keep the goods here
      'expired_ack', true))),
    'opening') #>> '{movements,0,id}')::uuid;
end;
$fn$;
revoke execute on function public.take_on_counter(public.take_on_rows) from public, anon, authenticated;

-- Takes the records of the named lines back, each through the command of its kind, and opens the lines: they have no
-- verdict and no record, and keep in former_id which one it was. A record that is gone or archived already needs
-- nothing. A line of another file that was known by such a record is open again too.
create function public.take_on_take_back(p_batch public.take_on_batches, p_rows uuid[])
returns void language plpgsql security definer set search_path = public as $fn$
declare
  r public.take_on_rows;
  v_ids uuid[];
  v_archived uuid[];
  v_counter uuid;
  v_opened uuid[];
begin
  select array_agg(s.id), array_agg(s.id) filter (where s.archived) into v_ids, v_archived
    from public.take_on_standing(p_batch.kind, (select array_agg(x.record_id) from public.take_on_rows x where x.id = any (p_rows))) s;
  for r in select * from public.take_on_rows where id = any (p_rows) order by line loop
    v_counter := null;
    if r.record_id = any (v_ids) and (r.record_id = any (v_archived)) is not true then
      case p_batch.kind
        when 'customers' then
          perform public.billing_customer_archive_v1(r.workspace_id, r.record_id, true,
            (select p.revision from public.billing_parties p where p.member_id = r.record_id));
        when 'suppliers' then perform public.set_supplier_status(r.record_id, 'archived');
        -- the app switches an item off by this column too; take_on_guard has asked for the right
        when 'items' then update public.services set active = false where id = r.record_id;
        when 'stock' then v_counter := public.take_on_counter(r);
      end case;
    end if;
    update public.take_on_rows
       set verdict = null, record_id = null, applied_at = null, remarks = case when data is not null then '[]'::jsonb end,
           former_id = r.record_id, taken_back_at = now(), counter_id = v_counter,
           undone_ids = case when v_counter is null then undone_ids else undone_ids || array[r.record_id, v_counter] end
     where id = r.id;
  end loop;
  with opened as (
    update public.take_on_rows set verdict = null, record_id = null
     where verdict = 'known' and record_id = any (v_ids) returning batch_id
  )
  select array_agg(distinct batch_id) into v_opened from opened;
  update public.take_on_batches set state = 'applying' where id = any (v_opened) and state = 'applied';
end;
$fn$;
revoke execute on function public.take_on_take_back(public.take_on_batches, uuid[]) from public, anon, authenticated;

-- Takes back what a file brought, 200 lines a call. First the records of all its lines are asked for: is one in use,
-- nothing changes, and in_use names the lines and what uses them; that is an answer, not a refusal. Each call asks once
-- more for its own lines, and a record that came into use meanwhile stops it: what is back stays back, the file goes
-- on as one that is being written. The app calls until written is 0; a call sent twice takes nothing back twice.
create function public.take_on_undo_v1(p_workspace uuid, p_batch uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  b public.take_on_batches := public.take_on_batch_held(p_workspace, p_batch, true);
  v_rows uuid[];
  v_records uuid[];
  v_used jsonb := '{"in_use_count": 0, "in_use": []}';
begin
  if b.state = 'undone' then return public.take_on_answer(b.id) || v_used; end if;
  if b.state = 'staged' and not exists (select 1 from public.take_on_rows
                                         where batch_id = b.id and verdict = 'accepted' and record_id is not null) then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "nothing_written"}'::jsonb, 'nothing of this file was written');
  end if;
  if b.state <> 'undoing' then
    v_used := public.take_on_in_use(b);
    if (v_used ->> 'in_use_count')::int > 0 then return public.take_on_answer(b.id) || v_used; end if;
  end if;
  select array_agg(x.id), array_agg(x.record_id) into v_rows, v_records
    from (select id, record_id from public.take_on_rows
           where batch_id = b.id and verdict = 'accepted' and record_id is not null order by line limit 200) x;
  perform public.take_on_hold(b.kind, v_records);
  v_used := public.take_on_in_use(b, coalesce(v_rows, '{}'));
  if (v_used ->> 'in_use_count')::int > 0 then
    update public.take_on_batches set state = 'applying' where id = b.id;
    return public.take_on_answer(b.id) || v_used;
  end if;
  perform public.take_on_take_back(b, v_rows);
  update public.take_on_batches
     set state = case when exists (select 1 from public.take_on_rows
                                    where batch_id = b.id and verdict = 'accepted' and record_id is not null)
                      then 'undoing' else 'undone' end
   where id = b.id;
  return public.take_on_answer(b.id) || v_used;
end;
$fn$;
revoke execute on function public.take_on_undo_v1(uuid, uuid) from public, anon;
grant execute on function public.take_on_undo_v1(uuid, uuid) to authenticated;

-- ── what was taken back comes again ──────────────────────────────────────────────────────────────────────

-- The request id a line gives to the writer of its kind: its own id the first time, and another one after each time its
-- record was taken back. The old request would answer the old record.
create function public.take_on_request(p_row public.take_on_rows, p_step text default '')
returns uuid language sql immutable set search_path = public as $fn$
  select case when p_row.former_id is null and p_step = '' then p_row.id
              else md5(concat_ws(':', p_row.id, p_row.former_id, p_step))::uuid end;
$fn$;
revoke execute on function public.take_on_request(public.take_on_rows, text) from public, anon, authenticated;

-- Makes room for a line: its VAT number, supplier number or barcode, when a record holds it that was taken back and
-- still stands in the archive, is given free there through that record's own command. p_keep is the record the line
-- itself brings back. A supplier has always a number, so the archived one keeps its own with a mark behind it.
-- The records that hold the value are looked up first; nearly always there is none, and then nothing more is asked. (Asked
-- for each record of the business, what was taken back takes minutes for one call once there are some thousand items.)
create function public.take_on_give_free(p_row public.take_on_rows, p_kind text, p_keep uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  w constant uuid := p_row.workspace_id;
  v_vat text := coalesce(public.supplier_tax_identifier(p_row.data ->> 'vat_id') ->> 'value', '');
  v_number text := btrim(coalesce(p_row.data ->> 'number', ''));
  v_code text := btrim(coalesce(p_row.data ->> 'barcode', ''));
  v_holders uuid[];
  s public.suppliers;
  i public.services;
begin
  if p_kind = 'suppliers' then
    v_holders := array(select x.id from public.suppliers x
                        where x.workspace_id = w and x.id is distinct from p_keep
                          and ((v_vat <> '' and x.tax_identifier = v_vat) or (v_number <> '' and x.supplier_number = v_number)));
  elsif p_kind = 'items' and v_code <> '' then
    v_holders := array(select c.item_id from public.item_codes c
                        where c.workspace_id = w and c.code = v_code and c.item_id is distinct from p_keep);
  end if;
  if coalesce(cardinality(v_holders), 0) = 0 then return; end if;
  if p_kind = 'suppliers' then
    for s in select x.* from public.suppliers x where x.id in (select public.take_on_withdrawn(w, 'suppliers', v_holders)) loop
      perform public.save_supplier(w, s.id, s.name, case when s.tax_identifier is distinct from v_vat then s.tax_id_entered end,
        s.tax_id_kind, s.street, s.postal_code, s.city, s.country_code, s.contact,
        -- a number has at most 20 signs
        case when s.supplier_number = v_number then left(s.supplier_number, 15) || ' ' || left(s.id::text, 4) else s.supplier_number end,
        s.subdivision);
    end loop;
  else
    for i in select x.* from public.services x where x.id in (select public.take_on_withdrawn(w, 'items', v_holders)) loop
      perform public.save_stock_item_v1(w, i.id, i.stock_revision, public.take_on_request(p_row, 'free:' || i.id || ':' || i.stock_revision),
        jsonb_build_object('codes', (select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit,
                                              'variant_id', c.variant_id) order by c.code collate "C"), '[]'::jsonb)
                                       from public.item_codes c where c.item_id = i.id and c.code <> v_code)));
    end loop;
  end if;
end;
$fn$;
revoke execute on function public.take_on_give_free(public.take_on_rows, text, uuid) from public, anon, authenticated;

-- Brings an item back with the values of its line: the three steps of create_stock_item_v1, on the item there is.
create function public.take_on_bring_item(p_row public.take_on_rows, p_item uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  w constant uuid := p_row.workspace_id;
  d jsonb := p_row.data;
  v_digits int := public.take_on_money_digits(w);
  v_unit text := btrim(coalesce(d ->> 'unit', ''));
  v_code text := btrim(coalesce(d ->> 'barcode', ''));
  v_home uuid := public.take_on_place(w, d ->> 'home_place', 'home_place');
  s public.services;
begin
  update public.services
     set name = btrim(coalesce(d ->> 'name', '')), active = true,
         price_cents = coalesce(public.take_on_decimal(d ->> 'price', 'price', v_digits) * 10::numeric ^ v_digits, 0)::int,
         vat_rate_id = public.take_on_vat_rate(w, d ->> 'vat_rate')
   where id = p_item and workspace_id = w returning * into s;
  perform public.save_stock_item_v1(w, p_item, s.stock_revision, public.take_on_request(p_row, 'settings'),
    jsonb_build_object('stockable', true, 'purchasable', true, 'sellable', true, 'inventory_unit', v_unit,
      'codes', case when v_code = '' then '[]'::jsonb else jsonb_build_array(jsonb_build_object('code', v_code, 'kind', 'own')) end)
    -- the units somebody added are counted in the old one, so they go with it
    || case when v_unit is distinct from s.inventory_unit then '{"units": []}'::jsonb else '{}'::jsonb end);
  perform public.set_stock_home_v1(w, p_item, null, v_home, public.take_on_request(p_row, 'home'));
  return p_item;
end;
$fn$;
revoke execute on function public.take_on_bring_item(public.take_on_rows, uuid) from public, anon, authenticated;

-- Brings a customer back with the values of its line, and with the number it always had. An empty column empties the field.
create function public.take_on_bring_customer(p_row public.take_on_rows, p_member uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  w constant uuid := p_row.workspace_id;
  v_capacity text := nullif(btrim(p_row.data ->> 'capacity'), '');
begin
  -- the writer keeps a field nobody sends, so every column is sent
  perform public.billing_party_save_v1(w, p_member,
    (select jsonb_object_agg(c, coalesce(p_row.data ->> c, '')) from unnest(public.take_on_columns_v1('customers')) c
      where c not in ('key', 'capacity')), null, v_capacity);
  if v_capacity is null and exists (select 1 from public.members where id = p_member and customer_capacity is not null) then
    perform public.set_member_customer_capacity(p_member, null);
  end if;
  perform public.billing_customer_archive_v1(w, p_member, false,
    (select p.revision from public.billing_parties p where p.member_id = p_member));
  return p_member;
end;
$fn$;
revoke execute on function public.take_on_bring_customer(public.take_on_rows, uuid) from public, anon, authenticated;

-- Writes one line through the writer of its kind and answers the record's id. What the writer accepts is accepted; its
-- refusal goes up as it comes. A line whose key had a record that was taken back brings that one back, any other line
-- makes a new one. Where the writer takes a request id it is the line's own, so a line written twice is one record.
create or replace function public.take_on_write(p_row public.take_on_rows)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_kind text;
  d jsonb := p_row.data;
  v_unit text := nullif(btrim(p_row.data ->> 'unit'), '');
  v_former uuid;
  v_id uuid;
begin
  select kind into v_kind from public.take_on_batches where id = p_row.batch_id;
  if v_kind = 'stock' then return public.take_on_write_stock(p_row); end if;
  select f.record_id into v_former from public.take_on_former(p_row.workspace_id, v_kind, array[p_row.key]) f where f.archived;
  -- an item that has moved keeps its unit for good, so another unit needs another item; and what a line lacks is said by
  -- the writer that makes new records
  if v_kind = 'items' and (v_unit is null or btrim(coalesce(d ->> 'name', '')) = '' or exists (
       select 1 from public.services i where i.id = v_former and i.inventory_unit is distinct from v_unit
          and exists (select 1 from public.stock_movements m where m.item_id = i.id)))
     or v_kind = 'customers' and btrim(concat(d ->> 'company', d ->> 'first_name', d ->> 'last_name')) = '' then
    v_former := null;
  end if;
  perform public.take_on_give_free(p_row, v_kind, v_former);
  case v_kind
    when 'customers' then
      if v_former is not null then return public.take_on_bring_customer(p_row, v_former); end if;
      return (public.billing_customer_create_once(p_row.workspace_id, d, public.take_on_request(p_row), nullif(btrim(d ->> 'capacity'), '')) ->> 'id')::uuid;
    when 'suppliers' then
      v_id := public.save_supplier(p_row.workspace_id, v_former, d ->> 'name', d ->> 'vat_id', null, d ->> 'street',
        d ->> 'postal_code', d ->> 'city', d ->> 'country_code', d ->> 'contact',
        -- a number that was given free belongs to somebody else now: without one of its own the line takes the next
        case when btrim(coalesce(d ->> 'number', '')) = '' and exists (select 1 from public.suppliers s
                    where s.id = v_former and right(s.supplier_number, 5) = ' ' || left(s.id::text, 4))
             then public.supplier_next_number(p_row.workspace_id) else d ->> 'number' end,
        coalesce(d ->> 'subdivision', ''));
      if v_former is not null then perform public.set_supplier_status(v_former, 'active'); end if;
      return v_id;
    when 'items' then
      if v_former is not null then return public.take_on_bring_item(p_row, v_former); end if;
      return public.take_on_write_item(p_row);
  end case;
end;
$fn$;
revoke execute on function public.take_on_write(public.take_on_rows) from public, anon, authenticated;

-- Marks those of the named lines as known whose record is there already: made by another file of the business from the
-- same key, or taken back and brought out of the archive by hand since. A record that was taken back and still stands in
-- the archive is not known: the line brings it back. What a file says once more about a customer who has left is not kept.
create or replace function public.take_on_known(p_batch public.take_on_batches, p_rows uuid[])
returns void language sql security definer set search_path = public as $fn$
  with named as (
    select w.key from public.take_on_rows w where w.id = any (p_rows)
  ), standing as (
    select distinct on (o.key) o.key, o.record_id,
           p_batch.kind = 'customers' and not exists (select 1 from public.members m
                                                       where m.id = o.record_id and m.status <> 'exited') gone
      from public.take_on_rows o join public.take_on_batches ob on ob.id = o.batch_id
     where o.workspace_id = p_batch.workspace_id and o.verdict = 'accepted' and o.record_id is not null
       and o.batch_id <> p_batch.id and ob.kind = p_batch.kind and o.key in (select key from named)
     order by o.key, o.applied_at desc nulls last, o.id
  ), k as (
    select * from standing
    union all
    select f.key, f.record_id, false
      from public.take_on_former(p_batch.workspace_id, p_batch.kind, (select array_agg(key) from named)) f
     where not f.archived and f.key not in (select key from standing)
  )
  update public.take_on_rows n
     set verdict = 'known', record_id = k.record_id,
         data = case when not k.gone then n.data end, remarks = case when not k.gone then n.remarks end
    from k
   where n.id = any (p_rows) and n.key = k.key;
$fn$;
revoke execute on function public.take_on_known(public.take_on_batches, uuid[]) from public, anon, authenticated;

-- What the files said about a customer goes with the customer, not after the days: the values and remarks of every line
-- that brought the customer, named it again or had it before its file was taken back, and of every line of another
-- customer file with the same old key. A line of those that has no record is known from now on, so the rest of its file
-- goes on. The old key and the record's id stay.
create or replace function public.take_on_values_erase(p_workspace_id uuid, p_member uuid)
returns void language sql security definer set search_path = public as $fn$
  update public.take_on_rows r
     set data = null, remarks = null,
         verdict = case when r.record_id is null and r.refusal is null then 'known' else r.verdict end,
         record_id = case when r.refusal is null then coalesce(r.record_id, p_member) end,
         refusal = (select jsonb_object_agg(e.key, e.value) from jsonb_each(r.refusal) e where e.key in ('code', 'field', 'reason', 'line'))
    from public.take_on_batches b
   where b.id = r.batch_id and r.workspace_id = p_workspace_id
     and (p_member in (r.record_id, r.former_id)
          or (b.kind = 'customers' and r.key in (select o.key from public.take_on_rows o
                                                  where o.workspace_id = p_workspace_id and o.key <> ''
                                                    and p_member in (o.record_id, o.former_id))));
$fn$;
revoke execute on function public.take_on_values_erase(uuid, uuid) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- take_on_answer: written is how many lines have their record standing, so the app knows when a file is taken back
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_answer(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$                 count(*) filter (where r.verdict = 'accepted' and r.record_id is null) unwritten$o$,
    $n$                 count(*) filter (where r.verdict = 'accepted' and r.record_id is null) unwritten,
                 count(*) filter (where r.verdict = 'accepted' and r.record_id is not null) written$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'to_write', c.unwritten)$o$,
    $n$'to_write', c.unwritten, 'written', c.written)$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_answer is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- take_on_rows_refill: a file that was taken back is opened by bringing it again. Its lines without a record get their values
-- from the file and are judged anew, as those of a file whose values were emptied; a line whose record stands stays.
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_rows_refill(public.take_on_batches, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$begin
  if not exists$o$,
    $n$begin
  if p_batch.state in ('undoing', 'undone') then
    update public.take_on_rows set data = null where batch_id = p_batch.id and record_id is null;
    update public.take_on_batches set state = 'staged' where id = p_batch.id;
  end if;
  if not exists$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_rows_refill is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- take_on_item: a line has its record or not, whatever its file is called; and a barcode that only an item in the archive
-- of what was taken back holds names nothing
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_item(uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$     and b.kind = 'items' and b.state <> 'undone'$o$,
    $n$     and b.kind = 'items'$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$from public.item_codes c where c.workspace_id = p_workspace and c.code = v_text;$o$,
    $n$from public.item_codes c where c.workspace_id = p_workspace and c.code = v_text
     and c.item_id not in (select public.take_on_withdrawn(p_workspace, 'items', array[c.item_id]));$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_found ->> 'matched_by' in ('own_code', 'gtin', 'unit_code') then$o$,
    $n$  if v_found ->> 'matched_by' in ('own_code', 'gtin', 'unit_code')
     and not exists (select public.take_on_withdrawn(p_workspace, 'items', array[(v_found #>> '{item,id}')::uuid])) then$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_item is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- take_on_write_item, take_on_write_stock: after a take back the writer gets another request id
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_write_item(public.take_on_rows)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$create_stock_item_v1(p_row.workspace_id, p_row.id,$o$,
    $n$create_stock_item_v1(p_row.workspace_id, public.take_on_request(p_row),$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_write_item is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- the same for an opening
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_write_stock(public.take_on_rows)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$stock_move_v1(w, p_row.id,$o$,
    $n$stock_move_v1(w, public.take_on_request(p_row),$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_write_stock is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- take_on_remark: a line does not resemble a record that was taken back
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_remark(uuid, text, uuid[])'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$     where p_kind = 'customers' and p.workspace_id = p_workspace$o$,
    $n$     where p_kind = 'customers' and p.workspace_id = p_workspace
       and p.member_id not in (select public.take_on_withdrawn(p_workspace, 'customers'))$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$     where p_kind = 'suppliers' and s.workspace_id = p_workspace$o$,
    $n$     where p_kind = 'suppliers' and s.workspace_id = p_workspace
       and s.id not in (select public.take_on_withdrawn(p_workspace, 'suppliers'))$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_remark is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- take_on_check_v1: a file that was taken back is brought again first. It waits for the other files of the business now,
-- because a record it finds known may be taken back at this moment.
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_check_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$take_on_batch_held(p_workspace, p_batch, false)$o$,
    $n$take_on_batch_held(p_workspace, p_batch, true)$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$begin
  perform public.take_on_values_guard(b.id);$o$,
    $n$begin
  if b.state in ('undoing', 'undone') then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "undone"}'::jsonb, 'this file was taken back');
  end if;
  perform public.take_on_values_guard(b.id);$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_check_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- take_on_apply_v1: nor is a file written that is being taken back
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_on_apply_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if b.state = 'undone' then$o$,
    $n$  if b.state in ('undoing', 'undone') then$n$);
  if v_def is null then
    raise exception '1382: an anchor of take_on_apply_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1382);
