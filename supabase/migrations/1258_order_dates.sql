-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, two columns with defaults, new functions; save_customer_quote_draft_v1 and customer_orders_v1 dropped and
--  created again with one defaulted parameter more; new keys in the order's and the quote's JSON. An app of the last
--  release saves its lines without `requested_on`, and each line keeps the day stored for it; its quote save sends no
--  header and keeps the stored one; its list call answers the same array.)
--
-- The day the customer wants an order by, and the day the seller promises to ship it, on the order and on each line.
--
-- The day wanted is part of what was ordered:
--   * customer_order_revisions.requested_on (1115) stays the order's; a line takes the key `requested_on`, a calendar
--     day, through customer_quote_line_clean, so quote and order lines both accept it (`line_<n>_requested_on` when it is
--     no day). Both are frozen with the revision (the line's in `lines_input`).
--   * The order's day replaces the days of its lines: when it is set, every line is stored with it, whatever was sent.
--     When it is empty each line keeps its own; a line that sends no `requested_on` keeps the day stored for its
--     identity, so an app that does not know the key loses none, and one sent as null clears it. A line's day before the
--     order's date is refused (DKQ06 `line_<n>_requested_on`).
--   * A quote revision gains the header store of an order (`header`, cleaned by customer_quote_header_clean), with
--     `requested_on` its first key, ruled as the order's over the quote's lines; sending freezes it, amending carries
--     it. save_customer_quote_draft_v1 takes it as p_header: null keeps the stored header. An order made from a quote
--     carries the quote's day and its lines' days; a day already past on the order's date is not carried, as the order
--     could not hold it.
--
-- The ship day is the seller's and moves without a new revision:
--   * customer_order_ship_dates holds one row per order and line (`line_id` '' is the order's own day);
--     customer_orders.ship_dates_version counts its changes. set_order_ship_dates_v1 writes them at that version, under
--     the right that saves an order, on a draft, a confirmed and an invoiced order; a cancelled one is refused. The
--     order's day replaces the lines' as the day wanted does: set, every line of the order takes it; cleared, the lines
--     keep their rows and a line sent sets or clears its own. A day before the order's date, or a line in neither the
--     draft nor the revision in force, is refused (DKQ06). A ship day after the day wanted is kept: the JSON says it
--     is late against it.
--   * The confirmation of an amendment deletes the rows of the lines it removed.
--
-- What the order's JSON says: `ship_confirmed_on` and `ship_dates_version` of the order, `late` (goods left to deliver
-- on a line whose ship day, else its day wanted, is before the business's today), and per revision `line_dates`
-- {line_id: {requested_on, requested_source, ship_confirmed_on, ship_source, late_vs_requested}}, each source `order`,
-- `line` or `none`. customer_orders_v1 lists only the late orders when asked with p_late.

-- ── the stores ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: who issues and who reads the finances, as the orders; written only by set_order_ship_dates_v1 and the
-- confirmation
create table public.customer_order_ship_dates (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  order_id uuid not null,
  -- the line's identity, or '' for the order's own day
  line_id text not null default ''
    check (line_id = '' or line_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'),
  ship_confirmed_on date not null,
  primary key (order_id, line_id),
  foreign key (workspace_id, order_id) references public.customer_orders (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('customer_order_ship_dates');
create index customer_order_ship_dates_workspace_idx on public.customer_order_ship_dates (workspace_id);
select public.ensure_table_guards('public.customer_order_ship_dates', array['issueInvoices', 'viewFinances'], null);

-- audience: all row readers of an order
alter table public.customer_orders
  add column ship_dates_version integer not null default 0 check (ship_dates_version >= 0);

-- audience: all row readers of a quote revision (who reads a revision reads its header, as its other fields)
alter table public.customer_quote_revisions
  add column header jsonb not null default '{}'::jsonb check (jsonb_typeof(header) = 'object');

-- ── days ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- The calendar day [p_text] writes as YYYY-MM-DD; null for anything else, a day that does not exist among them.
create or replace function public.document_day(p_text text) returns date
language plpgsql immutable set search_path = public as $fn$
begin
  if p_text is null or btrim(p_text) !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    return null;
  end if;
  return btrim(p_text)::date;
exception when datetime_field_overflow or invalid_datetime_format then
  -- shaped as a day, and no day (the 30th of February)
  return null;
end
$fn$;
revoke execute on function public.document_day(text) from public, anon, authenticated;

-- The cleaned lines [p_lines] of a quote's or an order's save, each with its day wanted: the document's own [p_header]
-- when it has one, else the day the line sent ([p_sent], the lines as sent in the same order), else the day stored for
-- its identity in [p_stored]. A day before [p_from], the document's date, is refused.
create or replace function public.document_lines_dated(p_sent jsonb, p_lines jsonb, p_stored jsonb, p_header date,
  p_from date)
returns jsonb language plpgsql immutable set search_path = public as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  v_bad text[] := '{}';
  v_line jsonb;
  v_idx bigint;
  v_sent jsonb;
  v_day date;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_sent := p_sent -> (v_idx::integer - 1);
    if p_header is not null then
      -- the document's day replaces whatever was sent for its lines
      v_day := p_header;
    elsif jsonb_typeof(v_sent) = 'object' and v_sent ? 'requested_on' then
      -- the cleaner kept a day, or none for a null
      v_day := public.document_day(v_line ->> 'requested_on');
    else
      -- a line that says nothing of its day keeps the stored one, so an app that does not know the key loses none
      v_day := null;
      select public.document_day(s ->> 'requested_on') into v_day
        from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
       where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
       limit 1;
    end if;
    if v_day < p_from then
      v_bad := v_bad || ('line_' || v_idx || '_requested_on');
    end if;
    v_out := v_out || jsonb_build_array(case when v_day is null then v_line - 'requested_on'
                                             else v_line || jsonb_build_object('requested_on', v_day) end);
  end loop;
  if cardinality(v_bad) > 0 then
    raise exception 'a line is wanted on or after the document''s date' using errcode = 'DKQ06',
      detail = array_to_string(v_bad, ',');
  end if;
  return v_out;
end
$fn$;
revoke execute on function public.document_lines_dated(jsonb, jsonb, jsonb, date, date) from public, anon, authenticated;

-- [p_lines] without the days wanted before [p_from]: the lines of a quote as an order dated [p_from] takes them.
create or replace function public.document_lines_past_dropped(p_lines jsonb, p_from date)
returns jsonb language sql immutable set search_path = public as $fn$
  select case when jsonb_typeof(p_lines) <> 'array' then p_lines else (
    select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object' and public.document_day(e ->> 'requested_on') < p_from
                                   then e - 'requested_on' else e end order by i), '[]'::jsonb)
      from jsonb_array_elements(p_lines) with ordinality t(e, i)) end;
$fn$;
revoke execute on function public.document_lines_past_dropped(jsonb, date) from public, anon, authenticated;

-- ── the quote's header store ────────────────────────────────────────────────────────────────────────────────────────
-- The header [p_header] of a quote of [p_workspace_id], cleaned as an order's (customer_order_header_clean): '{}' for
-- none; refused (DKQ06) when it is no object or names a key no step defined. `requested_on` is a calendar day, kept as
-- YYYY-MM-DD; a key sent as JSON null is let through, the save reads it as the removal of that key.
create or replace function public.customer_quote_header_clean(p_workspace_id uuid, p_header jsonb)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_key text;
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'a quote header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  if coalesce(p_header -> 'requested_on', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'requested_on') <> 'string' or public.document_day(p_header ->> 'requested_on') is null) then
    raise exception 'the day the goods are wanted by is a calendar day' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  for v_key in select jsonb_object_keys(p_header - 'requested_on') loop
    raise exception 'this quote header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  if coalesce(p_header -> 'requested_on', 'null'::jsonb) <> 'null'::jsonb then
    return p_header || jsonb_build_object('requested_on', public.document_day(p_header ->> 'requested_on'));
  end if;
  return p_header;
end
$fn$;
revoke execute on function public.customer_quote_header_clean(uuid, jsonb) from public, anon, authenticated;

-- The working draft of a quote takes a header. Dropped first: a defaulted parameter added beside the old signature would
-- make every call of the ten arguments ambiguous between two functions.
drop function if exists public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb);
-- the header store, merged as an order's, and the lines' days wanted
-- restates 0996: 36 of 87 lines change
create or replace function public.save_customer_quote_draft_v1(p_workspace_id uuid, p_quote_id uuid,
  p_expected_version integer, p_subject uuid, p_issued_on date, p_valid_until date, p_buyer_reference text,
  p_purchase_order text, p_notes text, p_lines jsonb, p_header jsonb default null)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_lines jsonb;
  v_header jsonb;
  v_wanted date;
  v_on date;
  v_until date;
  v_default integer;
  v_max integer;
  v_chk text[];
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_quote_header_clean(p_workspace_id, p_header);
  v_on := coalesce(p_issued_on, public.workspace_today(p_workspace_id));
  -- the business's own validity: the registry's default is the fallback
  v_max := (public.setting_value(p_workspace_id, 'quotes.max_validity_days') #>> '{}')::int;
  v_default := least((public.setting_value(p_workspace_id, 'quotes.default_validity_days') #>> '{}')::int, v_max);
  v_until := coalesce(p_valid_until, v_on + v_default);
  if v_until < v_on or v_until > v_on + v_max then
    raise exception 'the validity is out of range' using errcode = 'DKQ06', detail = 'valid_until';
  end if;
  if p_quote_id is not null then
    select * into v_q from public.customer_quotes
     where id = p_quote_id and workspace_id = p_workspace_id for update;
    if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
    if v_q.subject_member_id is distinct from p_subject then
      raise exception 'a quote keeps its customer' using errcode = 'DKQ03';
    end if;
    select * into v_rev from public.customer_quote_revisions r
     where r.quote_id = v_q.id and r.status = 'draft' order by r.revision desc limit 1 for update;
    if v_rev.id is null then
      raise exception 'no draft revision: amend the quote first' using errcode = 'DKQ03';
    end if;
    if v_rev.draft_version is distinct from p_expected_version then
      raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
    end if;
  end if;
  -- no header sent keeps the stored one, so a save of an app that knows no header loses no key; a header sent is merged
  -- key by key, and a key sent as null is removed
  v_header := case when p_header is null then coalesce(v_rev.header, '{}'::jsonb)
                   else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                           from jsonb_each(coalesce(v_rev.header, '{}'::jsonb) || v_header) e
                          where e.value <> 'null'::jsonb) end;
  -- the quote's day wanted replaces its lines' days, as an order's does
  v_wanted := public.document_day(v_header ->> 'requested_on');
  if v_wanted < v_on then
    raise exception 'the day wanted is before the quote''s date' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  v_lines := public.document_lines_dated(p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb), v_wanted, v_on);
  v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, coalesce(v_rev.lines, '[]'::jsonb));
  if cardinality(v_chk) > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
  if p_quote_id is null then
    insert into public.customer_quotes (workspace_id, subject_member_id)
    values (p_workspace_id, p_subject) returning * into v_q;
    insert into public.customer_quote_revisions
      (quote_id, workspace_id, revision, issued_on, valid_until, buyer_reference, purchase_order, notes, lines, header)
    values (v_q.id, p_workspace_id, 1, v_on, v_until, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_purchase_order), ''), coalesce(btrim(p_notes), ''), v_lines, v_header)
    returning * into v_rev;
    -- the series exists before the first number, so the owner may set it first
    insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
    select p_workspace_id, 'quote', d.prefix, d.date_part, d.reset
      from public.number_sequence_defaults('quote') d
    on conflict (workspace_id, journal) do nothing;
  else
    update public.customer_quote_revisions set
      issued_on = v_on, valid_until = v_until,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      purchase_order = coalesce(btrim(p_purchase_order), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines, header = v_header,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  return jsonb_build_object('quote_id', v_q.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
end
$fn$;
revoke execute on function public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)
  from public, anon;
grant execute on function public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)
  to authenticated, service_role;

