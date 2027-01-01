-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- "Invoiced" is everything a business invoiced, the same amount in every figure.
--
--   * invoice_month answers the month an invoice counts in: its billing month, else the month it was issued on the clock of the business.
--     A credit note counts in the month it was issued, as an amount taken off, also when it credits the invoice of an earlier month.
--   * invoiced_in answers which invoices count in some months, each once and with its month. A voided invoice does not count, nor does a
--     credit note of one: there is nothing left to take off. A settlement does not count, for the invoices it carries do.
--   * The figures asked for "period between", and a standalone invoice has no period: neither it nor any credit note was in one of them.
--     The finance summary, the sales, the customers, the costs, the projects and the status of the workspace ask these two now.
--   * The finance summary and the status still answer with the two parts, what was invoiced and what was credited; a page takes the
--     one off the other. The page over the houses of an organisation has one amount for each house, so it is taken off here.
--   * Nothing is written into the period of an invoice: an issued invoice does not change. Who asks whether a month was already invoiced
--     for a member still asks the billing month alone.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── the rule ────────────────────────────────────────────────────────────────────────────────────────────────
-- Neither function sets a search path: with one, Postgres would not take them up into the query that asks, and the months would be
-- looked for without an index. Every name in them is written with its schema, and no app role may call them.
create or replace function public.invoice_month(p_period text, p_credit_of uuid, p_issued_at timestamptz, p_timezone text)
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select case when p_credit_of is null and p_period <> '' then p_period
              else to_char(p_issued_at at time zone p_timezone, 'YYYY-MM') end
$function$;
revoke execute on function public.invoice_month(text, uuid, timestamptz, text) from public, anon, authenticated, service_role;
comment on function public.invoice_month(text, uuid, timestamptz, text) is
  'The month (YYYY-MM) an invoice counts in: its billing month, else the month it was issued in the zone given; a credit note always in the month it was issued.';

create or replace function public.invoiced_in(p_workspace_id uuid, p_from text, p_to text)
 RETURNS TABLE(id uuid, month text, member_id uuid, kind text, total_cents integer, currency text, lines jsonb, vat_totals jsonb, issued_at timestamptz, last_change_at timestamptz)
 LANGUAGE sql
 STABLE
AS $function$
  -- What the figures read of an invoice comes with it, so that none of them looks for the invoice a second time.
  -- The two halves of invoice_month, each found through an index: by the billing month, and by the moment of issue
  select i.id, i.period, i.member_id, i.kind, i.total_cents, i.currency, i.lines, i.vat_totals, i.issued_at,
         i.modified_datetime -- real time: when a figure last changed is evidence
    from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
     and i.credit_of_invoice_id is null and i.period between p_from and p_to
  union all
  select i.id, public.invoice_month(i.period, i.credit_of_invoice_id, i.issued_at, coalesce(nullif(w.timezone, ''), 'UTC')),
         i.member_id, i.kind, i.total_cents, i.currency, i.lines, i.vat_totals, i.issued_at,
         i.modified_datetime -- real time: as above
    from public.workspaces w
    join public.invoices i on i.workspace_id = w.id
     and i.issued_at >= to_date(p_from, 'YYYY-MM')::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC')
     and i.issued_at < (to_date(p_to, 'YYYY-MM') + make_interval(months => 1)) at time zone coalesce(nullif(w.timezone, ''), 'UTC')
   where w.id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
     and (i.credit_of_invoice_id is not null or i.period is null or i.period = '')
     and not exists (select 1 from public.invoices o where o.id = i.credit_of_invoice_id and o.voided_at is not null)
$function$;
revoke execute on function public.invoiced_in(uuid, text, text) from public, anon, authenticated, service_role;
comment on function public.invoiced_in(uuid, text, text) is
  'The invoices and credit notes that count as invoiced from the month p_from to the month p_to (YYYY-MM), each once, with the month it counts in.';

create index if not exists invoices_workspace_issued_idx on public.invoices (workspace_id, issued_at)
  where voided_at is null and (credit_of_invoice_id is not null or period is null or period = '');

