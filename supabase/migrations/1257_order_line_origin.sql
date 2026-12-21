-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no new parameter and no new command; each line of an order made from a quote carries the key `origin`, which the
--  save keeps for a line that does not send it; the order's JSON gains `line_origins` per revision. An app of the last
--  release saves its lines without `origin`, so every line keeps the quote line it came from, and reads the new key
--  without using it.)
--
-- The quote line each order line came from.
--
-- An order made from an accepted quote copies the quote's lines with their identities (1120), so an order line and
-- its quote line share a `line_id`. Until now that coincidence was the only link, and nothing kept it. From this file:
--
--   * create_order_from_quote_v1 writes on every line `origin` {kind: 'quote', id, revision, line_id}: the quote, its
--     accepted revision and the quote line, the shape of a source reference of a commercial line. It is the only
--     command that writes one.
--   * save_customer_order_draft_v1 keeps each line's origin by its identity. A line that sends no `origin` keeps the
--     one stored for its `line_id`; a line that sends one different from the stored one, or names a quote on a line
--     that had none (a new line, a new order), is refused (DKQ06 `line_<n>_origin`). A line removed takes its link
--     with it. An amendment copies the confirmed revision's lines as entered (`frozen.lines_input`), origins included,
--     and the confirmation freezes them there.
--   * The line numbers stay free within the rules of document_lines_numbered (1161): renumbering and reordering touch
--     neither `line_id` nor `origin`.
--   * customer_orders.origin_quote_id never changes once set (DKQ05).
--   * customer_order_json answers per revision `line_origins` {line_id: {kind, id, revision, line_id, inferred,
--     quote_reference, quote_line_no}}: the quote's number and the quote line's own number, read from the quote
--     revision the origin names. A confirmed revision's lines are the issuer's frozen ones, so the origins are given by
--     identity, as the line numbers are. An order made from a quote before this file carries no origin; its lines are
--     matched by identity in the accepted revision of its quote (`inferred`: true). No stored row is rewritten.
--
-- The quote-to-order link stays `customer_orders.origin_quote_id` (unique per quote, 1115) with the refusal of a
-- direct invoice of a quote whose order stands (1120): it already is the link a separate table would repeat.

-- ── the lines of a quote, each naming the quote line it is ──────────────────────────────────────────────────────────
-- The accepted revision's lines as an order takes them: each one with its origin.
create or replace function public.customer_order_lines_from_quote(p_rev public.customer_quote_revisions)
returns jsonb language sql immutable set search_path = public as $fn$
  select case when jsonb_typeof(p_rev.lines) <> 'array' then p_rev.lines else (
    select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object' and e ? 'line_id'
             then e || jsonb_build_object('origin', jsonb_build_object(
                    'kind', 'quote', 'id', p_rev.quote_id, 'revision', p_rev.revision, 'line_id', e ->> 'line_id'))
             else e end order by i), '[]'::jsonb)
      from jsonb_array_elements(p_rev.lines) with ordinality t(e, i)) end;
$fn$;
revoke execute on function public.customer_order_lines_from_quote(public.customer_quote_revisions)
  from public, anon, authenticated;

-- ── a saved line keeps its origin ───────────────────────────────────────────────────────────────────────────────────
-- The cleaned lines [p_lines] of a save, each with the origin stored for its identity in [p_stored]; [p_sent] are the
-- lines as sent, in the same order (the cleaner keeps it), read only for an `origin` they name.
create or replace function public.customer_order_line_origins_kept(p_sent jsonb, p_lines jsonb, p_stored jsonb)
returns jsonb language plpgsql immutable set search_path = public as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  v_bad text[] := '{}';
  v_line jsonb;
  v_idx bigint;
  v_sent jsonb;
  v_had jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_had := null;
    select nullif(s -> 'origin', 'null'::jsonb) into v_had
      from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
     where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
     limit 1;
    v_sent := p_sent -> (v_idx::integer - 1);
    -- a line that says nothing of its origin keeps the stored one, so an app that does not know the key loses no link;
    -- a line that names one must name exactly the stored one: only the order made from a quote writes it
    if jsonb_typeof(v_sent) = 'object' and v_sent ? 'origin'
       and nullif(v_sent -> 'origin', 'null'::jsonb) is distinct from v_had then
      v_bad := v_bad || ('line_' || v_idx || '_origin');
    end if;
    v_out := v_out || jsonb_build_array(case when v_had is null then v_line
                                             else v_line || jsonb_build_object('origin', v_had) end);
  end loop;
  if cardinality(v_bad) > 0 then
    raise exception 'a line keeps the quote line it came from' using errcode = 'DKQ06',
      detail = array_to_string(v_bad, ',');
  end if;
  return v_out;
end
$fn$;
revoke execute on function public.customer_order_line_origins_kept(jsonb, jsonb, jsonb) from public, anon, authenticated;

