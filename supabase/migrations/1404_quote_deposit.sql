-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, one column on the invoice drafts, two functions the app calls, and one key, deposit, on the answers for a
--  quote and an order and on the two previews of a final invoice. No signature changes: an app of the last release reads
--  and writes as before, and its final invoices take a paid deposit off without it knowing.)
--
-- A deposit invoice from an accepted quote.
--
--   * customer_quote_deposits: which invoice asked a deposit on which quote, as a share or as an amount. A deposit stands
--     while its invoice is neither void nor credited in full; a quote has at most one that stands.
--   * prepare_quote_deposit_v1 makes its draft and previews it with the real issuer; issue_quote_deposit_v1 issues it.
--     The amount is above zero and below the total in force: of the quote, or of the order made from it once confirmed.
--   * Its lines are one per VAT rate, category and kind of what was accepted, VAT included, in proportion; the missing
--     cents go to the largest remainders.
--   * standalone_invoice_issue_core takes the deposit off the final invoice after the draft's own lines: one line below
--     zero per line of the deposit invoice, with exactly what is left of its net, tax and gross after credit notes. The
--     draft is not touched, so it still holds the accepted lines.
--   * The previews compare with the accepted totals less the deposit.
--   * Only confirmed money pays a deposit. The issuer locks its invoice and its payment while it takes it off.
--   * A deposit invoice that a live invoice takes off is neither credited nor marked void until the line that takes it off
--     was itself given back by a credit note. Such an invoice is credited with that line: a credit note never comes above
--     zero, and the credit notes never exceed what the invoice has per VAT rate. One that comes to exactly zero is allowed.
--   * A credit note stays while a deposit rests on it: one of a deposit invoice that a final invoice takes off, and one that
--     gave the line back of a deposit that changed since. Marking void takes the business's lock first, as issuing does.
-- Refusals: DKQ18 no deposit invoice in the country of the business (detail reason and country); DKQ06 a share or an
-- amount that may not be; DKQ03 a deposit that stands, a quote or an order that is invoiced; DKQ02 a draft that no longer
-- matches; DKQ08 an invoice that differs from what was asked and was not reviewed; DKI01 deposit_unpaid and
-- deposit_exceeds on the final invoice; DKI01 deposit_line on a credit note that lacks the line that takes the deposit off;
-- DKI01 deposit_deducted:<number> on crediting, and DKI04 reason deposit_deducted with the number on marking void, a
-- deposit invoice that invoice <number> takes off, or a credit note that document <number> keeps.

-- ── 1. the table, and the draft a deposit is asked with ──
create table public.customer_quote_deposits (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  quote_id uuid not null,
  invoice_id uuid not null unique,
  percent numeric(5, 2) check (percent > 0 and percent < 100),
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null,
  asked_by_member_id uuid not null,
  asked_at timestamptz not null default now(),
  foreign key (workspace_id, quote_id) references public.customer_quotes (workspace_id, id) on delete restrict,
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id) on delete restrict
);
select public.ensure_system_columns('customer_quote_deposits');
select public.ensure_table_guards('public.customer_quote_deposits', array['issueInvoices', 'viewFinances']); -- the rights of customer_quotes_readable
create index customer_quote_deposits_quote on public.customer_quote_deposits (workspace_id, quote_id);
comment on table public.customer_quote_deposits is
  'The deposits asked on accepted quotes, each with its invoice. One stands while its invoice is neither void nor credited in full.';
comment on column public.customer_quote_deposits.percent is
  'The share that was asked; null when an amount was asked.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_quote_deposits', null);
-- END EXPORT TABLE ROWS

-- audience: all row readers (which quote a draft belongs to is as readable as its origin_quote_id)
alter table public.standalone_invoice_drafts
  add column deposit_quote_id uuid references public.customer_quotes (id) on delete restrict;
comment on column public.standalone_invoice_drafts.deposit_quote_id is
  'The quote this draft asks a deposit on. The quote''s own invoice draft is the one with origin_quote_id.';
-- issued ones stay, so a quote whose deposit was given back may be asked again
create unique index standalone_invoice_drafts_one_open_deposit
  on public.standalone_invoice_drafts (deposit_quote_id) where deposit_quote_id is not null and status = 'draft';

-- ── 2. where a deposit on a quote is invoiced ──
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'FR', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A deposit on an accepted quote is invoiced when it is asked, with its VAT per rate, because the VAT on an advance falls due when it is received, for services and since 1 January 2023 for goods, and its invoice carries every mandatory statement (bofip.impots.gouv.fr/doctrine/pgp/534-PGP, 65)', false),
('issuing_gate', 'GB', 'quote_deposit', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A deposit on an accepted quote is invoiced when it is asked, with its VAT per rate, because an amount paid in advance creates a tax point when it is received', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Whether a deposit on a quote is invoiced in the country of the business, on the business's day.
create function public.quote_deposit_supported(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.workspaces w
                     join public.tax_reference t
                       on t.domain = 'issuing_gate' and t.key = 'quote_deposit'
                      and t.country = upper(btrim(coalesce(w.country_code, '')))
                      and t.valid_from <= public.workspace_today(w.id)
                      and (t.valid_to is null or t.valid_to > public.workspace_today(w.id))
                    where w.id = p_workspace_id
                    order by t.valid_from desc limit 1), false)
$fn$;

