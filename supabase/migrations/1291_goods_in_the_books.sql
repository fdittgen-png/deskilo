-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two more kinds of entry a book can map. An app of the last release leaves a mapping of a kind it does not know out
--  of its list and says so; a book that maps neither kind has the journal it had.)
--
-- Goods and services in the books: the sale of goods and the purchase of goods for resale book to their own accounts.
--
--   * Two kinds of entry, `revenue_goods` and `purchases_goods`. An invoice line whose supply is goods books its net
--     to the first, a purchase line bought for resale books to the second. Where a book has no usable account for the
--     kind on the day, the entry is written as before (`revenue`, `stock`): neither kind is required, neither blocks.
--   * The tax of a rate group follows its base: the part of the goods is written right after the goods, the rest
--     right after the services, so an export that reads a line with its tax reads both.
--   * The French suggested chart has 707000 and 607000. The other countries keep one account.

alter table public.book_mappings drop constraint if exists book_mappings_role_check;
alter table public.book_mappings add constraint book_mappings_role_check check (role ~
  '^(customers|suppliers|revenue|revenue_goods|bank|vat_output|vat_input|vat_pending|expenses|purchases_goods|write_off|cash_discount|clearing|fees|fixed_assets|stock|prepayments|deposits)(:[A-Za-z0-9_.-]{1,40})?$');

-- restates 0587: the two kinds, revenue_goods and purchases_goods
create or replace function public.book_role_account_type(p_role text)
returns text language sql immutable set search_path = public as $$
  select case when p_role ~ '^[a-z_]+(:[A-Za-z0-9_.-]{1,40})?$' then
    case split_part(p_role, ':', 1)
      when 'customers' then 'asset'
      when 'bank' then 'asset'
      when 'vat_input' then 'asset'
      when 'clearing' then 'asset'
      when 'fixed_assets' then 'asset'
      when 'stock' then 'asset'
      when 'prepayments' then 'asset'
      when 'deposits' then 'asset'
      when 'suppliers' then 'liability'
      when 'vat_output' then 'liability'
      when 'vat_pending' then 'liability'
      when 'revenue' then 'income'
      when 'revenue_goods' then 'income'
      when 'expenses' then 'expense'
      when 'purchases_goods' then 'expense'
      when 'write_off' then 'expense'
      when 'cash_discount' then 'expense'
      when 'fees' then 'expense'
    end
  end;
$$;
revoke execute on function public.book_role_account_type(text) from public, anon;

-- The kind of entry goods book to on a day: `p_role` where the book has an account for it, else `p_fallback`. It
-- answers for a kind nobody has to map, so an account that takes no posting is read as none at all.
create or replace function public.posting_goods_role(
  p_issuer_site_id uuid, p_role text, p_fallback text, p_qualifier text, p_day date
) returns text language sql stable security definer set search_path = public as $$
  select case when a.problem is null then p_role else p_fallback end
    from public.posting_account(p_issuer_site_id, p_role, p_qualifier, p_day) a;
$$;
revoke execute on function public.posting_goods_role(uuid, text, text, text, date) from public, anon, authenticated;

