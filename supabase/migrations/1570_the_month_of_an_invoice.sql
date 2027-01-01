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
 RETURNS TABLE(id uuid, month text, member_id uuid, kind text, total_cents integer, currency text, lines jsonb, vat_totals jsonb, issued_at timestamptz, modified_datetime timestamptz)
 LANGUAGE sql
 STABLE
AS $function$
  -- What the figures read of an invoice comes with it, so that none of them looks for the invoice a second time.
  -- The two halves of invoice_month, each found through an index: by the billing month, and by the moment of issue
  select i.id, i.period, i.member_id, i.kind, i.total_cents, i.currency, i.lines, i.vat_totals, i.issued_at, i.modified_datetime
    from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
     and i.credit_of_invoice_id is null and i.period between p_from and p_to
  union all
  select i.id, public.invoice_month(i.period, i.credit_of_invoice_id, i.issued_at, coalesce(nullif(w.timezone, ''), 'UTC')),
         i.member_id, i.kind, i.total_cents, i.currency, i.lines, i.vat_totals, i.issued_at, i.modified_datetime
    from public.workspaces w
    join public.invoices i on i.workspace_id = w.id
     and i.issued_at >= to_date(p_from, 'YYYY-MM')::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC')
     and i.issued_at < (to_date(p_to, 'YYYY-MM') + interval '1 month') at time zone coalesce(nullif(w.timezone, ''), 'UTC')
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

do $do$
declare
  v_def text := pg_get_functiondef('public.workspace_status(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$declare v_out jsonb; v_currency text;$a$,
    $a$declare v_out jsonb; v_currency text; v_invoiced jsonb; v_of_member jsonb;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$if p_from !~ '^[0-9]{4}-[0-9]{2}$' or p_to !~ '^[0-9]{4}-[0-9]{2}$' or$a$,
    $a$if p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$  select jsonb_build_object(
    'from', p_from,$a$,
    $a$  -- read once: the invoices of the months, their kinds, and what each member was invoiced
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
    'from', p_from,$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$      'invoiced_cents', coalesce((select sum(total_cents) from public.invoices i
         where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
           and i.period between p_from and p_to and i.total_cents > 0), 0),
      'credit_notes_cents', coalesce((select -sum(total_cents) from public.invoices i
         where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
           and i.period between p_from and p_to and i.total_cents < 0), 0),
      'by_kind', coalesce((select jsonb_object_agg(k, t) from (select i.kind k, sum(i.total_cents) t from public.invoices i
         where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
           and i.period between p_from and p_to group by i.kind) q), '{}'::jsonb),$a$,
    $a$      'invoiced_cents', v_invoiced -> 'invoiced',
      'credit_notes_cents', v_invoiced -> 'credited',
      'by_kind', coalesce(nullif(v_invoiced -> 'by_kind', 'null'::jsonb), '{}'::jsonb),$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$coalesce((select sum(total_cents) from public.invoices i where i.member_id = m.id and i.voided_at is null and i.kind <> 'settlement' and i.period between p_from and p_to), 0),$a$,
    $a$coalesce(v_of_member -> m.id::text, '0'::jsonb),$a$);
  if v_def is null then raise exception 'workspace_status: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.organisation_overview_v1(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$'minor', to_jsonb((v_fin->>'invoiced_minor')::bigint),$a$,
    $a$'minor', to_jsonb((v_fin->>'invoiced_minor')::bigint - (v_fin->>'credit_notes_minor')::bigint),$a$);
  if v_def is null then raise exception 'organisation_overview_v1: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

select public.set_deskilo_schema_version(1570);