-- ── 3. the words ──
-- What a deposit on a quote is called on its line, in the language [p_lang]: the quote's number, and the share when a
-- share was asked. deposit_document_label puts the country's word for the deposit in front.
create function public.quote_deposit_subject(p_reference text, p_percent numeric, p_lang text)
returns text language sql immutable set search_path = '' as $fn$
  select coalesce('{"fr": "devis ", "de": "Angebot ", "es": "presupuesto ", "it": "preventivo "}'::jsonb ->> l.lang, 'quote ')
         || p_reference
         || case when p_percent is null then ''
                 else ' (' || case when l.lang in ('fr', 'de', 'es', 'it') then replace(trim_scale(p_percent)::text, '.', ',')
                                   else trim_scale(p_percent)::text end || ' %)' end
    from (select lower(left(coalesce(btrim(p_lang), 'en'), 2)) as lang) l
$fn$;

-- The line of a final invoice that takes a deposit invoice off, in the language [p_lang].
create function public.deposit_deduction_label(p_number text, p_lang text, p_arrhes boolean)
returns text language sql immutable set search_path = '' as $fn$
  select coalesce(
           case when p_arrhes
                then '{"fr": "Moins facture d''arrhes n° ", "de": "Abzüglich Arrhes-Rechnung Nr. ",
                       "es": "Menos factura de arras n.º ", "it": "Meno fattura di caparra n. "}'::jsonb
                else '{"fr": "Moins facture d''acompte n° ", "de": "Abzüglich Anzahlungsrechnung Nr. ",
                       "es": "Menos factura de anticipo n.º ", "it": "Meno fattura di acconto n. "}'::jsonb end
             ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_arrhes then 'Less arrhes invoice no. ' else 'Less deposit invoice no. ' end)
         || p_number
$fn$;

-- Whether the deposit of this customer is "arrhes": the word is a consumer's only, so a private customer in a country
-- that knows it.
create function public.quote_deposit_is_arrhes(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.deposit_is_arrhes(p_workspace_id)
     and coalesce(public.invoice_legal_snapshot(p_workspace_id, p_member_id, '{}'::jsonb) ->> 'buyer_capacity', '') = 'consumer'
$fn$;

-- ── 4. what stands, and what it is made of ──
-- The deposit that stands on a quote: its invoice is neither void nor credited in full. None: a row of nulls.
create function public.quote_deposit_standing(p_quote_id uuid)
returns public.customer_quote_deposits language sql stable security definer set search_path = public as $fn$
  select d.* from public.customer_quote_deposits d
    join public.invoices i on i.id = d.invoice_id
   where d.quote_id = p_quote_id and i.voided_at is null
     and i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                    where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                                      and c.voided_at is null), 0) > 0
   order by d.asked_at desc limit 1
$fn$;

-- What a quote and an order say about the deposit that stands: its invoice, what was asked, what is still due and the
-- day it was paid, all from confirmed money. State: unpaid, partly, awaiting_approval (payments that nobody has decided
-- yet cover the rest) or paid. Null without a deposit.
create function public.quote_deposit_json(p_quote_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
           'invoice_id', i.id, 'number', i.number, 'percent', d.percent, 'amount_minor', d.amount_minor,
           'net_minor', a.net, 'vat_minor', d.amount_minor - a.net, 'currency', d.currency,
           'credited_minor', c.credited, 'due_minor', s.due,
           'state', case when s.due <= 0 then 'paid' when q.awaiting then 'awaiting_approval'
                         when s.due < d.amount_minor - c.credited then 'partly' else 'unpaid' end,
           'asked_on', (d.asked_at at time zone w.timezone)::date, 'due_on', i.due_on,
           'paid_on', case when s.due <= 0 then (p.paid_at at time zone w.timezone)::date end)
    from public.quote_deposit_standing(p_quote_id) d
    join public.invoices i on i.id = d.invoice_id
    join public.workspaces w on w.id = d.workspace_id
    cross join lateral (select sum(public.invoice_line_net_cents(l))::bigint as net from jsonb_array_elements(i.lines) l) a
    cross join lateral (select coalesce(-sum(n.total_cents), 0)::bigint as credited from public.invoices n
                         where n.workspace_id = i.workspace_id and n.credit_of_invoice_id = i.id and n.voided_at is null) c
    cross join lateral (select greatest(i.total_cents - public.invoice_settled_cents(i.id), 0)::bigint as due) s
    -- a match that awaits its approval, or a payment recorded for this invoice that nobody has decided yet
    cross join lateral (select public.invoice_still_due_cents(i.id) <= 0 or exists (
        select 1 from public.events e
         where e.workspace_id = i.workspace_id and e.type = 'payment' and e.status = 'pending'
           and e.payload -> 'claim' @> jsonb_build_array(jsonb_build_object('invoice_id', i.id))) as awaiting) q
    -- the last confirmed payment: one made in parts is paid with its last part
    cross join lateral (select max(x.matched_at) as paid_at from (
        select m.matched_at from public.invoice_matches m where m.invoice_id = i.id and m.status = 'confirmed'
        union all select y.matched_at from public.invoice_match_payments y left join public.events e on e.id = y.event_id
         where y.invoice_id = i.id and e.status is distinct from 'pending') x) p
$fn$;

