-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new column, new functions, a new feature row and a new receipt kind; no stored value moves)
--
-- #4558 (A1) -- an issued invoice without a month is corrected by a credit note. Until now it could only be marked
-- erroneous (`void_invoice`), and a customer credit note arose only from a monthly invoice whose credits exceed its
-- charges.
--
--   * `issue_invoice_credit_note_v1(workspace, invoice, request, lines)` issues a credit note of an issued standalone
--     invoice (one converted from a quote included) that is not marked erroneous and is not a credit note itself. Each
--     named line is one of the invoice's lines (its `commercial.line_id`), credited for at most its quantity less what
--     the live credit notes of the invoice took from it before.
--   * The credit note is an invoice of its own: standalone, `full`, a negative total, and `credit_of_invoice_id`
--     naming the invoice it credits. It takes the series the owner set up for credit notes when there is one, else the
--     invoice series (the rule of 0407). Its parties, tax point, rates and categories are the invoice's as issued; each
--     line is the original line at the credited quantity, computed by the line rule of the issuer
--     (`standalone_invoice_line_v1`) and negated, and keeps the line it credits (`commercial.credits_line_id`). The
--     credit that takes a line's last quantity takes exactly what is left of its amounts, so the credits of a line add
--     up to the line. The signature is algorithm 7 over the same facts `verify_invoice_signature` reads.
--   * Goods credited come back (`invoice_credit_goods_return`) the way marking the invoice erroneous brings them back
--     (0975): `return_in` from the customer to the place they left, with their lot and the pieces still at the customer,
--     linked to the credit note and its line, recorded as one return (`stock_returns`) and one reversal per sale
--     (`stock_reversals`), in the items-then-sales lock order. A line's sale is brought back as far as the credited
--     share of it is not back yet: goods the customer already returned through the stock door, or that a void brought
--     back, are not returned twice, and the credit note then refunds the money only.
--   * A replay of the same request answers the same credit note (`financial_command_receipts`, kind
--     `invoice_credit_note`, the credited invoice as its subject).
--   * The feature `invoiceCreditNotes` (under `standaloneInvoicing`, off) gates it.
-- Refusals: DKI01 with the missing fact (`invoice_feature_disabled`, `request_id_required`, `not_creditable`, `lines`,
-- `lines_too_many`, `line_<n>_unknown`, `line_<n>_quantity`, `line_<n>_quantity_over`), DKI03 for an invoice marked
-- erroneous, DKI04 (`credited`) when an invoice a live credit note cites is to be marked erroneous; any other invoice
-- is marked erroneous as before.