-- What the goods among a document's lines come to, net and tax, at one rate and category; without a rate, on a
-- document that states no tax, all of them. The amounts are the ones frozen on the line, which the document's own
-- totals are the sum of; a line without them is a line of before goods were sold.
create or replace function public.posting_goods_part(p_lines jsonb, p_percent numeric, p_category text)
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object(
           'net', coalesce(sum(case when p_percent is null then (l #>> '{commercial,amounts,gross_minor}')::bigint
                                    else (l #>> '{commercial,amounts,net_minor}')::bigint end), 0),
           'vat', coalesce(sum((l #>> '{commercial,amounts,tax_minor}')::bigint) filter (where p_percent is not null), 0))
    from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) l
   where l #>> '{commercial,supply}' = 'goods'
     and (p_percent is null
          or ((l ->> 'vat_percent')::numeric = p_percent
              and coalesce(nullif(l ->> 'vat_category', ''), 'S') = coalesce(nullif(p_category, ''), 'S')));
$$;
revoke execute on function public.posting_goods_part(jsonb, numeric, text) from public, anon, authenticated;

-- The credit side of one rate group of a sale: the net and its tax, services first, then the goods
-- (`posting_goods_part`) where the book has an account for them.
create or replace function public.posting_sale_lines(
  p_issuer_site_id uuid, p_day date, p_group text, p_net bigint, p_vat bigint, p_vat_role text, p_goods jsonb
) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_net bigint := 0;
  v_vat bigint := 0;
  -- tax that waits for its tax point waits on one account, whatever its rate
  v_vat_group text := case when p_vat_role = 'vat_pending' then null else p_group end;
begin
  if public.posting_goods_role(p_issuer_site_id, 'revenue_goods', 'revenue', p_group, p_day) = 'revenue_goods' then
    v_net := (p_goods ->> 'net')::bigint;
    v_vat := (p_goods ->> 'vat')::bigint;
  end if;
  return public.posting_line(p_issuer_site_id, 'revenue', p_group, p_day, p_net - v_net, false)
      || public.posting_line(p_issuer_site_id, p_vat_role, v_vat_group, p_day, p_vat - v_vat, false)
      || public.posting_line(p_issuer_site_id, 'revenue_goods', p_group, p_day, v_net, false)
      || public.posting_line(p_issuer_site_id, p_vat_role, v_vat_group, p_day, v_vat, false);
end;
$$;
revoke execute on function public.posting_sale_lines(uuid, date, text, bigint, bigint, text, jsonb)
  from public, anon, authenticated;

-- restates 1287: 9 of 440 lines change
create or replace function public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_postings jsonb := '[]'::jsonb;
  v_blockers jsonb := '{}'::jsonb;
  i record;
  m record;
  t record;
  v_lines jsonb;
  v_gross bigint;
  v_paid bigint;
  v_spent bigint;
  v_day date;
  v_rest bigint;
  v_left bigint;
  v_part bigint;
  v_tax bigint;
  v_n int;
  v_k int;
  d record;
  pl record;
  pay record;
  v_sign int;
  v_net bigint;
  v_rec bigint;
  v_grp text;
  v_default boolean;
  v_unqualified boolean;
  v_tz text;
  v_points jsonb;
  v_deferred uuid[];
  v_vat_role text;
  rel record;
  v_space text;
  v_converted jsonb;
  v_entry record;
  v_fx public.document_exchange_rates;
  -- the days of the periods closed while the books counted in UTC
  v_utc_days datemultirange;
  -- the days on which documents without a site have no issuer
  v_unissued datemultirange := '{}';
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  select s.country_code, s.is_default into v_country, v_default from public.sites s
   where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id;
  if not found then raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown'; end if;

  -- A document that names no site is the default site's. It has no issuer
  -- where the business has no default site, and in a period that was closed
  -- and exported while it had none. Such documents are computed as if this
  -- issuer answered for them, then taken out again and named (below), so
  -- the rules that find them are written once.
  if v_default then
    select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_unissued
      from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.issuer_missing and bp.reopened_at is null;
  elsif (public.default_site(p_workspace_id)).id is null then
    v_default := true;
    v_unissued := '{(,)}';
  end if;

  -- ── the tax points (0521) ─────────────────────────────────────────────
  -- The declaration's own engine (`vat_return_amounts`, 0402) dates the
  -- output tax of every invoice. Tax not exactly due on the invoice day
  -- waits on `vat_pending` and is released to `vat_output:<group>` on each
  -- tax point, as the FEC does it (`fec_writer.dart`).
  select coalesce(nullif(w.timezone, ''), 'UTC'), w.currency_code into v_tz, v_space
    from public.workspaces w where w.id = p_workspace_id;
  -- Reopened periods count too: their documents may not slip into a period
  -- closed since then.
  select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_utc_days
    from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.days_in_utc;
  select coalesce(jsonb_agg(jsonb_build_object('id', a.invoice_id, 'on', a.tax_point, 'percent', a.percent,
                                               'category', a.category, 'vat', a.gross_cents - a.net_cents)), '[]'::jsonb)
    into v_points
    from public.vat_return_amounts(p_workspace_id, '1900-01-01', '9999-12-31') a;
  with pts as (
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, (e ->> 'vat')::bigint as vat
      from jsonb_array_elements(v_points) e
  ), docs as (
    select inv.id, (inv.issued_at at time zone v_tz)::date as issued,
           coalesce((select sum((e ->> 'vat_cents')::bigint)
                       from jsonb_array_elements(coalesce(inv.vat_totals, '[]'::jsonb)) e), 0) as vat
      from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
  )
  select coalesce(array_agg(docs.id), '{}') into v_deferred
    from docs
   where docs.vat <> 0
     and (exists (select 1 from pts where pts.id = docs.id and pts.vat <> 0 and pts.d <> docs.issued)
          or coalesce((select sum(pts.vat) from pts where pts.id = docs.id and pts.d = docs.issued), 0) <> docs.vat);

  -- ── the documents of the period ───────────────────────────────────────
  for i in
    select inv.* from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null
       and coalesce(inv.kind, '') <> 'settlement'
       and public.posting_day(inv.issued_at, v_tz, v_utc_days) between p_from and p_to
     order by inv.issued_at, inv.number
  loop
    v_day := public.posting_day(i.issued_at, v_tz, v_utc_days);
    v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                           from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) e), i.total_cents);
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then v_gross := i.total_cents; end if;
    select coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'payment'), 0),
           coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'expense'), 0)
      into v_paid, v_spent
      from jsonb_array_elements(coalesce(i.lines, '[]'::jsonb)) l
     where coalesce((l ->> 'vat_percent')::numeric, 0) = 0 and (l ->> 'amount_cents')::bigint < 0;
    if v_gross - v_paid - v_spent <> i.total_cents then
      v_blockers := v_blockers || jsonb_build_object('unbalanced:' || i.number,
        jsonb_build_object('block', 'unbalanced', 'subject', i.number));
      continue;
    end if;
    v_lines := public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_gross, true);
    for t in
      select (e ->> 'net_cents')::bigint as net, (e ->> 'vat_cents')::bigint as vat,
             (e ->> 'percent')::numeric as percent, coalesce(e ->> 'category', 'S') as category,
             nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                              coalesce(e ->> 'category', 'S'), v_day), '') as grp
        from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
       order by n
    loop
      v_vat_role := case when i.id = any(v_deferred) then 'vat_pending' else 'vat_output' end;
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, t.grp, t.net, t.vat, v_vat_role,
        public.posting_goods_part(i.lines, t.percent, t.category));
    end loop;
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, null, i.total_cents, 0, 'vat_output',
        public.posting_goods_part(i.lines, null, null));
    end if;
    v_postings := v_postings || public.posting_entry('sales',
      case when i.total_cents < 0 then 'credit_note' else 'invoice' end, v_day, i.id, i.number, i.currency, v_lines);
    if v_paid <> 0 then
      v_postings := v_postings || public.posting_entry('bank', 'receipt', v_day, i.id, i.number, i.currency,
        public.posting_line(p_issuer_site_id, 'bank', null, v_day, v_paid, true)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_paid, false));
    end if;
    -- A netted expense credit (v_spent) books nothing here (0524): the
    -- member's receipt booked the expense against the member's account
    -- when it was approved, and the netting only settles that account.
  end loop;

  -- ── receipts and write-offs dated in the period ───────────────────────
  -- A settlement's payment is allocated to its sources, oldest first and to
  -- the cent (accounting_view.dart); the settlement itself books nothing.
  for m in
    with own as (
      -- A refunded credit note's match holds the amount paid OUT, positive
      -- (0436): it is money leaving the bank, signed as such.
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals,
             (case when x.resolution = 'refunded' and inv.total_cents < 0 and x.paid_cents > 0
                   then -x.paid_cents else x.paid_cents end)::bigint as paid,
             x.matched_at, x.writeoff_at,
             public.provider_receipt_split(inv.id, x.payment_ledger_id, x.paid_cents) as clearing
        from public.invoices inv
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed'
       where inv.workspace_id = p_workspace_id
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), alloc as (
      select src.id, src.number, src.currency, src.total_cents, src.vat_totals,
             greatest(least(src.total_cents::bigint,
                            x.paid_cents - coalesce(sum(s.total) over (
                              partition by st.id order by s.n rows between unbounded preceding and 1 preceding), 0)),
                      0)::bigint as paid,
             x.matched_at, x.writeoff_at, '[]'::jsonb as clearing
        from public.invoices st
        join public.invoice_matches x on x.invoice_id = st.id and x.status = 'confirmed'
        cross join lateral (
          select (e ->> 'invoice_id')::uuid as invoice_id, (e ->> 'total_cents')::bigint as total, n
            from jsonb_array_elements(coalesce(st.settles, '[]'::jsonb)) with ordinality y(e, n)) s
        join public.invoices src on src.id = s.invoice_id
       where st.workspace_id = p_workspace_id and st.kind = 'settlement' and st.voided_at is null
    )
    select * from own union all select * from alloc where paid > 0
  loop
    v_day := public.posting_day(m.matched_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and m.paid <> 0 then
      v_postings := v_postings || public.posting_bank_entry(p_workspace_id, m.id, public.posting_entry('bank',
        case when m.paid < 0 then 'refund' else 'receipt' end, v_day, m.id, m.number, m.currency,
        public.provider_clearing_lines(p_issuer_site_id, v_day, m.paid, m.clearing)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.paid, false)));
    end if;
    v_rest := m.total_cents - m.paid;
    v_day := public.posting_day(m.writeoff_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and v_rest > 0 then
      v_lines := '[]'::jsonb;
      v_n := greatest(jsonb_array_length(coalesce(m.vat_totals, '[]'::jsonb)), 1);
      v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                             from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) e), 0);
      v_left := v_rest;
      v_k := 0;
      for t in
        select ((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint) as gross,
               (e ->> 'vat_cents')::bigint as vat,
               nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                                coalesce(e ->> 'category', 'S'), v_day), '') as grp
          from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
         order by n
      loop
        v_k := v_k + 1;
        v_part := case when v_k = v_n or v_gross = 0 then v_left else (v_rest * t.gross) / v_gross end;
        v_left := v_left - v_part;
        v_tax := case when t.gross = 0 then 0 else (v_part * t.vat) / t.gross end;
        -- A deferred invoice's unpaid tax never left vat_pending (0526).
        v_lines := v_lines
          || public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_part - v_tax, true)
          || case when m.id = any(v_deferred)
                  then public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_tax, true)
                  else public.posting_line(p_issuer_site_id, 'vat_output', t.grp, v_day, v_tax, true) end;
      end loop;
      if v_k = 0 then
        v_lines := public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_rest, true);
      end if;
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_rest, false);
      v_postings := v_postings || public.posting_entry('other', 'write_off', v_day, m.id, m.number, m.currency, v_lines);
    end if;
  end loop;

  -- ── a provider's fee and payout through its clearing account (0698) ──
  if v_default then
    v_postings := v_postings
      || public.provider_settlement_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_country, v_tz, v_space);
  end if;

  -- ── the output tax released on its tax points (0521) ──────────────────
  for rel in
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, inv.number, inv.currency,
           nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                            coalesce(e ->> 'category', 'S'), (e ->> 'on')::date), '') as grp,
           sum((e ->> 'vat')::bigint)::bigint as vat
      from jsonb_array_elements(v_points) e
      join public.invoices inv on inv.id = (e ->> 'id')::uuid
     where (e ->> 'id')::uuid = any(v_deferred)
       and (e ->> 'on')::date between p_from and p_to
     group by 1, 2, 3, 4, 5
    having sum((e ->> 'vat')::bigint) <> 0
     order by 2, 3, 5
  loop
    v_postings := v_postings || public.posting_entry('other', 'vat_release', rel.d, rel.id, rel.number, rel.currency,
      public.posting_line(p_issuer_site_id, 'vat_pending', null, rel.d, rel.vat, true)
      || public.posting_line(p_issuer_site_id, 'vat_output', rel.grp, rel.d, rel.vat, false));
  end loop;

  -- ── purchases and the money paid on them (0519, 0524) ─────────────────
  -- A purchase document names no issuer: the workspace's default issuer
  -- books it. A supplier's bill is owed to `suppliers`; a member's receipt
  -- is credited to the member's account (`customers`), which an invoice
  -- later nets or a reimbursement pays.
  if v_default then
    for d in
      select pd.* from public.purchase_documents pd
       where pd.workspace_id = p_workspace_id and pd.state = 'approved'
         and (pd.kind = 'member_receipt'
              or (pd.kind in ('bill', 'credit_note')
                  and exists (select 1 from public.purchase_obligations o
                               where o.purchase_id = pd.id and o.creditor_kind = 'supplier')))
         and coalesce(pd.original_date, pd.received_on) between p_from and p_to
       order by coalesce(pd.original_date, pd.received_on), pd.original_reference
    loop
      v_day := coalesce(d.original_date, d.received_on);
      v_sign := case when d.kind = 'credit_note' then -1 else 1 end;
      v_lines := '[]'::jsonb;
      v_gross := 0;
      -- A taxed line whose deductible share is not qualified yet is never
      -- guessed: the bill waits, named.
      v_unqualified := exists (select 1 from public.purchase_lines q
                                where q.purchase_id = d.id and coalesce(q.tax_cents, 0) <> 0
                                  and q.recoverable_tax_cents is null);
      if v_unqualified then
        v_blockers := v_blockers || jsonb_build_object('unclassifiedTax:' || d.original_reference,
          jsonb_build_object('block', 'unclassifiedTax', 'subject', d.original_reference));
        continue;
      end if;
      for pl in select * from public.purchase_lines where purchase_id = d.id order by line_no loop
        v_tax := coalesce(pl.tax_cents, 0);
        v_rec := coalesce(pl.recoverable_tax_cents, 0);
        v_net := coalesce(pl.net_cents, pl.gross_cents - v_tax);
        v_gross := v_gross + pl.gross_cents;
        v_grp := case when pl.tax_rate_percent is null then null
                      else nullif(public.posting_rate_group(v_country, pl.tax_rate_percent, 'S', v_day), '') end;
        -- What the line is for decides its debit (0587): equipment, stock,
        -- a prepayment or a deposit is not an operating cost; an unmapped
        -- role blocks, named, instead of falling back to `expenses`. Goods
        -- for resale are a purchase of goods where the book maps that kind.
        v_lines := v_lines || public.posting_line(p_issuer_site_id,
          case pl.recognition_kind
            when 'asset' then 'fixed_assets'
            when 'stock' then public.posting_goods_role(p_issuer_site_id, 'purchases_goods', 'stock', null, v_day)
            when 'prepayment' then 'prepayments'
            when 'deposit' then 'deposits'
            else 'expenses' end, null, v_day,
                                                  v_sign * (v_net + v_tax - v_rec), true);
        if v_rec <> 0 then
          v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, v_day, v_sign * v_rec, true);
        end if;
      end loop;
      v_lines := v_lines || public.posting_line(p_issuer_site_id,
        case when d.kind = 'member_receipt' then 'customers' else 'suppliers' end,
        null, v_day, v_sign * v_gross, false);
      v_postings := v_postings || public.posting_entry('purchases',
        case when d.kind = 'member_receipt' then 'member_receipt'
             when v_sign < 0 then 'supplier_credit_note' else 'supplier_bill' end,
        v_day, d.id, d.original_reference, d.currency, v_lines);
    end loop;

    for pay in
      select a.amount_cents::bigint as amount, pd.id, pd.original_reference, pd.currency,
             coalesce(p.reported_paid_on, public.posting_day(a.created_datetime, v_tz, v_utc_days)) as paid_on,
             o.creditor_kind, a.payment_id
        from public.purchase_settlement_allocations a
        join public.purchase_obligations o on o.id = a.obligation_id
        join public.purchase_documents pd on pd.id = o.purchase_id
        left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_workspace_id and a.kind = 'payment'
         and pd.state = 'approved' and pd.kind in ('bill', 'credit_note', 'member_receipt')
         and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
       order by 5, a.created_datetime, a.id
    loop
      if pay.paid_on between p_from and p_to then
        v_postings := v_postings || jsonb_build_array((public.posting_entry('bank',
          case when pay.creditor_kind = 'member' then 'reimbursement' else 'supplier_payment' end,
          pay.paid_on, pay.id, pay.original_reference, pay.currency,
          public.posting_line(p_issuer_site_id,
            case when pay.creditor_kind = 'member' then 'customers' else 'suppliers' end,
            null, pay.paid_on, pay.amount, true)
          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false)) -> 0)
          || public.bank_line_out_facts(p_workspace_id, pay.payment_id));
      end if;
    end loop;
  end if;

  -- ── the acquisition tax of a service bought abroad (0622) ────────────
  -- Dr vat_input (deductible) and Dr expenses (the rest) / Cr vat_output
  -- (the tax owed), on the expense's tax point (#3152).
  if v_default then
    for t in
      select a.expense_id, a.tax_point, a.percent,
             (sum(a.gross_cents - a.net_cents) filter (where a.category = 'acquisition'))::bigint as owed,
             coalesce(sum(a.gross_cents - a.net_cents) filter (where a.category in ('S', 'asset')), 0)::bigint as deductible
        from public.vat_input_amounts(p_workspace_id, p_from, p_to) a
       group by a.expense_id, a.tax_point, a.percent
      having count(*) filter (where a.category = 'acquisition') > 0
       order by a.tax_point, a.expense_id
    loop
      v_grp := public.posting_rate_group(v_country, t.percent, 'S', t.tax_point);
      v_postings := v_postings || public.posting_entry('purchases', 'acquisition_tax', t.tax_point,
        t.expense_id, left(t.expense_id::text, 8),
        (select ws.currency_code from public.workspaces ws where ws.id = p_workspace_id),
        public.posting_line(p_issuer_site_id, 'vat_input', v_grp, t.tax_point, t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'expenses', null, t.tax_point, t.owed - t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, t.tax_point, t.owed, false));
    end loop;
  end if;

  -- ── what no issuer answers for: taken out, counted and named ──────────
  if not isempty(v_unissued) then
    select coalesce(jsonb_agg(e.p order by e.n) filter (where not e.left_out), '[]'::jsonb),
           count(distinct e.p ->> 'document_id') filter (where e.left_out),
           (array_agg(coalesce(nullif(e.p ->> 'document_number', ''), e.p ->> 'document_id')
                      order by e.p ->> 'date', e.n) filter (where e.left_out))[1]
      into v_postings, v_n, v_grp
      from (select x.p, x.n,
                   (x.p ->> 'date')::date <@ v_unissued
                   and not exists (select 1 from public.invoices inv
                                    where inv.id = (x.p ->> 'document_id')::uuid
                                      and inv.site_id = p_issuer_site_id) as left_out
              from jsonb_array_elements(v_postings) with ordinality x(p, n)) e;
    if v_n > 0 then
      v_blockers := v_blockers || jsonb_build_object('documents_without_issuer',
        jsonb_build_object('block', 'documents_without_issuer', 'subject', v_grp, 'count', v_n));
    end if;
  end if;

  -- ── a purchase in another currency, at its recorded rate ──────────────
  -- A purchase document in another currency than the space's is booked,
  -- with its payments, in the space's currency at the rate recorded with it
  -- (`posting_at_rate`); each line keeps its original amount and the entry
  -- names its original currency and rate. Without a recorded rate the
  -- entry blocks, named `reference (currency)`. An invoice is issued in the
  -- space's currency and passes as it is.
  v_converted := '[]'::jsonb;
  for v_entry in select p from jsonb_array_elements(v_postings) p loop
    if v_entry.p ->> 'currency' = v_space
       or v_entry.p ->> 'kind' not in ('supplier_bill', 'supplier_credit_note', 'member_receipt',
                                 'supplier_payment', 'reimbursement') then
      v_converted := v_converted || jsonb_build_array(v_entry.p);
      continue;
    end if;
    select * into v_fx from public.document_exchange_rates x
     where x.workspace_id = p_workspace_id and x.document_kind = 'purchase'
       and x.document_id = (v_entry.p ->> 'document_id')::uuid
       and x.currency = v_entry.p ->> 'currency' and x.functional_currency = v_space;
    if v_fx.id is null then
      v_grp := coalesce(nullif(v_entry.p ->> 'document_number', ''), v_entry.p ->> 'document_id')
               || ' (' || (v_entry.p ->> 'currency') || ')';
      v_blockers := v_blockers || jsonb_build_object('missingRate:' || v_grp,
        jsonb_build_object('block', 'missingRate', 'subject', v_grp));
      continue;
    end if;
    v_converted := v_converted || jsonb_build_array(
      public.posting_at_rate(v_entry.p, v_space, v_fx.rate, v_fx.rate_date, v_fx.source));
  end loop;
  v_postings := v_converted;

  -- ── what blocks, each named once ──────────────────────────────────────
  select v_blockers || coalesce(jsonb_object_agg(b ->> 'block' || ':' || (b ->> 'subject'), b), '{}'::jsonb)
    into v_blockers
    from jsonb_array_elements(v_postings) p, jsonb_array_elements(p -> 'lines') l,
         lateral (select l -> 'blocked' as b) q
   where l ? 'blocked';

  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to),
    'postings', coalesce((
      select jsonb_agg(jsonb_set(p, '{lines}', coalesce((
               select jsonb_agg(l order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n)
                where not l ? 'blocked'), '[]'::jsonb))
             order by (p ->> 'date'), array_position(array['sales', 'bank', 'purchases', 'other'], p ->> 'journal'),
                      (p ->> 'document_number'))
        from jsonb_array_elements(v_postings) p), '[]'::jsonb),
    'blockers', coalesce((select jsonb_agg(v order by k) from jsonb_each(v_blockers) e(k, v)), '[]'::jsonb));
end;
$function$;
revoke execute on function public.compute_postings(uuid, uuid, date, date) from public, anon;

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('account_map', 'FR', 'coa/12-revenue_goods', '1900-01-01', '{"format":"coa","role":"revenue_goods","account":"707000","label":"Ventes de marchandises"}'::jsonb, 'PCG 707 Ventes de marchandises: the suggested chart keeps goods apart from services; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/13-purchases_goods', '1900-01-01', '{"format":"coa","role":"purchases_goods","account":"607000","label":"Achats de marchandises"}'::jsonb, 'PCG 607 Achats de marchandises: the suggested chart keeps goods apart from services; not yet confirmed by an accountant', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1291);