-- ── the ship days ───────────────────────────────────────────────────────────────────────────────────────────────────
-- Sets the ship days of order [p_order_id] at its ship days' version [p_expected_version]: the order's own [p_header_date]
-- and the lines [p_lines] [{line_id, date}] (a null date clears the line's). With the order's day set, every line of the
-- order takes it and what was sent for the lines is replaced; with none, the order's row is removed and only the lines
-- sent change. Allowed whatever the order's state but cancelled, without a new revision.
create or replace function public.set_order_ship_dates_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer,
  p_header_date date, p_lines jsonb default '[]'::jsonb)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_o public.customer_orders;
  v_from date;
  v_known text[];
  v_bad text[] := '{}';
  v_seen text[] := '{}';
  v_sent jsonb := coalesce(nullif(p_lines, 'null'::jsonb), '[]'::jsonb);
  v_line jsonb;
  v_idx bigint;
  v_day date;
  v_stray boolean;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status = 'cancelled' then
    raise exception 'a cancelled order ships nothing' using errcode = 'DKQ03';
  end if;
  if v_o.ship_dates_version is distinct from p_expected_version then
    raise exception 'the ship days changed since they were read' using errcode = 'DKQ02';
  end if;
  if jsonb_typeof(v_sent) <> 'array' then
    raise exception 'the lines are a list' using errcode = 'DKQ06', detail = 'lines';
  end if;
  -- the order's date is the latest revision's; the lines a day may name are the draft's and those of the revision in
  -- force
  select r.ordered_on into v_from from public.customer_order_revisions r
   where r.order_id = v_o.id order by r.revision desc limit 1;
  v_known := array(select distinct e ->> 'line_id' from public.customer_order_revisions r
                     cross join lateral jsonb_array_elements(r.lines) e
                    where r.order_id = v_o.id and (r.status = 'draft' or r.superseded_at is null)
                      and jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null);
  if p_header_date < v_from then
    v_bad := v_bad || 'ship_confirmed_on'::text;
  end if;
  for v_line, v_idx in select e, i from jsonb_array_elements(v_sent) with ordinality t(e, i) loop
    -- a line of the order, named once (worked out before the IF: a CASE inside its condition does not parse)
    v_stray := jsonb_typeof(v_line) is distinct from 'object'
               or not coalesce((v_line ->> 'line_id') = any (v_known), false)
               or coalesce((v_line ->> 'line_id') = any (v_seen), false);
    if v_stray then
      v_bad := v_bad || ('line_' || v_idx || '_line_id');
      continue;
    end if;
    v_seen := v_seen || (v_line ->> 'line_id');
    v_day := public.document_day(v_line ->> 'date');
    if (coalesce(v_line -> 'date', 'null'::jsonb) <> 'null'::jsonb and v_day is null) or v_day < v_from then
      v_bad := v_bad || ('line_' || v_idx || '_ship_confirmed_on');
    end if;
  end loop;
  if cardinality(v_bad) > 0 then
    raise exception 'a ship day is refused' using errcode = 'DKQ06', detail = array_to_string(v_bad, ',');
  end if;
  if p_header_date is not null then
    -- the order's day: every line of the order takes it, whatever was sent for the lines
    insert into public.customer_order_ship_dates (workspace_id, order_id, line_id, ship_confirmed_on)
    select p_workspace_id, v_o.id, k, p_header_date from unnest(array[''] || v_known) k
    on conflict (order_id, line_id) do update set ship_confirmed_on = excluded.ship_confirmed_on;
  else
    -- no day for the order: its lines keep theirs, and those sent are set or cleared
    delete from public.customer_order_ship_dates s where s.order_id = v_o.id and s.line_id = '';
    delete from public.customer_order_ship_dates s
     where s.order_id = v_o.id
       and s.line_id in (select e ->> 'line_id' from jsonb_array_elements(v_sent) e
                          where coalesce(e -> 'date', 'null'::jsonb) = 'null'::jsonb);
    insert into public.customer_order_ship_dates (workspace_id, order_id, line_id, ship_confirmed_on)
    select p_workspace_id, v_o.id, e ->> 'line_id', public.document_day(e ->> 'date')
      from jsonb_array_elements(v_sent) e
     where public.document_day(e ->> 'date') is not null
    on conflict (order_id, line_id) do update set ship_confirmed_on = excluded.ship_confirmed_on;
  end if;
  update public.customer_orders set ship_dates_version = ship_dates_version + 1
   where id = v_o.id returning * into v_o;
  return jsonb_build_object('order_id', v_o.id, 'ship_dates_version', v_o.ship_dates_version,
                            'ship_confirmed_on', p_header_date);