-- ── 1. the feature ──────────────────────────────────────────────────────────
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('invoiceCreditNotes', 'standaloneInvoicing', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── 2. the credit note names the invoice it credits ─────────────────────────
-- audience: all row readers (whoever reads an invoice reads which invoice a credit note credits, as it reads its lines)
alter table public.invoices add column if not exists credit_of_invoice_id uuid;
alter table public.invoices drop constraint if exists invoices_credit_of_same_workspace;
alter table public.invoices add constraint invoices_credit_of_same_workspace
  foreign key (workspace_id, credit_of_invoice_id) references public.invoices (workspace_id, id) on delete restrict;
create index if not exists invoices_credit_of_idx on public.invoices (workspace_id, credit_of_invoice_id)
  where credit_of_invoice_id is not null;

-- ── 3. a replay answers the same credit note ────────────────────────────────
alter table public.financial_command_receipts drop constraint financial_command_receipts_kind_check;
alter table public.financial_command_receipts add constraint financial_command_receipts_kind_check
  check (command_kind = any (array['invoice_issue', 'invoice_create', 'invoice_replace', 'settle_invoices', 'invoice_void',
                                   'refund', 'standalone_invoice_issue', 'invoice_credit_note']));
alter table public.financial_command_receipts drop constraint financial_command_receipts_applied_check;
alter table public.financial_command_receipts add constraint financial_command_receipts_applied_check
  check (state <> 'applied'
         or (command_kind = any (array['invoice_issue', 'invoice_create', 'invoice_replace', 'settle_invoices',
                                       'standalone_invoice_issue', 'invoice_credit_note'])) = (invoice_id is not null));
-- the subject check is unchanged: a credit note's receipt names the credited invoice as its subject, as a void's does

-- ── 4. the goods a credit note brings back ─────────────────────────────────
-- For each goods line of credit note [p_credit_id], the share of the credited line's sale that is not back yet:
-- (credited so far / line quantity) x sold, less what was reversed on the sale before, taken sale by sale.
create or replace function public.invoice_credit_goods_return(
  p_workspace_id uuid, p_actor uuid, p_invoice_id uuid, p_credit_id uuid)
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_credit public.invoices;
  v_invoice public.invoices;
  v_tags boolean := public.feature_effective(p_workspace_id, 'stockTags');
  v_return uuid := md5('invoice_credit_return:' || p_credit_id::text)::uuid;
  v_lines jsonb := '[]'::jsonb;
  v_sources jsonb := '[]'::jsonb;
  v_moved jsonb;
  v_no integer := 0;
  c jsonb;
  m record;
  v_line text;
  v_qty numeric;
  v_credited numeric;
  v_sold numeric;
  v_reversed numeric;
  v_left numeric;
  v_take numeric;
  v_units jsonb;
begin
  select * into v_credit from public.invoices where id = p_credit_id and workspace_id = p_workspace_id;
  select * into v_invoice from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if not exists (select 1 from jsonb_array_elements(v_credit.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  -- the items, then the sales, each in id order: the order a return by the stock door and a void take them in
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select x.item_id from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id
                     and x.reason = 'sale' and x.invoice_line_id is not null)
   order by s.id for update;
  perform 1 from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id
     and x.reason = 'sale' and x.invoice_line_id is not null
   order by x.id for update;
  for c in select e from jsonb_array_elements(v_credit.lines) e where e ->> 'supply' = 'goods' loop
    v_line := c #>> '{commercial,credits_line_id}';
    select (l #>> '{commercial,quantity}')::numeric into v_qty
      from jsonb_array_elements(v_invoice.lines) l where l #>> '{commercial,line_id}' = v_line;
    -- what the live credit notes of the invoice credited on this line, this one included
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) into v_credited
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and cl #>> '{commercial,credits_line_id}' = v_line;
    select coalesce(sum(x.quantity), 0),
           coalesce(sum((select sum(r.quantity) from public.stock_reversals r
                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id)), 0)
      into v_sold, v_reversed
      from public.stock_movements x
     where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id
       and x.reason = 'sale' and x.invoice_line_id::text = v_line;
    v_left := least(v_sold, v_sold * v_credited / v_qty) - v_reversed;
    continue when v_left <= 0;
    for m in
      select x.*, x.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id), 0) as still_out
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id
         and x.reason = 'sale' and x.invoice_line_id::text = v_line
       order by x.request_id, x.line_no, x.part
    loop
      exit when v_left <= 0;
      continue when m.still_out <= 0;
      v_take := least(m.still_out, v_left);
      v_units := null;
      if v_tags and exists (select 1 from public.stock_movement_units mu where mu.movement_id = m.id) then
        -- pieces come back whole: the ones of this sale still at the customer, in id order
        v_take := floor(v_take);
        continue when v_take <= 0;
        select jsonb_agg(jsonb_build_object('piece_id', u.unit_id) order by u.unit_id) into v_units
          from (select mu.unit_id from public.stock_movement_units mu
                  join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id
                 where mu.movement_id = m.id and tu.location_id = m.to_location_id
                 order by mu.unit_id limit v_take::integer) u;
        continue when v_units is null;
        v_take := jsonb_array_length(v_units);
      end if;
      v_no := v_no + 1;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
        'from', m.to_location_id, 'to', m.from_location_id,
        'quantity', trim_scale(v_take)::text, 'line_no', v_no, 'expired_ack', true,
        'invoice_line_id', c #>> '{commercial,line_id}', 'units', v_units)));
      v_sources := v_sources || jsonb_build_array(jsonb_build_object(
        'line_no', v_no, 'source', m.id, 'quantity', trim_scale(v_take)::text));
      v_left := v_left - v_take;
    end loop;
  end loop;
  if v_no = 0 then
    return 0;
  end if;
  perform set_config('deskilo.invoice_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, p_actor, v_return,
    v_lines, 'return_in', now(), jsonb_build_object('invoice_id', p_credit_id), 'return');
  perform set_config('deskilo.invoice_links', 'off', true);
  -- the credit note's return is recorded as the return it is, so the one bound counts it
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', md5('invoice_credit:' || p_credit_id::text), v_return, p_actor, now(),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'invoice_id', p_credit_id,
                             'credit_of_invoice_id', p_invoice_id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
                     'movement_id', mv ->> 'id', 'source_movement_id', s ->> 'source', 'quantity', s ->> 'quantity')
                     order by (s ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) s
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
         'customer', (s ->> 'source')::uuid, (mv ->> 'id')::uuid, (s ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) s
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int;
  return v_no;