-- [p_amount] shared over the frozen lines [p_frozen_lines] of a document, one part per VAT rate, category and kind, in
-- proportion to their gross. Whole minor units: each part is rounded down, and the units left over go one by one to the
-- largest remainders, a tie to the part whose line comes first, so the same document always gives the same parts.
-- [p_draft_lines] are the same lines as they were typed: they name the VAT rate the issuer looks up.
create function public.quote_deposit_split(p_frozen_lines jsonb, p_draft_lines jsonb, p_amount bigint)
returns jsonb language sql immutable set search_path = public as $fn$
  with line as (
    select x.o, (x.l ->> 'vat_percent')::numeric as percent, coalesce(x.l ->> 'vat_category', '') as category,
           -- the kind postings and the VAT return read a line by: goods, and everything else is a service
           case when x.l #>> '{commercial,supply}' = 'goods' then 'goods' else 'service' end as kind,
           x.l #>> '{commercial,supply}' = 'property' as property,
           (x.l #>> '{commercial,amounts,gross_minor}')::numeric as gross,
           (select d ->> 'vat_rate_id' from jsonb_array_elements(p_draft_lines) d
             where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1) as rate_id
      from jsonb_array_elements(p_frozen_lines) with ordinality x (l, o)),
  part as (
    select min(o) as first, percent, category, kind, bool_and(property) as property, sum(gross) as gross,
           (array_agg(rate_id order by o))[1] as rate_id, sum(sum(gross)) over () as whole
      from line group by percent, category, kind),
  share as (
    select p.*, div(p_amount * p.gross, p.whole) as units,
           row_number() over (order by mod(p_amount * p.gross, p.whole) desc, p.first) as rank
      from part p where p.whole > 0),
  final as (
    select s.*, s.units + case when s.rank <= p_amount - sum(s.units) over () then 1 else 0 end as cents from share s)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'percent', percent, 'category', category, 'for', kind,
           'supply', case when property then 'property' else 'general' end,
           'vat_rate_id', rate_id, 'gross_minor', cents::bigint)) order by first), '[]'::jsonb)
    from final where cents > 0
$fn$;

-- The deposit of [p_percent] or [p_amount] on the accepted quote [p_quote], as the lines of its draft [p_draft_id] and as
-- the parts they were made from. Its base is what is in force: the confirmed order made from the quote, which may have
-- been amended, else the accepted revision. A share or an amount that may not be is refused.
create function public.quote_deposit_draft_lines(p_quote public.customer_quotes, p_draft_id uuid, p_percent numeric, p_amount bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_rev public.customer_quote_revisions;
  v_order_rev public.customer_order_revisions;
  v_order uuid;
  v_typed jsonb;
  v_frozen jsonb;
  v_total bigint;
  v_amount bigint;
  v_currency text;
  v_digits integer;
  v_lang text;
  v_label text;
  v_split jsonb;
begin
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = p_quote.id;
  v_typed := v_rev.lines;
  v_frozen := v_rev.frozen;
  select o.id into v_order from public.customer_orders o
   where o.workspace_id = p_quote.workspace_id and o.origin_quote_id = p_quote.id and o.status = 'confirmed';
  if v_order is not null then
    v_order_rev := public.customer_order_in_force(v_order);
    v_typed := v_order_rev.lines;
    v_frozen := v_order_rev.frozen;
  end if;
  v_total := (v_frozen #>> '{totals,total_cents}')::bigint;
  if (p_percent is null) = (p_amount is null) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount'), 'a deposit is a share or an amount');
  end if;
  if p_percent is not null and (p_percent <= 0 or p_percent >= 100 or scale(trim_scale(p_percent)) > 2) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'percent'), 'the share of a deposit is above 0 and below 100');
  end if;
  v_amount := coalesce(p_amount, round(v_total * p_percent / 100)::bigint);
  if v_amount <= 0 or v_amount >= v_total then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount', 'below', v_total),
                          'a deposit is above zero and below the total');
  end if;
  select w.currency_code, nullif(w.default_locale, '') into v_currency, v_lang
    from public.workspaces w where w.id = p_quote.workspace_id;
  v_digits := public.currency_minor_digits(v_currency);
  v_label := public.deposit_document_label(public.quote_deposit_subject(p_quote.reference, p_percent, v_lang), v_lang,
               public.quote_deposit_is_arrhes(p_quote.workspace_id, p_quote.subject_member_id));
  v_split := public.quote_deposit_split(v_frozen -> 'lines', v_typed, v_amount);
  return jsonb_build_object('amount_minor', v_amount, 'split', v_split, 'lines', (
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'line_id', md5('quote_deposit:' || p_draft_id::text || ':' || s.o)::uuid,
             'description', v_label, 'quantity', '1',
             'unit_price', trim_scale((s.p ->> 'gross_minor')::numeric / power(10::numeric, v_digits))::text,
             'basis', 'gross', 'base_quantity', '1', 'supply', s.p ->> 'supply', 'vat_rate_id', s.p ->> 'vat_rate_id',
             'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
             -- the share is kept here until the deposit is issued; the invoice's line says role and kind only
             'deposit', jsonb_build_object('role', 'asked', 'for', s.p ->> 'for', 'percent', trim_scale(p_percent)))) order by s.o)
      from jsonb_array_elements(v_split) with ordinality s (p, o)));
end
$fn$;