end
$fn$;
revoke execute on function public.set_order_ship_dates_v1(uuid, uuid, integer, date, jsonb) from public, anon;
grant execute on function public.set_order_ship_dates_v1(uuid, uuid, integer, date, jsonb) to authenticated, service_role;

-- ── what the readers say ────────────────────────────────────────────────────────────────────────────────────────────
-- The two days of each line of revision [r] of order [o], by the line's identity: the day wanted (the revision's own
-- when it has one, else the line's) and the ship day (the order's own when it has one, else the line's), each with where
-- it comes from (`order`, `line`, `none`), and whether the ship day falls after the day wanted.
create or replace function public.customer_order_line_dates(o public.customer_orders, r public.customer_order_revisions)
returns jsonb language sql stable set search_path = public as $fn$
  with ship as (
    select s.line_id, s.ship_confirmed_on from public.customer_order_ship_dates s
     where s.order_id = o.id and s.workspace_id = o.workspace_id
  ), head as (
    select (select h.ship_confirmed_on from ship h where h.line_id = '') as day
  ), lines as (
    select e ->> 'line_id' as line_id,
           coalesce(r.requested_on, public.document_day(e ->> 'requested_on')) as wanted,
           case when r.requested_on is not null then 'order'
                when public.document_day(e ->> 'requested_on') is not null then 'line' else 'none' end as wanted_source,
           coalesce(h.day, (select s.ship_confirmed_on from ship s where s.line_id = e ->> 'line_id')) as ships,
           case when h.day is not null then 'order'
                when exists (select 1 from ship s where s.line_id = e ->> 'line_id') then 'line' else 'none' end as ship_source
      from jsonb_array_elements(case when jsonb_typeof(r.lines) = 'array' then r.lines else '[]'::jsonb end) e
     cross join head h
     where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null
  )
  select coalesce(jsonb_object_agg(l.line_id, jsonb_build_object(
           'requested_on', l.wanted, 'requested_source', l.wanted_source,
           'ship_confirmed_on', l.ships, 'ship_source', l.ship_source,
           'late_vs_requested', coalesce(l.ships > l.wanted, false))), '{}'::jsonb)
    from lines l;
