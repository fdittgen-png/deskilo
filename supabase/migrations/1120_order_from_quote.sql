-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new command; anchored patches of prepare_quote_conversion_v1, convert_customer_quote_v1 and customer_quote_json;
--  customer_order_json restated with the quote's reference; an app of the last release never asks for an order and
--  reads no new key)
--
-- #4623 SO2 -- an accepted quote becomes an order.
--   * create_order_from_quote_v1 makes the order of an ACCEPTED quote: its customer, the accepted revision's lines with
--     their line identities, the customer's reference (the quote's purchase order, else its buyer reference) and the
--     notes, as a draft the issuer completes and confirms. The order names its quote; the quote names its order.
--   * One quote, at most one order (customer_orders_one_per_quote): a second request, from another person or after a
--     lost answer, answers the order that exists and makes nothing.
--   * A quote with an order that stands (not cancelled) is no longer invoiced directly: its invoice comes from the
--     order (SO3). A quote whose order was cancelled is invoiced as before. The quote stays `accepted` until its order
--     is invoiced.
--   * With the feature off nothing changes: the command refuses (DKQ10) and a quote converts as before.

-- ── the command ────────────────────────────────────────────────────────────────────────────────────────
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
    (order_id, workspace_id, revision, ordered_on, buyer_reference, notes, lines)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes, v_rev.lines)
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

-- ── the order names its quote ──────────────────────────────────────────────────────────────────────────
-- restates 1115: one line is added (origin_quote_reference), the rest is unchanged
create or replace function public.customer_order_json(o public.customer_orders) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb));
$fn$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

-- ── the anchored patches ───────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1120: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text;
  v_guard constant text :=
       E'    raise exception ''only an accepted quote is converted'' using errcode = ''DKQ03'';\n  end if;\n'
    || E'  -- #4623: a quote with an order that stands is invoiced from its order\n'
    || E'  if exists (select 1 from public.customer_orders o\n'
    || E'              where o.origin_quote_id = v_q.id and o.status <> ''cancelled'') then\n'
    || E'    raise exception ''this quote has an order: invoice the order'' using errcode = ''DKQ03'';\n'
    || E'  end if;\n';
begin
  -- prepare_quote_conversion_v1 (0828, 1114) and convert_customer_quote_v1 (0828): refused once an order stands
  v_def := pg_get_functiondef('public.prepare_quote_conversion_v1(uuid,uuid,date,date)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'    raise exception ''only an accepted quote is converted'' using errcode = ''DKQ03'';\n  end if;\n',
    v_guard, 'the accepted check of the preparation');
  execute v_def;

  v_def := pg_get_functiondef('public.convert_customer_quote_v1(uuid,uuid,integer,uuid,text)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'    raise exception ''only an accepted quote is converted'' using errcode = ''DKQ03'';\n  end if;\n',
    v_guard, 'the accepted check of the conversion');
  execute v_def;

  -- customer_quote_json (0828, 1114): the quote names its order
  v_def := pg_get_functiondef('public.customer_quote_json(public.customer_quotes)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'    ''conversion'', (select jsonb_build_object(''invoice_id'', c.invoice_id, ''converted_at'', c.converted_at)\n',
    E'    ''order'', (select jsonb_build_object(''order_id'', o.id, ''reference'', o.reference, ''status'', o.status)\n'
    || E'      from public.customer_orders o where o.origin_quote_id = q.id),\n'
    || E'    ''conversion'', (select jsonb_build_object(''invoice_id'', c.invoice_id, ''converted_at'', c.converted_at)\n',
    'the conversion field');
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1120);