-- Whether the previewed deposit has the gross per VAT rate and category that was asked. A rate or a treatment that
-- changed since the quote was accepted makes it differ.
create function public.quote_deposit_as_asked(p_preview jsonb, p_split jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select not exists (
    select 1 from (select (t ->> 'percent')::numeric as percent, t ->> 'category' as category, (t ->> 'gross_cents')::bigint as gross
                     from jsonb_array_elements(case when jsonb_typeof(p_preview -> 'vat_totals') = 'array' then p_preview -> 'vat_totals' else '[]' end) t) a
      full join (select (s ->> 'percent')::numeric as percent, s ->> 'category' as category, sum((s ->> 'gross_minor')::bigint) as gross
                   from jsonb_array_elements(p_split) s group by 1, 2) b
        on a.percent = b.percent and a.category = b.category
     where a.gross is distinct from b.gross)
$fn$;

-- The accepted quote a deposit may be asked on, locked with the order made from it: accepted, not invoiced, no invoiced
-- order, and no other deposit that stands.
create function public.quote_deposit_quote(p_workspace_id uuid, p_quote_id uuid)
returns public.customer_quotes language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_q public.customer_quotes;
begin
  -- the order first, as invoicing it takes its row before the quote's
  perform 1 from public.customer_orders o
    where o.workspace_id = p_workspace_id and o.origin_quote_id = p_quote_id order by o.id for update;
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then perform public.refuse('DKQ01', null, 'unknown quote'); end if;
  if not public.quote_deposit_supported(p_workspace_id) then
    perform public.refuse('DKQ18', jsonb_build_object('reason', 'country', 'country',
      (select upper(btrim(coalesce(w.country_code, ''))) from public.workspaces w where w.id = p_workspace_id)),
      'a deposit invoice on a quote is not known in the country of this business');
  end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id)
     or exists (select 1 from public.customer_orders o where o.origin_quote_id = v_q.id and o.status = 'invoiced') then
    perform public.refuse('DKQ03', null, 'this quote was already invoiced');
  end if;
  if v_q.status <> 'accepted' then
    perform public.refuse('DKQ03', null, 'a deposit is asked on an accepted quote');
  end if;
  if (public.quote_deposit_standing(v_q.id)).id is not null then
    perform public.refuse('DKQ03', null, 'this quote has a deposit already');
  end if;
  return v_q;
end
$fn$;

-- ── 5. the two functions the app calls ──
-- Makes or renews the draft of a quote's deposit, a share [p_percent] or an amount [p_amount_minor] VAT included, due on
-- [p_due_on], and previews it with the real issuer. Nothing is issued.
create function public.prepare_quote_deposit_v1(p_workspace_id uuid, p_quote_id uuid, p_percent numeric, p_amount_minor bigint, p_due_on date)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_draft public.standalone_invoice_drafts;
  v_id uuid;
  v_new jsonb;
  v_preview jsonb;