$fn$;
revoke execute on function public.customer_order_line_dates(public.customer_orders, public.customer_order_revisions)
  from public, anon, authenticated;

-- Whether order [o] is late: goods are left to deliver on a line of its revision in force whose day (the ship day
-- promised, else the day wanted; the order's own before the line's) is before the business's today.
create or replace function public.customer_order_late(o public.customer_orders)
returns boolean language sql stable set search_path = public as $fn$
  select o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
    select 1 from public.customer_order_revisions r
     cross join lateral jsonb_array_elements(r.lines) e
     where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
       and e ->> 'supply' = 'goods'
       and (e ->> 'quantity')::numeric > coalesce((
             select g.delivered from public.goods_delivered(o.workspace_id, 'order', o.id) g
              where g.line_id::text = e ->> 'line_id'), 0)
       and coalesce(
             (select s.ship_confirmed_on from public.customer_order_ship_dates s where s.order_id = o.id and s.line_id = ''),
             (select s.ship_confirmed_on from public.customer_order_ship_dates s
               where s.order_id = o.id and s.line_id = e ->> 'line_id'),
             r.requested_on,
             public.document_day(e ->> 'requested_on')) < public.workspace_today(o.workspace_id));
$fn$;
revoke execute on function public.customer_order_late(public.customer_orders) from public, anon, authenticated;