end
$fn$;
revoke execute on function public.invoice_credit_goods_return(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- ── 5. issuing the credit note ─────────────────────────────────────────────
create or replace function public.issue_invoice_credit_note_v1(
  p_workspace_id uuid, p_invoice_id uuid, p_request_id uuid, p_lines jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_digest text;
  v_id uuid;
  v_number text;
  v_inv public.invoices;
  v_ws public.workspaces;
  v_missing text[] := '{}';
  v_seen text[] := '{}';
  v_idx integer := 0;
  v_req jsonb;
  v_orig jsonb;
  v_line text;
  v_qty numeric;
  v_orig_qty numeric;
  v_before numeric;
  v_out jsonb;
  v_new jsonb;
  v_prev record;
  v_net bigint;
  v_tax bigint;
  v_gross bigint;
  v_lines jsonb := '[]'::jsonb;
  v_total bigint := 0;
  v_seller_country text;
  v_vat_totals jsonb;
  v_issuer_name text;
  v_today date;
  v_signature text;
  v_issued timestamptz := now();
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
begin
  v_actor := public.issuing_member(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  if p_request_id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'request_id_required';
  end if;
  v_digest := encode(sha256(convert_to(jsonb_build_object(
    'invoice_id', p_invoice_id, 'lines', coalesce(p_lines, 'null'::jsonb))::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, v_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    select number into v_number from public.invoices where id = v_id;
    return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', true);
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  if v_inv.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  if jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines';
  end if;
  if jsonb_array_length(p_lines) > 100 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines_too_many';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_seller_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''), v_ws.country_code, '');

  for v_req in select e from jsonb_array_elements(p_lines) e loop
    v_idx := v_idx + 1;
    v_line := case when jsonb_typeof(v_req) = 'object' then v_req ->> 'line_id' end;
    select l into v_orig from jsonb_array_elements(v_inv.lines) l where l #>> '{commercial,line_id}' = v_line;
    if v_orig is null or v_line = any (v_seen) then
      v_missing := v_missing || ('line_' || v_idx || '_unknown');
      continue;
    end if;
    v_seen := v_seen || v_line;
    if coalesce(btrim(v_req ->> 'quantity'), '') !~ v_dec or (v_req ->> 'quantity')::numeric <= 0 then
      v_missing := v_missing || ('line_' || v_idx || '_quantity');
      continue;
    end if;
    v_qty := (v_req ->> 'quantity')::numeric;
    v_orig_qty := (v_orig #>> '{commercial,quantity}')::numeric;
    -- what the live credit notes of this invoice took from the line before, quantity and amounts
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) as qty,
           coalesce(sum((cl #>> '{commercial,amounts,net_minor}')::bigint), 0) as net,
           coalesce(sum((cl #>> '{commercial,amounts,tax_minor}')::bigint), 0) as tax,
           coalesce(sum((cl #>> '{commercial,amounts,gross_minor}')::bigint), 0) as gross
      into v_prev
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and cl #>> '{commercial,credits_line_id}' = v_line;
    v_before := v_prev.qty;
    if v_qty > v_orig_qty - v_before then
      v_missing := v_missing || ('line_' || v_idx || '_quantity_over');
      continue;
    end if;
    if v_qty = v_orig_qty - v_before then
      -- the last of the line: exactly what is left of its amounts (the credits are negative)
      v_net := (v_orig #>> '{commercial,amounts,net_minor}')::bigint + v_prev.net;
      v_tax := (v_orig #>> '{commercial,amounts,tax_minor}')::bigint + v_prev.tax;
      v_gross := (v_orig #>> '{commercial,amounts,gross_minor}')::bigint + v_prev.gross;
    else
      -- the same line rule as the issue, at the credited quantity, with the invoice's price, basis, rate and category
      v_out := public.standalone_invoice_line_v1(jsonb_build_object(
          'description', v_orig ->> 'label',
          'quantity', trim_scale(v_qty)::text,
          'unit_price', v_orig #>> '{commercial,unit_price,amount}',
          'base_quantity', v_orig #>> '{commercial,unit_price,base_quantity}',
          'basis', v_orig #>> '{commercial,unit_price,basis}',
          'supply', case when v_orig ->> 'supply' = 'property' then 'property' else 'general' end,
          'unit', v_orig #> '{commercial,unit}',
          'line_id', v_line),
        v_idx, v_inv.currency, (v_orig ->> 'vat_percent')::numeric, v_orig ->> 'vat_category',
        (v_orig #>> '{commercial,tax_facts,tax_point}')::date);
      if jsonb_array_length(v_out -> 'missing') > 0 then
        v_missing := v_missing || ('line_' || v_idx || '_quantity');
        continue;
      end if;
      v_net := (v_out #>> '{line,commercial,amounts,net_minor}')::bigint;
      v_tax := (v_out #>> '{line,commercial,amounts,tax_minor}')::bigint;
      v_gross := (v_out #>> '{line,commercial,amounts,gross_minor}')::bigint;
    end if;
    -- the credit line: the invoice's line at the credited quantity, negated, naming the line it credits
    v_new := v_orig
      || jsonb_build_object('amount_cents', -v_gross)
      || jsonb_build_object('commercial', (v_orig -> 'commercial')
           || jsonb_build_object(
                'line_id', md5('invoice_credit_line:' || p_request_id::text || ':' || v_line)::uuid,
                'credits_line_id', v_line,
                'quantity', trim_scale(v_qty)::text,
                'amounts', (v_orig #> '{commercial,amounts}') || jsonb_build_object(
                  'net_minor', (-v_net)::text, 'tax_minor', (-v_tax)::text, 'gross_minor', (-v_gross)::text)));
    v_lines := v_lines || jsonb_build_array(v_new);
    v_total := v_total - v_gross;
  end loop;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  -- the breakdown is the sum of the credit's lines per rate and category, with the invoice's own exemption wording
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net)
         || coalesce((select jsonb_build_object('exemption_reason', t ->> 'exemption_reason')
                        from jsonb_array_elements(v_inv.vat_totals) t
                       where (t ->> 'percent')::numeric = g.pct and t ->> 'category' = g.cat
                         and coalesce(t ->> 'exemption_reason', '') <> '' limit 1), '{}'::jsonb)
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;

  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = v_actor.user_id;
  -- #2356's rule: a credit note takes the series the owner set up for it
  v_number := public.next_document_number(p_workspace_id,
    case when public.feature_effective(p_workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_id := gen_random_uuid();
  v_today := public.workspace_today(p_workspace_id);
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_lines::text, v_total::text, v_inv.currency,
      v_issued::date::text, '', '', '',
      v_inv.parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');

  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, credit_of_invoice_id, issued_at)
  values
    (v_id, p_workspace_id, v_inv.member_id, v_actor.id, v_number, null,
     v_inv.title, v_lines, v_total::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date, v_today, p_invoice_id, v_issued);

  perform public.invoice_credit_goods_return(p_workspace_id, v_actor.id, p_invoice_id, v_id);

  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id, subject_invoice_id)
  values (p_workspace_id, v_actor.id, p_request_id, 'invoice_credit_note', v_digest, 'applied', v_id, p_invoice_id);
  return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', false);
end
$fn$;
revoke execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb) to authenticated;


-- ── 6. a credited invoice is not marked erroneous ──────────────────────────
-- A credited invoice is corrected by its credit notes only: while a live credit note cites it, it is not marked
-- erroneous (DKI04, reason `credited`). A credit note itself may still be marked erroneous, which gives its quantity
-- back to the line (the goods it brought back stay back: the one bound counts its return). Every invoice without a
-- credit note is marked erroneous exactly as before.
-- restates 0950 (void_invoice, as patched since), by asserted anchor, after its actor check
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1043: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text := pg_get_functiondef('public.void_invoice(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def,
    $r$  if v_invoice.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
$r$,
    $r$  if v_invoice.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  -- #4558: a credited invoice is corrected by its credit notes, never marked erroneous beside them. The invoice's row
  -- is taken first, as issuing a credit note takes it: a credit note issued meanwhile is seen once it is committed.
  perform 1 from public.invoices where id = p_invoice_id for update;
  if exists (select 1 from public.invoices c
              where c.workspace_id = v_invoice.workspace_id and c.credit_of_invoice_id = p_invoice_id
                and c.voided_at is null) then
    raise exception 'invoice is credited' using errcode = 'DKI04', detail = '{"reason": "credited"}';
  end if;
$r$,
    'the voided check of void_invoice');
  execute v_def;
end
$patch$;
revoke execute on function public.void_invoice(uuid) from public, anon;
grant execute on function public.void_invoice(uuid) to authenticated;

-- ── 7. the builtin association template writes the feature flags: it names every feature of the tree, invoiceCreditNotes among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1038
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- ── 8. the setup levels name invoiceCreditNotes (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1038
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1043);