-- ── the figures ask it ──────────────────────────────────────────────────────────────────────────────────────
do $do$
declare
  v_def text := pg_get_functiondef('public.kpi_finance_summary(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to;$a$,
    $a$from public.invoiced_in(p_workspace_id, p_from, p_to) i;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$max(i.modified_datetime)$a$, $a$max(i.last_change_at)$a$);
  if v_def is null then raise exception 'kpi_finance_summary: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.kpi_sales_lines(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$i.member_id, i.period, upper($a$,
    $a$i.member_id, i.month, upper($a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id$a$,
    $a$    from public.invoiced_in(p_workspace_id, p_from, p_to) i
    join public.workspaces w on w.id = p_workspace_id$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$   where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement' and i.period between p_from and p_to
     and coalesce($a$,
    $a$   where coalesce($a$);
  if v_def is null then raise exception 'kpi_sales_lines: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.kpi_sales_quality(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$    select 1 from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null
       and i.kind <> 'settlement' and i.period between p_from and p_to
       and upper($a$,
    $a$    select 1 from public.invoiced_in(p_workspace_id, p_from, p_to) i
     where upper($a$);
  if v_def is null then raise exception 'kpi_sales_quality: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.kpi_customer_quality(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$or (mt.due_on is null and i.period between p_from and p_to))$a$,
    $a$or (mt.due_on is null and i.id in (select n.id from public.invoiced_in(p_workspace_id, p_from, p_to) n)))$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to;$a$,
    $a$from public.invoiced_in(p_workspace_id, p_from, p_to) i;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$-- Credit notes and written-off remainders, by the invoice's month, net.$a$,
    $a$-- Credit notes by the month they were issued, written-off remainders by the invoice's month, net.$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    select i.period,
$a$,
    $a$    select i.month as period,
$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$      from public.invoices i
      left join public.invoice_matches m on m.invoice_id = i.id
     where i.workspace_id = p_workspace_id and i.voided_at is null
       and i.kind <> 'settlement' and i.period between p_from and p_to
$a$,
    $a$      from public.invoiced_in(p_workspace_id, p_from, p_to) i
      left join public.invoice_matches m on m.invoice_id = i.id
$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$      from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null
       and i.kind <> 'settlement' and i.period between p_from and p_to
     group by 1$a$,
    $a$      from public.invoiced_in(p_workspace_id, p_from, p_to) i
     group by 1$a$);
  if v_def is null then raise exception 'kpi_customer_quality: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.kpi_costs_summary(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to;$a$,
    $a$from public.invoiced_in(p_workspace_id, p_from, p_to) i;$a$);
  if v_def is null then raise exception 'kpi_costs_summary: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.kpi_project_margin(uuid, text, text)'::regprocedure);
begin
  -- a credit note already counted in the month it was issued here; a month is answered by its first day
  v_def := pg_temp.anchor_replace(v_def, $a$coalesce(to_date(nullif(c.period, ''), 'YYYY-MM'), (c.issued_at at time zone (v_scope ->> 'timezone'))::date) as day$a$,
    $a$to_date(public.invoice_month(c.period, c.credit_of_invoice_id, c.issued_at, v_scope ->> 'timezone'), 'YYYY-MM') as day$a$);
  if v_def is null then raise exception 'kpi_project_margin: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