-- The order [o] as its readers answer it, now with each revision's line days (`line_dates`), the order's ship day and
-- the version a change of it names, and whether it is late. Restated whole: a third patch of its body since 1243 would
-- be one too many to read.
-- restates 1243
create or replace function public.customer_order_json(o public.customer_orders)
returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    -- what kind the order is, and the order or the project it names
    'order_type', o.order_type,
    'returns_order_id', o.returns_order_id,
    'returns_order_reference', (select r.reference from public.customer_orders r where r.id = o.returns_order_id),
    'project_id', o.project_id,
    'project_title', (select p.title from public.freelance_projects p
                       where p.workspace_id = o.workspace_id and p.id = o.project_id),
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    -- a confirmed order whose amendment is open: the confirmed revision still holds, the change waits
    'has_open_change', o.status = 'confirmed' and exists (
      select 1 from public.customer_order_revisions d where d.order_id = o.id and d.status = 'draft'),
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        'currency', public.customer_order_revision_currency(r),
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        -- each line's number by its identity (a confirmed revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line came from: its quote and the quote's own line, whatever the order's number
        'line_origins', public.customer_order_line_origins(o, r.lines),
        -- each line's day wanted and ship day, and where each comes from
        'line_dates', public.customer_order_line_dates(o, r),
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id),
    -- the payment of the order's invoice, read from it: none while there is no invoice
    'payment', public.customer_order_payment(o),
    -- the seller's ship day, moved without a revision, at the version a change names
    'ship_confirmed_on', (select s.ship_confirmed_on from public.customer_order_ship_dates s
                           where s.order_id = o.id and s.line_id = ''),
    'ship_dates_version', o.ship_dates_version,
    'late', public.customer_order_late(o),
    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) e
       where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
         and e ->> 'supply' = 'goods'
         and (e ->> 'quantity')::numeric > coalesce((
               select g.delivered from public.goods_delivered(o.workspace_id, 'order', o.id) g
                where g.line_id::text = e ->> 'line_id'), 0)));