-- ── where each line came from, as a reader shows it ─────────────────────────────────────────────────────────────────
-- The origin of each line of [p_lines] (a revision of order [o]) by its identity, with the quote's number and the
-- quote line's own number. A line without an origin of an order made from a quote is looked up by its identity in the
-- accepted revision of that quote: an order made before the lines named their origin.
create or replace function public.customer_order_line_origins(o public.customer_orders, p_lines jsonb)
returns jsonb language sql stable set search_path = public as $fn$
  with lines as (
    select e ->> 'line_id' as line_id, nullif(e -> 'origin', 'null'::jsonb) as origin
      from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
     where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null
  ), accepted as (
    select r.quote_id, r.revision, r.lines
      from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id
     where d.quote_id = o.origin_quote_id and d.decision = 'accepted' and jsonb_typeof(r.lines) = 'array'
  ), named as (
    select l.line_id, (l.origin ->> 'id')::uuid as quote_id, (l.origin ->> 'revision')::integer as revision,
           l.origin ->> 'line_id' as quote_line_id, false as inferred
      from lines l
     where l.origin ->> 'kind' = 'quote'
    union all
    select l.line_id, a.quote_id, a.revision, l.line_id, true
      from lines l cross join accepted a
     where l.origin is null
       and exists (select 1 from jsonb_array_elements(a.lines) q where q ->> 'line_id' = l.line_id)
  )
  select coalesce(jsonb_object_agg(n.line_id, jsonb_build_object(
           'kind', 'quote', 'id', n.quote_id, 'revision', n.revision, 'line_id', n.quote_line_id,
           'inferred', n.inferred, 'quote_reference', q.reference,
           'quote_line_no', public.document_line_numbers(qr.lines) ->> n.quote_line_id)), '{}'::jsonb)
    from named n
    left join public.customer_quotes q on q.id = n.quote_id and q.workspace_id = o.workspace_id
    left join public.customer_quote_revisions qr
      on qr.quote_id = n.quote_id and qr.revision = n.revision and qr.workspace_id = o.workspace_id;
$fn$;
revoke execute on function public.customer_order_line_origins(public.customer_orders, jsonb)
  from public, anon, authenticated;

-- ── the order made from a quote: every line names its quote line ────────────────────────────────────────────────────
-- restates 1122 (from its snapshot, which carries the patches of 1243 and 1248): the one change is the lines, each
-- with its origin (customer_order_lines_from_quote)
create or replace function public.create_order_from_quote_v1(p_workspace_id uuid, p_quote_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_o public.customer_orders;
  v_new public.customer_order_revisions;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  -- the quote row is the lock: two requests for the same quote meet here
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_o from public.customer_orders o where o.origin_quote_id = v_q.id;
  if v_o.id is not null then
    return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'replayed', true);
  end if;
  if v_q.status <> 'accepted' then
    raise exception 'only an accepted quote becomes an order' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id)
     or exists (select 1 from public.standalone_invoice_drafts d
                 where d.origin_quote_id = v_q.id and d.status = 'issued') then
    raise exception 'this quote was already invoiced' using errcode = 'DKQ03';
  end if;
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  insert into public.customer_orders (workspace_id, subject_member_id, origin_quote_id)
  values (p_workspace_id, v_q.subject_member_id, v_q.id)
  returning * into v_o;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, buyer_reference, notes, lines, payment_term_profile_id, header)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes, public.customer_order_lines_from_quote(v_rev),
          v_rev.payment_term_profile_id,
          public.customer_order_header_defaults(p_workspace_id, v_q.subject_member_id)
            || jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)))
  returning * into v_new;
  insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
  select p_workspace_id, 'order', d.prefix, d.date_part, d.reset
    from public.number_sequence_defaults('order') d
  on conflict (workspace_id, journal) do nothing;
  return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'revision', v_new.revision,
                            'version', v_new.draft_version, 'replayed', false);
end
$fn$;
revoke execute on function public.create_order_from_quote_v1(uuid, uuid) from public, anon;
grant execute on function public.create_order_from_quote_v1(uuid, uuid) to authenticated;

-- ── the order keeps its quote ───────────────────────────────────────────────────────────────────────────────────────
create or replace function public.customer_order_origin_kept() returns trigger
language plpgsql set search_path = public as $fn$
begin
  if old.origin_quote_id is not null and new.origin_quote_id is distinct from old.origin_quote_id then
    raise exception 'an order keeps the quote it was made from' using errcode = 'DKQ05';
  end if;
  return new;
end
$fn$;
revoke execute on function public.customer_order_origin_kept() from public, anon, authenticated;

create trigger customer_orders_origin_kept before update of origin_quote_id on public.customer_orders
  for each row execute function public.customer_order_origin_kept();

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
  -- the save: a new order's lines come from no quote, a draft's lines keep the origin stored for their identity
  v_def := pg_get_functiondef(
    'public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb);
$o$,
    $n$    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb);
    -- a new order's lines come from no quote line
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, '[]'::jsonb);
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_rev.lines);
$o$,
    $n$    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_rev.lines);
    -- each line keeps the quote line it came from, by its identity, whatever its number or place
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, v_rev.lines);
$n$);
  if v_def is null then raise exception '1257: save_customer_order_draft_v1 anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the order's JSON: each revision's line origins by identity, beside its line numbers
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$        'line_numbers', public.document_line_numbers(r.lines),
$o$,
    $n$        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line came from: its quote and the quote's own line, whatever the order's number
        'line_origins', public.customer_order_line_origins(o, r.lines),
$n$);
  if v_def is null then raise exception '1257: customer_order_json anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1257);
