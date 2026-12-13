-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an app of the last release saves its lines without numbers and the server numbers them 0010, 0020, ... in the order
-- sent; it reads the new line_no and line_numbers members without using them)
--
-- 1161 (#4996, scopes 2 and 3) -- the lines of a quotation and of a sales order carry a line number.
--
--   A line number is the digit string as typed or given (`0010`, `007`: leading zeros kept), one to four digits worth
--   1 to 9999. Sorting and uniqueness read its numeric value: `007` and `0007` are one number, and a document never
--   holds it twice. The app gives the numbers (the business's step, `quotes.line_number_step`, 10 by default: 0010,
--   0020, ...; the midpoint between two lines for an insert or a move; Renumber) by the rules of
--   lib/features/money/domain/line_numbering.dart; the server holds the format and the uniqueness:
--
--   * customer_quote_line_clean keeps the `line_no` a line brings (trimmed text);
--   * document_lines_numbered(workspace, lines) refuses a number that is not digits (DKQ06 `line_<n>_line_no_digits`),
--     not 1 to 9999 in four digits at most (`line_<n>_line_no_range`) or already held by another line of the document
--     (`line_<n>_line_no_taken`, compared by value); a line without one (an app that does not number lines) takes the
--     highest number plus the step; it answers the lines in the order of their numbers;
--   * a BEFORE INSERT OR UPDATE OF lines trigger on customer_quote_revisions and customer_order_revisions runs it, so
--     every command that writes lines (a saved draft, an amendment, the order made from a quote) is held by it. The
--     order made from an accepted quote copies the quote's lines: it keeps their numbers.
--   * customer_quote_json and customer_order_json answer each revision's `line_numbers` ({line_id: line_no}): a sent
--     or confirmed revision shows the lines the issuer froze, which carry no number of their own.
--
--   Every revision written before this file has its lines numbered step, 2 x step, ... in their current order (the
--   triggers stood down for it: a sent or confirmed revision is otherwise frozen). Its frozen snapshot is left as sent.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('quotes.line_number_step', 'int', '10'::jsonb, 1, 99, '', 'billing', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'quote and order line numbers (#4996)', 'The gap between two line numbers of a quotation or a sales order: a new document numbers its lines this step, twice it and so on (0010, 0020 with 10), a line added at the end takes the last number plus this step, and Renumber sets every line back to that series.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- restates 0996
create or replace function public.customer_quote_line_clean(p_line jsonb, p_index integer)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_missing text[] := '{}';
  v_pre text := 'line_' || p_index || '_';
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
  v_desc text := btrim(coalesce(p_line ->> 'description', ''));
  v_qty text := btrim(coalesce(p_line ->> 'quantity', ''));
  v_price text := btrim(coalesce(p_line ->> 'unit_price', ''));
  v_base text := btrim(coalesce(nullif(p_line ->> 'base_quantity', ''), '1'));
  v_basis text := coalesce(nullif(p_line ->> 'basis', ''), 'net');
  v_supply text := coalesce(p_line ->> 'supply', '');
  v_unit jsonb := coalesce(p_line -> 'unit', '{}'::jsonb);
  v_line_id uuid;
  v_rate uuid;
  v_service uuid;
begin
  if p_line is null or jsonb_typeof(p_line) <> 'object' then
    return jsonb_build_object('line', null, 'missing', to_jsonb(array[v_pre || 'shape']));
  end if;
  if v_desc = '' or char_length(v_desc) > 300 then v_missing := v_missing || (v_pre || 'description'); end if;
  if v_qty !~ v_dec or v_qty::numeric <= 0 then v_missing := v_missing || (v_pre || 'quantity'); end if;
  if v_price !~ v_dec then v_missing := v_missing || (v_pre || 'unit_price'); end if;
  if v_base !~ v_dec or v_base::numeric <= 0 then v_missing := v_missing || (v_pre || 'base_quantity'); end if;
  if v_basis not in ('net', 'gross') then v_missing := v_missing || (v_pre || 'basis'); end if;
  if v_supply not in ('general', 'property', 'goods') then v_missing := v_missing || (v_pre || 'supply'); end if;
  -- #4433: a goods line names its stock item (and its variant); what is on hand is read when it is invoiced
  if v_supply = 'goods' and coalesce(p_line ->> 'item_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'item');
  end if;
  if v_supply = 'goods' and nullif(p_line ->> 'variant_id', '') is not null
     and (p_line ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'variant');
  end if;
  if btrim(coalesce(v_unit ->> 'code', '')) = '' or char_length(v_unit ->> 'code') > 20
     or btrim(coalesce(v_unit ->> 'label', '')) = '' or char_length(v_unit ->> 'label') > 20
     or (coalesce(v_unit ->> 'un_ece_code', '') <> '' and (v_unit ->> 'un_ece_code') !~ '^[A-Z0-9]{2,3}$') then
    v_missing := v_missing || (v_pre || 'unit');
  end if;
  if p_line ->> 'line_id' is null then v_line_id := gen_random_uuid();
  elsif (p_line ->> 'line_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_line_id := (p_line ->> 'line_id')::uuid;
  else v_line_id := null; v_missing := v_missing || (v_pre || 'line_id'); end if;
  if nullif(p_line ->> 'vat_rate_id', '') is null then v_rate := null;
  elsif (p_line ->> 'vat_rate_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_rate := (p_line ->> 'vat_rate_id')::uuid;
  else v_missing := v_missing || (v_pre || 'vat_rate'); end if;
  -- #4510: a line may name the catalogue service it was picked from (its own, never goods); the business's catalogue is read when the draft is saved
  if nullif(p_line ->> 'service_id', '') is null then v_service := null;
  elsif (p_line ->> 'service_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_service := (p_line ->> 'service_id')::uuid;
  else v_missing := v_missing || (v_pre || 'service'); end if;
  if v_service is not null and v_supply = 'goods' then v_missing := v_missing || (v_pre || 'service'); end if;
  if cardinality(v_missing) > 0 then
    return jsonb_build_object('line', null, 'missing', to_jsonb(v_missing));
  end if;
  return jsonb_build_object('missing', '[]'::jsonb, 'line', jsonb_strip_nulls(jsonb_build_object(
    'line_id', v_line_id, 'description', v_desc, 'quantity', trim_scale(v_qty::numeric)::text,
    'unit_price', trim_scale(v_price::numeric)::text, 'base_quantity', trim_scale(v_base::numeric)::text,
    'basis', v_basis, 'supply', v_supply,
    'unit', jsonb_build_object('code', btrim(v_unit ->> 'code'), 'label', btrim(v_unit ->> 'label'),
                               'un_ece_code', coalesce(v_unit ->> 'un_ece_code', '')),
    'vat_rate_id', v_rate,
    'service_id', v_service,
    'item_id', case when v_supply = 'goods' then p_line ->> 'item_id' end,
    'variant_id', case when v_supply = 'goods' then nullif(p_line ->> 'variant_id', '') end,
    -- #4996: the line number as typed or given, kept as text; document_lines_numbered judges it
    'line_no', nullif(btrim(coalesce(p_line ->> 'line_no', '')), ''))));
end
$fn$;
revoke execute on function public.customer_quote_line_clean(jsonb, integer) from public, anon, authenticated;

-- The lines of one document, numbered and checked (see the header); the lines in the order of their numbers.
create or replace function public.document_lines_numbered(p_workspace_id uuid, p_lines jsonb)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_step integer;
  v_seen integer[] := '{}';
  v_max integer := 0;
  v_out jsonb := '[]'::jsonb;
  v_one jsonb;
  v_idx bigint;
  v_no text;
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' then return p_lines; end if;
  for v_one, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    continue when jsonb_typeof(v_one) <> 'object';
    v_no := btrim(coalesce(v_one ->> 'line_no', ''));
    continue when v_no = '';
    if v_no !~ '^[0-9]+$' then
      raise exception 'a line number has digits only' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_digits';
    end if;
    if char_length(v_no) > 4 or v_no::integer < 1 then
      raise exception 'a line number is 1 to 9999' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_range';
    end if;
    if v_no::integer = any (v_seen) then
      raise exception 'the line number is taken' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_taken';
    end if;
    v_seen := v_seen || v_no::integer;
    v_max := greatest(v_max, v_no::integer);
  end loop;
  for v_one, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    if jsonb_typeof(v_one) = 'object' then
      v_no := btrim(coalesce(v_one ->> 'line_no', ''));
      if v_no = '' then
        -- the step is read only for a line that brings no number: a revision whose lines all carry one, or that has
        -- none, reads no setting (setting_value refuses a signed-in caller of another business)
        v_step := coalesce(v_step, (public.setting_value(p_workspace_id, 'quotes.line_number_step') #>> '{}')::integer, 10);
        v_max := v_max + v_step;
        if v_max > 9999 then
          raise exception 'no line number is left' using errcode = 'DKQ06', detail = 'line_' || v_idx || '_line_no_range';
        end if;
        v_no := lpad(v_max::text, 4, '0');
      end if;
      v_one := v_one || jsonb_build_object('line_no', v_no);
    end if;
    v_out := v_out || jsonb_build_array(v_one);
  end loop;
  return (select coalesce(jsonb_agg(e order by coalesce((e ->> 'line_no')::integer, 10000), i), '[]'::jsonb)
            from jsonb_array_elements(v_out) with ordinality t(e, i));
end
$fn$;
revoke execute on function public.document_lines_numbered(uuid, jsonb) from public, anon, authenticated;

-- Each line's number by its identity, for a reader that shows frozen lines.
create or replace function public.document_line_numbers(p_lines jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select coalesce(jsonb_object_agg(e ->> 'line_id', e ->> 'line_no'), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   where jsonb_typeof(e) = 'object' and e ? 'line_id' and e ? 'line_no';
$fn$;
revoke execute on function public.document_line_numbers(jsonb) from public, anon, authenticated;

create or replace function public.document_revision_lines_numbered() returns trigger
language plpgsql set search_path = public as $fn$
begin
  new.lines := public.document_lines_numbered(new.workspace_id, new.lines);
  return new;
end
$fn$;
revoke execute on function public.document_revision_lines_numbered() from public, anon, authenticated;

-- BEGIN BACKFILL 1161: every revision's lines numbered step, 2 x step, ... in their current order
alter table public.customer_quote_revisions disable trigger user;
alter table public.customer_order_revisions disable trigger user;
update public.customer_quote_revisions r
   set lines = (select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object'
                  then e || jsonb_build_object('line_no', lpad((i * s.step)::text, 4, '0')) else e end order by i), '[]'::jsonb)
                  from jsonb_array_elements(r.lines) with ordinality t(e, i),
                       lateral (select coalesce((public.setting_value(r.workspace_id, 'quotes.line_number_step') #>> '{}')::integer, 10) as step) s)
 where jsonb_typeof(r.lines) = 'array'
   and exists (select 1 from jsonb_array_elements(r.lines) e where jsonb_typeof(e) = 'object' and not e ? 'line_no');
update public.customer_order_revisions r
   set lines = (select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object'
                  then e || jsonb_build_object('line_no', lpad((i * s.step)::text, 4, '0')) else e end order by i), '[]'::jsonb)
                  from jsonb_array_elements(r.lines) with ordinality t(e, i),
                       lateral (select coalesce((public.setting_value(r.workspace_id, 'quotes.line_number_step') #>> '{}')::integer, 10) as step) s)
 where jsonb_typeof(r.lines) = 'array'
   and exists (select 1 from jsonb_array_elements(r.lines) e where jsonb_typeof(e) = 'object' and not e ? 'line_no');
alter table public.customer_quote_revisions enable trigger user;
alter table public.customer_order_revisions enable trigger user;
-- END BACKFILL 1161

create trigger customer_quote_revisions_line_numbers before insert or update of lines on public.customer_quote_revisions
  for each row execute function public.document_revision_lines_numbered();
create trigger customer_order_revisions_line_numbers before insert or update of lines on public.customer_order_revisions
  for each row execute function public.document_revision_lines_numbered();

-- restates 0828
create or replace function public.customer_quote_json(q public.customer_quotes)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'quote_id', q.id, 'subject_id', q.subject_member_id, 'reference', q.reference, 'status', q.status,
    -- derived, never stored: an unaccepted offer past its validity on the business clock
    'expired', q.status = 'sent' and not exists (
      select 1 from public.customer_quote_revisions r
       where r.quote_id = q.id and r.status = 'sent' and r.superseded_at is null
         and r.valid_until >= public.workspace_today(q.workspace_id)),
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'issued_on', r.issued_on, 'valid_until', r.valid_until,
        'buyer_reference', r.buyer_reference, 'purchase_order', r.purchase_order, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'lines', case when r.status = 'sent' then r.frozen -> 'lines' else r.lines end,
        -- #4996: each line's number by its identity (a sent revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        'totals', case when r.status = 'sent' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'sent_at', r.sent_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_quote_revisions r where r.quote_id = q.id), '[]'::jsonb),
    'decision', (select jsonb_build_object(
        'decision', d.decision, 'revision', r.revision, 'decided_on', d.decided_on,
        'source', d.source, 'evidence', d.evidence, 'recorded_at', d.recorded_at,
        'recorded_by_issuer', true)
      from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = q.id),
    'order', (select jsonb_build_object('order_id', o.id, 'reference', o.reference, 'status', o.status)
      from public.customer_orders o where o.origin_quote_id = q.id),
    'conversion', (select jsonb_build_object('invoice_id', c.invoice_id, 'converted_at', c.converted_at)
      from public.customer_quote_conversions c where c.quote_id = q.id));
$fn$;
revoke execute on function public.customer_quote_json(public.customer_quotes) from public, anon, authenticated;

-- restates 1125
create or replace function public.customer_order_json(o public.customer_orders)
returns jsonb language sql stable security definer set search_path = public as $fn$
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
        'payment_term_profile_id', r.payment_term_profile_id,
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        -- #4996: each line's number by its identity (a confirmed revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id),
    'goods_to_deliver', o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) e
       where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
         and e ->> 'supply' = 'goods'
         and (e ->> 'quantity')::numeric > coalesce((
               select g.delivered from public.goods_delivered(o.workspace_id, 'order', o.id) g
                where g.line_id::text = e ->> 'line_id'), 0)));
$fn$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1161);