$fn$;

revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

-- The list takes the late filter. Dropped first, as the save above.
drop function if exists public.customer_orders_v1(uuid, text, boolean, text);
-- the late orders only, when asked
-- restates 1242
create or replace function public.customer_orders_v1(p_workspace_id uuid, p_status text default null,
  p_counts boolean default false, p_type text default null, p_late boolean default false)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_orders jsonb;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  if p_status is not null and p_status not in ('draft', 'confirmed', 'invoiced', 'cancelled') then
    raise exception 'an order is draft, confirmed, invoiced or cancelled' using errcode = 'DKQ06', detail = 'status';
  end if;
  if p_type is not null and p_type not in ('sales', 'return', 'project', 'retail') then
    raise exception 'an order is a sales, return, project or retail order' using errcode = 'DKQ06', detail = 'order_type';
  end if;
  v_orders := coalesce((select jsonb_agg(public.customer_order_json(o) order by o.created_datetime desc, o.id)
                          from public.customer_orders o
                         where o.workspace_id = p_workspace_id and (p_status is null or o.status = p_status)
                           and (p_type is null or o.order_type = p_type)
                           -- goods left to deliver past their day
                           and (p_late is not true or public.customer_order_late(o))),
                       '[]'::jsonb);
  if p_counts is not true then
    return v_orders;
  end if;
  return jsonb_build_object('orders', v_orders, 'counts', (
    select jsonb_build_object(
             'draft', count(*) filter (where o.status = 'draft'),
             'confirmed', count(*) filter (where o.status = 'confirmed'),
             'invoiced', count(*) filter (where o.status = 'invoiced'),
             'cancelled', count(*) filter (where o.status = 'cancelled'))
      from public.customer_orders o
     where o.workspace_id = p_workspace_id and (p_type is null or o.order_type = p_type)));
end;
$fn$;
revoke execute on function public.customer_orders_v1(uuid, text, boolean, text, boolean) from public, anon;
grant execute on function public.customer_orders_v1(uuid, text, boolean, text, boolean) to authenticated, service_role;

-- ── the anchored changes ────────────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- the line cleaner: a line may say the day it is wanted by
  v_def := pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_service is not null and v_supply = 'goods' then v_missing := v_missing || (v_pre || 'service'); end if;