begin
  perform public.customer_quote_actor(p_workspace_id);
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  v_q := public.quote_deposit_quote(p_workspace_id, p_quote_id);
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  select * into v_draft from public.standalone_invoice_drafts d
   where d.deposit_quote_id = v_q.id and d.workspace_id = p_workspace_id and d.status = 'draft' for update;
  v_id := coalesce(v_draft.id, gen_random_uuid());
  v_new := public.quote_deposit_draft_lines(v_q, v_id, p_percent, p_amount_minor);
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (id, workspace_id, subject_member_id, service_date, due_on, buyer_reference, purchase_order, lines, deposit_quote_id)
    values (v_id, p_workspace_id, v_q.subject_member_id, public.workspace_today(p_workspace_id), p_due_on,
            v_rev.buyer_reference, v_rev.purchase_order, v_new -> 'lines', v_q.id)
    returning * into v_draft;
  else
    perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = public.workspace_today(p_workspace_id), due_on = p_due_on, lines = v_new -> 'lines',
           revision = revision + 1
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.quote_conversion', '', true);
  end if;
  -- the preview runs the real issuer in a block it rolls back: the guard lets it by
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.quote_conversion', '', true);
  return jsonb_build_object(
    'draft_id', v_draft.id, 'draft_revision', v_draft.revision, 'amount_minor', v_new -> 'amount_minor',
    'percent', trim_scale(p_percent), 'preview', v_preview,
    'context_changed', not public.quote_deposit_as_asked(v_preview -> 'preview', v_new -> 'split'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$fn$;

-- Issues the deposit prepared at [p_draft_revision]. The same request gives the same answer, also after the deposit was
-- given back. A deposit whose VAT differs from what was asked is issued only with the digest of the preview that showed it.
create function public.issue_quote_deposit_v1(p_workspace_id uuid, p_quote_id uuid, p_draft_revision integer, p_request_id uuid,
                                              p_reviewed_digest text default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_draft public.standalone_invoice_drafts;
  v_percent numeric;
  v_amount bigint;
  v_new jsonb;
  v_prep jsonb;
  v_digest text;
  v_res jsonb;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  if p_request_id is null then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'request_id'), 'a request identity is needed');
  end if;
  -- a request that was answered before: the issuer finds its receipt, and refuses the id for another draft or revision
  select d.* into v_draft from public.financial_command_receipts r
    join public.customer_quote_deposits x on x.invoice_id = r.invoice_id and x.quote_id = p_quote_id
    join public.standalone_invoice_drafts d on d.issued_invoice_id = r.invoice_id
   where r.workspace_id = p_workspace_id and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if v_draft.id is not null then
    return public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, p_draft_revision, p_request_id);
  end if;
  v_q := public.quote_deposit_quote(p_workspace_id, p_quote_id);
  select * into v_draft from public.standalone_invoice_drafts d
   where d.deposit_quote_id = v_q.id and d.workspace_id = p_workspace_id and d.status = 'draft' for update;
  if v_draft.id is null then
    perform public.refuse('DKQ03', null, 'prepare the deposit first');
  end if;
  if v_draft.revision is distinct from p_draft_revision then
    perform public.refuse('DKQ02', null, 'the deposit changed since it was previewed');
  end if;
  -- worked out again from what is in force now: an order amended since the preview makes another deposit
  v_percent := (v_draft.lines #>> '{0,deposit,percent}')::numeric;
  if v_percent is null then
    select sum(round((l ->> 'unit_price')::numeric * power(10::numeric, public.currency_minor_digits(w.currency_code))))::bigint
      into v_amount from public.workspaces w, jsonb_array_elements(v_draft.lines) l where w.id = p_workspace_id;
  end if;
  v_new := public.quote_deposit_draft_lines(v_q, v_draft.id, v_percent, v_amount);
  if v_draft.subject_member_id is distinct from v_q.subject_member_id or v_draft.lines is distinct from v_new -> 'lines' then
    perform public.refuse('DKQ02', null, 'the deposit no longer matches what was accepted');
  end if;
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.quote_conversion', '', true);
  v_digest := encode(sha256(convert_to(coalesce((v_prep -> 'preview')::text, ''), 'UTF8')), 'hex');
  if jsonb_array_length(v_prep -> 'missing') = 0
     and not public.quote_deposit_as_asked(v_prep -> 'preview', v_new -> 'split')
     and p_reviewed_digest is distinct from v_digest then
    perform public.refuse('DKQ08', jsonb_build_object('digest', v_digest), 'the deposit differs from what was asked: review it first');
  end if;
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_res := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  perform set_config('deskilo.quote_conversion', '', true);
  insert into public.customer_quote_deposits (workspace_id, quote_id, invoice_id, percent, amount_minor, currency, asked_by_member_id)
  select p_workspace_id, v_q.id, i.id, v_percent, i.total_cents, i.currency, v_actor.id
    from public.invoices i where i.id = (v_res ->> 'invoice_id')::uuid;
  return v_res;
end
$fn$;

-- ── 6. what the final invoice takes off ──
-- The lines that take the standing deposit off the final invoice of draft [p_draft], and what stops it (missing). The
-- draft's own lines, computed, are [p_lines]; null while one of them is incomplete. A deposit that is not fully paid with
-- confirmed money is never taken off, and neither is one that is larger than what a VAT rate still has.
create function public.standalone_invoice_deposit_lines(p_draft public.standalone_invoice_drafts, p_lines jsonb, p_currency text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_quote uuid := p_draft.origin_quote_id;
  v_d public.customer_quote_deposits;
  v_inv public.invoices;
  v_label text;
  v_lines jsonb;
begin
  if v_quote is null and p_draft.origin_order_id is not null then
    select o.origin_quote_id into v_quote from public.customer_orders o
     where o.workspace_id = p_draft.workspace_id and o.id = p_draft.origin_order_id;
  end if;
  if v_quote is not null then v_d := public.quote_deposit_standing(v_quote); end if;
  if v_d.id is null then return '{"lines": [], "missing": []}'::jsonb; end if;
  -- its invoice and its payment are held until this invoice stands, then read again: a payment taken back, a credit note
  -- or a void at the same moment is either seen here or waits. A preview gives them free with the block it rolls back.
  perform 1 from public.invoices i where i.id = v_d.invoice_id for update;
  perform 1 from public.invoice_matches x where x.invoice_id = v_d.invoice_id for update;
  v_d := public.quote_deposit_standing(v_quote);
  if v_d.id is null then return '{"lines": [], "missing": []}'::jsonb; end if;
  if public.invoice_settled_cents(v_d.invoice_id) < (select i.total_cents from public.invoices i where i.id = v_d.invoice_id) then
    return '{"lines": [], "missing": ["deposit_unpaid"]}'::jsonb;
  end if;
  if v_d.currency is distinct from p_currency then return '{"lines": [], "missing": ["currency"]}'::jsonb; end if;
  select * into v_inv from public.invoices i where i.id = v_d.invoice_id;
  select public.deposit_deduction_label(v_inv.number, nullif(w.default_locale, ''),
           public.quote_deposit_is_arrhes(w.id, p_draft.subject_member_id))
    into v_label from public.workspaces w where w.id = p_draft.workspace_id;
  -- each line of the deposit invoice less what its live credit notes gave back, their amounts being below zero; the price
  -- is below zero, not the quantity, so a credit note of the final invoice can still give the line back whole
  select coalesce(jsonb_agg((x.l - 'text') || jsonb_build_object('label', v_label, 'amount_cents', -r.gross,
           'commercial', ((x.l -> 'commercial') - 'description') || jsonb_build_object(
             'line_id', md5('deposit_deducted:' || p_draft.id::text || ':' || (x.l #>> '{commercial,line_id}'))::uuid,
             'unit_price', (x.l #> '{commercial,unit_price}') || jsonb_build_object('amount',
               trim_scale(-r.gross::numeric / power(10::numeric, public.currency_minor_digits(v_d.currency)))::text),
             'amounts', (x.l #> '{commercial,amounts}') || jsonb_build_object(
               'net_minor', (-r.net)::text, 'tax_minor', (-r.tax)::text, 'gross_minor', (-r.gross)::text),
             'deposit', jsonb_build_object('role', 'deducted', 'for', x.l #>> '{commercial,deposit,for}',
                                           'invoice_id', v_inv.id))) order by x.o), '[]'::jsonb)
    into v_lines
    from jsonb_array_elements(v_inv.lines) with ordinality x (l, o)
    cross join lateral (
      select (x.l #>> '{commercial,amounts,net_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,net_minor}')::bigint), 0)::bigint as net,
             (x.l #>> '{commercial,amounts,tax_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,tax_minor}')::bigint), 0)::bigint as tax,
             (x.l #>> '{commercial,amounts,gross_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,gross_minor}')::bigint), 0)::bigint as gross
        from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
       where n.workspace_id = v_inv.workspace_id and n.credit_of_invoice_id = v_inv.id and n.voided_at is null
         and c #>> '{commercial,credits_line_id}' = x.l #>> '{commercial,line_id}') r
   where r.gross <> 0 or r.net <> 0;
  if p_lines is not null and exists (
       select 1 from jsonb_array_elements(p_lines || v_lines) l
        group by (l ->> 'vat_percent')::numeric, l ->> 'vat_category'
       having sum((l #>> '{commercial,amounts,gross_minor}')::bigint) < 0
           or sum((l #>> '{commercial,amounts,net_minor}')::bigint) < 0) then
    return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb;
  end if;
  return jsonb_build_object('lines', v_lines, 'missing', '[]'::jsonb);
end
$fn$;

-- The number of the live invoice that takes the deposit invoice [p_invoice_id] off, null when none does. What counts is
-- the line that takes it off: once credit notes gave that line back whole, the deposit is free again, whatever else of
-- the invoice was credited. [p_except] is an invoice that is not asked.
create function public.deposit_deducted_by(p_invoice_id uuid, p_except uuid default null)
returns text language sql stable security definer set search_path = public as $fn$
  select f.number
    from public.customer_quote_deposits d
    join public.invoices f on f.workspace_id = d.workspace_id and f.voided_at is null and f.credit_of_invoice_id is null
     and f.lines @> jsonb_build_array(jsonb_build_object('commercial', jsonb_build_object('deposit',
           jsonb_build_object('role', 'deducted', 'invoice_id', d.invoice_id))))
    cross join lateral jsonb_array_elements(f.lines) l
   where d.invoice_id = p_invoice_id and f.id is distinct from p_except
     and l #>> '{commercial,deposit,role}' = 'deducted' and l #>> '{commercial,deposit,invoice_id}' = p_invoice_id::text
     -- below zero, and a credit note's line gives it back above zero
     and (l #>> '{commercial,amounts,gross_minor}')::bigint + coalesce((
           select sum((c #>> '{commercial,amounts,gross_minor}')::bigint)
             from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
            where n.workspace_id = f.workspace_id and n.credit_of_invoice_id = f.id and n.voided_at is null
              and c #>> '{commercial,credits_line_id}' = l #>> '{commercial,line_id}'), 0) < 0
   order by f.issued_at limit 1
$fn$;

-- Whether a credit note of [p_invoice] with the lines [p_lines] needs the line that takes the deposit off as well: it
-- would come above zero, or all live credit notes together would exceed the invoice's gross or net in a VAT rate and
-- category. Never for an invoice without such a line.
create function public.credit_note_lacks_deposit_line(p_invoice public.invoices, p_lines jsonb)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from jsonb_array_elements(p_invoice.lines) l where l #>> '{commercial,deposit,role}' = 'deducted')
     and ((select sum((l #>> '{commercial,amounts,gross_minor}')::bigint) from jsonb_array_elements(p_lines) l) > 0
          or exists (
            select 1 from (
              select l from jsonb_array_elements(p_invoice.lines || p_lines) l
              union all
              select l from public.invoices n cross join lateral jsonb_array_elements(n.lines) l
               where n.workspace_id = p_invoice.workspace_id and n.credit_of_invoice_id = p_invoice.id and n.voided_at is null) x
             group by (x.l ->> 'vat_percent')::numeric, x.l ->> 'vat_category'
            having sum((x.l #>> '{commercial,amounts,gross_minor}')::bigint) < 0
                or sum((x.l #>> '{commercial,amounts,net_minor}')::bigint) < 0))
$fn$;

-- The number of the document that keeps the credit note [p_credit] from being marked void, null when none does. Marking it
-- void makes what it gave back count again, so it stays when the final invoice reckoned with it as a credit note of the
-- deposit, and when it gave back the line that takes a deposit off and that deposit is no longer as that line has it:
-- marked void, credited since, or taken off by another invoice. It stays too when the other credit notes would then
-- exceed the invoice in a VAT rate and category.
create function public.credit_note_kept_by(p_credit public.invoices)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_final public.invoices;
  v_deposit public.invoices;
  v_number text;
begin
  if p_credit.credit_of_invoice_id is null then return null; end if;
  v_number := public.deposit_deducted_by(p_credit.credit_of_invoice_id);
  if v_number is not null then return v_number; end if;
  select * into v_final from public.invoices i where i.id = p_credit.credit_of_invoice_id;
  for v_deposit in
    select i.* from public.invoices i
     where i.workspace_id = p_credit.workspace_id
       and i.id in (select (l #>> '{commercial,deposit,invoice_id}')::uuid from jsonb_array_elements(p_credit.lines) l
                     where l #>> '{commercial,deposit,role}' = 'deducted') loop
    if v_deposit.voided_at is not null then return v_deposit.number; end if;
    v_number := public.deposit_deducted_by(v_deposit.id, v_final.id);
    if v_number is not null then return v_number; end if;
    -- a credit note from before the final invoice is in its line already, so what is left is compared, not whether one exists
    if v_deposit.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                          where c.workspace_id = v_deposit.workspace_id and c.credit_of_invoice_id = v_deposit.id
                                            and c.voided_at is null), 0)
       <> (select -sum((l ->> 'amount_cents')::bigint) from jsonb_array_elements(v_final.lines) l
            where l #>> '{commercial,deposit,invoice_id}' = v_deposit.id::text) then
      return coalesce((select c.number from public.invoices c
                        where c.workspace_id = v_deposit.workspace_id and c.credit_of_invoice_id = v_deposit.id and c.voided_at is null
                        order by c.issued_at desc limit 1), v_deposit.number);
    end if;
  end loop;
  if exists (select 1 from jsonb_array_elements(p_credit.lines) l where l #>> '{commercial,deposit,role}' = 'deducted')
     and exists (
       select 1 from (
         select l from jsonb_array_elements(v_final.lines) l
         union all
         select l from public.invoices n cross join lateral jsonb_array_elements(n.lines) l
          where n.workspace_id = v_final.workspace_id and n.credit_of_invoice_id = v_final.id and n.voided_at is null
            and n.id <> p_credit.id) x
        group by (x.l ->> 'vat_percent')::numeric, x.l ->> 'vat_category'
       having sum((x.l #>> '{commercial,amounts,gross_minor}')::bigint) < 0) then
    return v_final.number;
  end if;
  return null;
end
$fn$;

-- The accepted totals [p_totals] less the deposit lines of a previewed invoice [p_lines]: what the final invoice should
-- come to. Without such a line they are the accepted totals, untouched.
create function public.document_totals_less_deposit(p_totals jsonb, p_lines jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  with off as (
    select (l ->> 'vat_percent')::numeric as percent, l ->> 'vat_category' as category,
           sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::bigint as gross,
           sum((l #>> '{commercial,amounts,net_minor}')::bigint)::bigint as net
      from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]' end) l
     where l #>> '{commercial,deposit,role}' = 'deducted' group by 1, 2)
  select case when not exists (select 1 from off) then p_totals else p_totals || jsonb_build_object(
    'total_cents', (p_totals ->> 'total_cents')::bigint + (select sum(gross) from off)::bigint,
    'vat_totals', (select jsonb_agg(case when f.gross is null then x.t else x.t || jsonb_build_object(
                       'gross_cents', (x.t ->> 'gross_cents')::bigint + f.gross, 'net_cents', (x.t ->> 'net_cents')::bigint + f.net,
                       'vat_cents', (x.t ->> 'vat_cents')::bigint + f.gross - f.net) end order by x.o)
                     from jsonb_array_elements(p_totals -> 'vat_totals') with ordinality x (t, o)
                     left join off f on f.percent = (x.t ->> 'percent')::numeric and f.category = x.t ->> 'category')) end
$fn$;

revoke execute on function public.quote_deposit_supported(uuid) from public, anon, authenticated;
revoke execute on function public.quote_deposit_subject(text, numeric, text) from public, anon, authenticated;
revoke execute on function public.deposit_deduction_label(text, text, boolean) from public, anon, authenticated;
revoke execute on function public.quote_deposit_is_arrhes(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.quote_deposit_standing(uuid) from public, anon, authenticated;
revoke execute on function public.quote_deposit_json(uuid) from public, anon, authenticated;
revoke execute on function public.quote_deposit_split(jsonb, jsonb, bigint) from public, anon, authenticated;
revoke execute on function public.quote_deposit_draft_lines(public.customer_quotes, uuid, numeric, bigint) from public, anon, authenticated;
revoke execute on function public.quote_deposit_as_asked(jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.quote_deposit_quote(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts, jsonb, text) from public, anon, authenticated;
revoke execute on function public.document_totals_less_deposit(jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.deposit_deducted_by(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.credit_note_kept_by(public.invoices) from public, anon, authenticated;
revoke execute on function public.credit_note_lacks_deposit_line(public.invoices, jsonb) from public, anon, authenticated;
revoke execute on function public.prepare_quote_deposit_v1(uuid, uuid, numeric, bigint, date) from public, anon;
grant execute on function public.prepare_quote_deposit_v1(uuid, uuid, numeric, bigint, date) to authenticated;
revoke execute on function public.issue_quote_deposit_v1(uuid, uuid, integer, uuid, text) from public, anon;
grant execute on function public.issue_quote_deposit_v1(uuid, uuid, integer, uuid, text) to authenticated;

-- ── 7. the functions that exist ──
-- The deposit's draft changes only through the quote too, and never moves to another quote.
-- restates 0843
create or replace function public.quote_draft_guard() returns trigger
language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if (old.origin_quote_id is not null or old.deposit_quote_id is not null)
     and coalesce(current_setting('deskilo.quote_conversion', true), '') is distinct from old.id::text then
    raise exception 'an invoice draft that came from a quote changes only through the quote'
      using errcode = 'DKQ09';
  end if;
  if tg_op = 'UPDATE' and (new.origin_quote_id is distinct from old.origin_quote_id
                           or new.deposit_quote_id is distinct from old.deposit_quote_id) then
    raise exception 'the quote of an invoice draft never changes' using errcode = 'DKQ09';
  end if;
  return case tg_op when 'DELETE' then old else new end;
end
$fn$;
revoke execute on function public.quote_draft_guard() from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- Each patch is one line of the function's own code: the issuer marks the deposit's lines and takes a deposit off, the
-- previews and the issuing compare with the accepted totals less it, the quote and the order say it, and crediting or
-- marking void keeps a deposit that an invoice takes off.
do $patch$
declare
  p record;
  v_def text;
begin
  for p in select * from (values
    (1, 'public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)',
     $o$      v_lines := v_lines || jsonb_build_array(v_out -> 'line');$o$,
     $n$      if p_draft.deposit_quote_id is not null then
        v_out := jsonb_set(v_out, '{line,commercial,deposit}', jsonb_build_object('role', 'asked', 'for', v_in #>> '{deposit,for}'));
      end if;
      v_lines := v_lines || jsonb_build_array(v_out -> 'line');$n$),
    (2, 'public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)',
     $o$  if v_total > 2000000000 then v_missing := v_missing || 'total_amount'::text; end if;$o$,
     $n$  -- the paid deposit of the quote behind this invoice, below zero after the draft's own lines
  v_out := public.standalone_invoice_deposit_lines(p_draft, case when cardinality(v_missing) = 0 then v_lines end, v_ws.currency_code);
  v_missing := v_missing || array(select jsonb_array_elements_text(v_out -> 'missing'));
  v_lines := v_lines || (v_out -> 'lines');
  v_total := v_total + coalesce((select sum((l ->> 'amount_cents')::bigint) from jsonb_array_elements(v_out -> 'lines') l), 0)::bigint;
  if v_total > 2000000000 then v_missing := v_missing || 'total_amount'::text; end if;$n$),
    (3, 'public.prepare_quote_conversion_v1(uuid, uuid, date, date)',
     $o$ is distinct from (v_rev.frozen #>> '{totals,total_cents}')$o$,
     $n$ is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') ->> 'total_cents')$n$),
    (4, 'public.prepare_quote_conversion_v1(uuid, uuid, date, date)',
     $o$ is distinct from (v_rev.frozen #> '{totals,vat_totals}'),$o$,
     $n$ is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') -> 'vat_totals'),$n$),
    (5, 'public.prepare_quote_conversion_v1(uuid, uuid, date, date)',
     $o$    'preview', v_preview,$o$,
     $n$    'preview', v_preview, 'deposit', public.quote_deposit_json(v_q.id),$n$),
    (6, 'public.prepare_order_invoice_v1(uuid, uuid, date, date)',
     $o$ is distinct from (v_rev.frozen #>> '{totals,total_cents}')$o$,
     $n$ is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') ->> 'total_cents')$n$),
    (7, 'public.prepare_order_invoice_v1(uuid, uuid, date, date)',
     $o$ is distinct from (v_rev.frozen #> '{totals,vat_totals}'),$o$,
     $n$ is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') -> 'vat_totals'),$n$),
    (8, 'public.prepare_order_invoice_v1(uuid, uuid, date, date)',
     $o$    'preview', v_preview,$o$,
     $n$    'preview', v_preview, 'deposit', public.quote_deposit_json(v_o.origin_quote_id),$n$),
    (9, 'public.convert_customer_quote_v1(uuid, uuid, integer, uuid, text)',
     $o$  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);$o$,
     $n$  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  v_rev.frozen := jsonb_set(v_rev.frozen, '{totals}', public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_prep #> '{preview,lines}'));$n$),
    (10, 'public.invoice_customer_order_v1(uuid, uuid, integer, uuid, text)',
     $o$  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);$o$,
     $n$  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  v_rev.frozen := jsonb_set(v_rev.frozen, '{totals}', public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_prep #> '{preview,lines}'));$n$),
    (11, 'public.customer_quote_json(public.customer_quotes)',
     $o$    'quote_id', q.id, 'subject_id', q.subject_member_id, 'reference', q.reference, 'status', q.status,$o$,
     $n$    'quote_id', q.id, 'subject_id', q.subject_member_id, 'reference', q.reference, 'status', q.status,
    -- the deposit that stands on it, null without one
    'deposit', public.quote_deposit_json(q.id),$n$),
    (12, 'public.customer_order_json(public.customer_orders)',
     $o$    'origin_quote_id', o.origin_quote_id,$o$,
     $n$    'origin_quote_id', o.origin_quote_id,
    -- the deposit that stands on the quote it was made from, null without one
    'deposit', public.quote_deposit_json(o.origin_quote_id),$n$),
    (13, 'public.invoice_credit_note_lines_core(uuid, uuid, uuid, jsonb, public.members, text, jsonb)',
     $o$  if p_goods is not null then$o$,
     $n$  if public.deposit_deducted_by(p_invoice_id) is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_deducted:' || public.deposit_deducted_by(p_invoice_id);
  end if;
  if p_goods is not null then$n$),
    (14, 'public.invoice_credit_note_lines_core(uuid, uuid, uuid, jsonb, public.members, text, jsonb)',
     $o$  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;$o$,
     $n$  if public.credit_note_lacks_deposit_line(v_inv, v_lines) then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_line';
  end if;
  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;$n$),
    (15, 'public.invoice_credit_note_whole_core(uuid, uuid, public.members, uuid)',
     $o$  select coalesce(sum((l #>> '{commercial,amounts,gross_minor}')::bigint), 0) into v_total from jsonb_array_elements(v_inv.lines) l;$o$,
     $n$  if public.deposit_deducted_by(p_invoice_id) is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_deducted:' || public.deposit_deducted_by(p_invoice_id);
  end if;
  select coalesce(sum((l #>> '{commercial,amounts,gross_minor}')::bigint), 0) into v_total from jsonb_array_elements(v_inv.lines) l;$n$),
    -- the order issuing and crediting take: the business first, then the invoice's row, read again once both are held
    (16, 'public.void_invoice(uuid)',
     $o$  v_actor := public.issuing_member(v_invoice.workspace_id);$o$,
     $n$  v_actor := public.issuing_member(v_invoice.workspace_id);
  perform pg_advisory_xact_lock(hashtext(v_invoice.workspace_id::text));
  select * into v_invoice from public.invoices where id = p_invoice_id for update;$n$),
    (17, 'public.void_invoice(uuid)',
     $o$  perform 1 from public.invoices where id = p_invoice_id for update;$o$,
     $n$  perform 1 from public.invoices where id = p_invoice_id for update;
  if coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)) is not null then
    raise exception 'an invoice takes this deposit off' using errcode = 'DKI04', detail = jsonb_build_object('reason', 'deposit_deducted',
      'number', coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)))::text;
  end if;$n$),
    -- a credit note that comes to exactly zero is posted as what it is
    (18, 'public.compute_postings(uuid, uuid, date, date)',
     $o$      case when i.total_cents < 0 then 'credit_note' else 'invoice' end, v_day,$o$,
     $n$      case when i.total_cents < 0 or i.credit_of_invoice_id is not null then 'credit_note' else 'invoice' end, v_day,$n$)) x (n, fn, old, new) order by n loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(p.fn::regprocedure), p.old, p.new);
    if v_def is null then
      raise exception '1404: anchor % of % is not found exactly once', p.n, p.fn using errcode = 'P0001';
    end if;
    execute v_def;
  end loop;
end
$patch$;

select public.set_deskilo_schema_version(1404);
