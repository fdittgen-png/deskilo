-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_purchases_summary(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_currency text; v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_ap bigint; v_member bigint; v_out bigint; v_outs int; v_confirmed bigint;
  v_pending int; v_pending_minor bigint;
  v_mixed boolean;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'purchases.ap_outstanding') then
    raise exception 'not allowed to read the purchase figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    raise exception 'the purchase figures are not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + interval '23 months' then
    raise exception 'the KPI months must be YYYY-MM, from <= to, at most 24 months'
      using errcode = '22023';
  end if;

  select w.currency_code, coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  if v_currency is null or btrim(v_currency) = '' then
    raise exception 'the workspace has no currency' using errcode = '22023';
  end if;
  v_now_month := to_char(public.business_now(p_workspace_id) at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;

  -- What each claim stood at on v_cut: its amount, less every allocation
  -- dated by then (a reversal is a negative allocation).
  with obligations as (
    select o.*
      from public.purchase_obligations o
      join public.purchase_documents d on d.id = o.purchase_id
     where o.workspace_id = p_workspace_id and o.state <> 'cancelled'
       and d.state = 'approved'
       and coalesce(d.original_date, d.received_on) <= v_cut
  ), settled as (
    select a.obligation_id, sum(a.amount_cents)::bigint as cents
      from public.purchase_settlement_allocations a
      left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
     where a.workspace_id = p_workspace_id
       and coalesce(p.reported_paid_on, (coalesce(a.happened_at, a.created_datetime) at time zone v_tz)::date) <= v_cut
     group by 1
  ), standing as (
    select o.creditor_kind, o.currency,
           case when o.creditor_kind = 'member'
                 and ((public.purchase_obligation_invoice(po) ->> 'issued_at')::timestamptz
                        at time zone v_tz)::date <= v_cut
                then 0
                else greatest(o.amount_cents - coalesce(s.cents, 0), 0) end as open_cents
      from obligations o
      join public.purchase_obligations po on po.id = o.id
      left join settled s on s.obligation_id = o.id
  )
  select coalesce(sum(open_cents) filter (where creditor_kind = 'supplier'), 0),
         coalesce(sum(open_cents) filter (where creditor_kind = 'member'), 0),
         coalesce(bool_or(upper(currency) <> upper(v_currency) and open_cents <> 0), false)
    into v_ap, v_member, v_mixed
    from standing;

  select coalesce(sum(p.amount_cents), 0), count(*),
         v_mixed or coalesce(bool_or(upper(p.currency) <> upper(v_currency)), false)
    into v_out, v_outs, v_mixed
    from public.outgoing_payments p
   where p.workspace_id = p_workspace_id and p.state in ('reported', 'reconciled')
     and p.reported_paid_on between v_start and v_cut;

  -- What the bank confirmed of the same payments, over the legs that tie bank lines to payments: a line's first
  -- payment for what the line holds beyond its further payments, each further payment for its own amount, never
  -- more than the payment. In the month the payment was reported, whatever day the bank booked it.
  with paid as (
    select p.id, p.amount_cents
      from public.outgoing_payments p
     where p.workspace_id = p_workspace_id and p.state in ('reported', 'reconciled')
       and p.reported_paid_on between v_start and v_cut
  ), legs as (
    select l.outgoing_payment_id as payment_id,
           greatest(-l.amount_cents::bigint - coalesce((select sum(b.amount_cents) from public.bank_line_payments b
                                                         where b.line_id = l.id), 0), 0)::bigint as cents
      from public.bank_statement_lines l
      join paid on paid.id = l.outgoing_payment_id
     where l.workspace_id = p_workspace_id and l.amount_cents < 0
    union all
    select b.outgoing_payment_id, b.amount_cents::bigint
      from public.bank_line_payments b
      join paid on paid.id = b.outgoing_payment_id
     where b.workspace_id = p_workspace_id
  )
  select coalesce(sum(least(paid.amount_cents::bigint, c.cents)), 0)::bigint
    into v_confirmed
    from paid
    join (select payment_id, sum(cents)::bigint as cents from legs group by 1) c on c.payment_id = paid.id;

  select count(*), coalesce(sum(l.gross), 0)
    into v_pending, v_pending_minor
    from public.purchase_documents d
    left join lateral (select sum(pl.gross_cents)::bigint as gross
                         from public.purchase_lines pl where pl.purchase_id = d.id) l on true
   where d.workspace_id = p_workspace_id and d.state = 'pending';

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  else
    v_reasons := v_reasons || 'current_queue'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'purchases.summary', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz, 'cutoff', v_cut,
    'currency', upper(v_currency),
    'ap_outstanding_minor', v_ap::text,
    'member_due_minor', v_member::text,
    'pending_count', v_pending,
    'pending_minor', v_pending_minor::text,
    'outflows_minor', v_out::text,
    'outflows', v_outs,
    'outflows_confirmed_minor', v_confirmed::text,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', public.business_now(p_workspace_id));
end
$function$