$o$,
    $n$  if v_service is not null and v_supply = 'goods' then v_missing := v_missing || (v_pre || 'service'); end if;
  -- the day the line is wanted by, a calendar day; the document's save judges it against the document's date
  if coalesce(btrim(p_line ->> 'requested_on'), '') <> '' and public.document_day(p_line ->> 'requested_on') is null then
    v_missing := v_missing || (v_pre || 'requested_on');
  end if;
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'line_no', nullif(btrim(coalesce(p_line ->> 'line_no', '')), ''))));
$o$,
    $n$    'line_no', nullif(btrim(coalesce(p_line ->> 'line_no', '')), ''),
    'requested_on', public.document_day(p_line ->> 'requested_on'))));
$n$);
  if v_def is null then raise exception '1258: customer_quote_line_clean anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the order's save: the order's day replaces its lines', a line that sends none keeps its stored day
  v_def := pg_get_functiondef(
    'public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, '[]'::jsonb);
$o$,
    $n$    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, '[]'::jsonb);
    -- the order's day wanted replaces its lines' days
    v_lines := public.document_lines_dated(p_lines, v_lines, '[]'::jsonb, p_requested_on, v_on);
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, v_rev.lines);
$o$,
    $n$    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, v_rev.lines);
    -- the order's day wanted replaces its lines' days; a line that sends none keeps the one stored for it
    v_lines := public.document_lines_dated(p_lines, v_lines, v_rev.lines, p_requested_on, v_on);
$n$);
  if v_def is null then raise exception '1258: save_customer_order_draft_v1 anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the confirmation: an amendment that removed a line takes its ship day with it
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.confirm_customer_order_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$  update public.customer_orders set status = 'confirmed' where id = v_o.id;
$o$,
    $n$  update public.customer_orders set status = 'confirmed' where id = v_o.id;
  -- the ship days of lines the confirmed revision no longer has are gone; the order's own day stays
  delete from public.customer_order_ship_dates s
   where s.order_id = v_o.id and s.line_id <> ''
     and not exists (select 1 from jsonb_array_elements(v_rev.lines) e where e ->> 'line_id' = s.line_id);
$n$);
  if v_def is null then raise exception '1258: confirm_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the order made from a quote: the quote's day wanted and its lines' days, those not already past
  v_def := pg_get_functiondef('public.create_order_from_quote_v1(uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    (order_id, workspace_id, revision, ordered_on, buyer_reference, notes, lines, payment_term_profile_id, header)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes, public.customer_order_lines_from_quote(v_rev),
$o$,
    $n$    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id,
     header)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          -- the quote's day wanted, unless it is already past on the order's date
          (select d from (select public.document_day(v_rev.header ->> 'requested_on') d) x
            where x.d >= public.workspace_today(p_workspace_id)),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes,
          public.document_lines_past_dropped(public.customer_order_lines_from_quote(v_rev), public.workspace_today(p_workspace_id)),
$n$);
  if v_def is null then raise exception '1258: create_order_from_quote_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the quote's send freezes its header, its amendment carries it, its JSON says it
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.send_customer_quote_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$    'lines_input', v_rev.lines,
$o$,
    $n$    'lines_input', v_rev.lines,
    'header', v_rev.header,
$n$);
  if v_def is null then raise exception '1258: send_customer_quote_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_get_functiondef('public.amend_customer_quote_v1(uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    (quote_id, workspace_id, revision, issued_on, valid_until, buyer_reference, purchase_order, notes, lines, payment_term_profile_id)
$o$,
    $n$    (quote_id, workspace_id, revision, issued_on, valid_until, buyer_reference, purchase_order, notes, lines, payment_term_profile_id,
     header)
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_last.frozen -> 'lines_input', v_last.payment_term_profile_id)
$o$,
    $n$v_last.frozen -> 'lines_input', v_last.payment_term_profile_id,
          v_last.header)
$n$);
  if v_def is null then raise exception '1258: amend_customer_quote_v1 anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_quote_json(public.customer_quotes)'::regprocedure),
    $o$        'payment_term_profile_id', r.payment_term_profile_id,
$o$,
    $n$        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
$n$);
  if v_def is null then raise exception '1258: customer_quote_json anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the workspace export carries the ship days (as the orders, under exportData) ──
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_order_ship_dates', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1258);