-- The status is written whole: three readings of the invoices become one, and every other line is as it was.
-- restates 0167
create or replace function public.workspace_status(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out jsonb; v_currency text; v_invoiced jsonb; v_of_member jsonb;
begin
  if not public.has_permission(p_workspace_id, 'viewFinances') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_from > p_to then
    raise exception 'periods must be YYYY-MM, from <= to' using errcode = 'DKN02', detail = 'period';
  end if;
  select currency_code into v_currency from public.workspaces where id = p_workspace_id;
  -- read once: the invoices of the months, their kinds, and what each member was invoiced
  with counted as (
    select i.member_id, i.kind, i.total_cents from public.invoiced_in(p_workspace_id, p_from, p_to) i
  )
  select (select jsonb_build_object('invoiced', coalesce(sum(c.total_cents) filter (where c.total_cents > 0), 0),
                                    'credited', coalesce(-sum(c.total_cents) filter (where c.total_cents < 0), 0)) from counted c)
           || jsonb_build_object('by_kind', (select jsonb_object_agg(k.kind, k.total)
                from (select c.kind, sum(c.total_cents) as total from counted c group by c.kind) k)),
         (select jsonb_object_agg(k.member_id, k.total)
            from (select c.member_id, sum(c.total_cents) as total from counted c where c.member_id is not null group by c.member_id) k)
    into v_invoiced, v_of_member;
  select jsonb_build_object(
    'from', p_from, 'to', p_to, 'currency', v_currency,
    'revenue', jsonb_build_object(
      'invoiced_cents', v_invoiced -> 'invoiced',
      'credit_notes_cents', v_invoiced -> 'credited',
      'by_kind', coalesce(nullif(v_invoiced -> 'by_kind', 'null'::jsonb), '{}'::jsonb),
      'repartition_charges_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'charge' and l.category = 'adjustment'
           and l.period between p_from and p_to
           and exists (select 1 from public.expense_repartitions r where r.event_id = l.event_id)), 0)),
    'payments', jsonb_build_object(
      'matched_cents', coalesce((select sum(mp.amount_cents) from public.invoice_match_payments mp
         where mp.workspace_id = p_workspace_id
           and to_char(mp.matched_at at time zone coalesce((select timezone from public.workspaces where id = p_workspace_id), 'UTC'), 'YYYY-MM') between p_from and p_to), 0),
      'received_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'credit' and l.category = 'payment'
           and l.period between p_from and p_to), 0)),
    'expenses', jsonb_build_object(
      'reimbursed_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'credit' and l.category = 'expense'
           and l.period between p_from and p_to), 0),
      'repartitioned_cents', coalesce((select sum(amount_cents) from public.expense_repartitions r
         where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.period between p_from and p_to), 0),
      'awaiting_cents', coalesce((select sum(o.amount_cents) from public.expense_occurrences o
         where o.workspace_id = p_workspace_id and o.status in ('awaiting_member','pending_validation')
           and to_char(o.due_on, 'YYYY-MM') between p_from and p_to), 0),
      'credits_granted_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'credit' and l.category = 'adjustment'
           and l.period between p_from and p_to), 0)),
    'members', coalesce((select jsonb_agg(jsonb_build_object(
        'member_id', m.id, 'member_number', m.member_number,
        'name', coalesce(nullif(m.managed_name, ''), nullif(public.profile_full_name(p), ''), p.display_name, ''),
        'subscription_pct', coalesce(m.subscription_pct, 100),
        'invoiced_cents', coalesce(v_of_member -> m.id::text, '0'::jsonb),
        'paid_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'credit' and l.category = 'payment' and l.period between p_from and p_to), 0),
        'reimbursed_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'credit' and l.category = 'expense' and l.period between p_from and p_to), 0),
        'credits_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'credit' and l.category = 'adjustment' and l.period between p_from and p_to), 0),
        'charged_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'charge' and l.period between p_from and p_to), 0)
      ) order by m.member_number)
      from public.members m left join public.profiles p on p.id = m.user_id
      where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_kiosk), '[]'::jsonb)
  ) into v_out;
  return v_out;
end;
$function$;

do $do$
declare
  v_def text := pg_get_functiondef('public.organisation_overview_v1(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$'minor', to_jsonb((v_fin->>'invoiced_minor')::bigint),$a$,
    $a$'minor', to_jsonb((v_fin->>'invoiced_minor')::bigint - (v_fin->>'credit_notes_minor')::bigint),$a$);
  if v_def is null then raise exception 'organisation_overview_v1: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

revoke execute on function public.workspace_status(uuid, text, text) from public, anon;
grant execute on function public.workspace_status(uuid, text, text) to authenticated;

select public.set_deskilo_schema_version(1575);
