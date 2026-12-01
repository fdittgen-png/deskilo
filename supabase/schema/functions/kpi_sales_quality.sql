-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_sales_quality(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- A technical bound on the listed rows, not a business value.
  c_rows constant int := 10;
  v_currency text; v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_rooms_on boolean; v_mixed boolean;
  v_lines jsonb; v_revenue jsonb; v_services jsonb; v_rooms jsonb;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'sales.revenue_by_kind')
     or not public.kpi_readable(p_workspace_id, 'sales.room_margin') then
    raise exception 'not allowed to read the sales figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'workspaceStatus') then
    raise exception 'the workspace status is not enabled for this workspace'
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
  v_currency := upper(v_currency);
  v_now_month := to_char(now() at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;
  v_rooms_on := public.feature_effective(p_workspace_id, 'externalRooms');

  -- Every sales line of the invoices of the months, net and gross.
  select coalesce(jsonb_agg(jsonb_build_object(
           'invoice_id', i.id, 'period', i.period,
           'currency', upper(coalesce(i.currency, v_currency)),
           'kind', coalesce(nullif(l ->> 'kind', ''), 'other'),
           'label', btrim(public.invoice_line_description(l)),
           'gross', (l ->> 'amount_cents')::bigint,
           -- A line without its net is split by its own rate; an explicit 0
           -- is a rate, a missing or unreadable one leaves the net unknown.
           'net', coalesce((l ->> 'net_cents')::bigint,
                           case when (l ->> 'vat_percent') ~ '^[0-9]+(\.[0-9]+)?$'
                                then public.vat_split_net((l ->> 'amount_cents')::bigint,
                                                          (l ->> 'vat_percent')::numeric) end))), '[]'::jsonb)
    into v_lines
    from public.invoices i
    cross join lateral jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array'
                                                 then i.lines else '[]'::jsonb end) l
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to
     and coalesce(l ->> 'kind', '') not in ('payment', 'expense', 'settled_invoice');

  v_mixed := exists (
    select 1 from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null
       and i.kind <> 'settlement' and i.period between p_from and p_to
       and upper(coalesce(i.currency, v_currency)) <> v_currency);
  -- ... and the rooms' costs, which the margin reads.
  v_mixed := v_mixed or (v_rooms_on and exists (
    select 1 from public.room_rentals r
     where r.workspace_id = p_workspace_id and r.status <> 'draft'
       and upper(r.currency) <> v_currency));

  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      invoice_id uuid, period text, currency text, kind text, label text, gross bigint, net bigint)
  ), kinds as (
    select l.kind, count(*) as n, sum(l.net) as net, sum(l.gross) as gross
      from lines l group by 1
  ), months as (
    select l.period, sum(l.net) as net, sum(l.gross) as gross from lines l group by 1
  )
  select jsonb_build_object(
           'invoices', (select count(distinct invoice_id) from lines),
           'lines', (select count(*) from lines),
           'net_unknown_lines', (select count(*) from lines where net is null),
           'net_minor', case when v_mixed then null
                             when exists (select 1 from lines)
                                  and not exists (select 1 from lines where net is not null) then null
                             else (select coalesce(sum(net), 0) from lines)::text end,
           'gross_minor', case when v_mixed then null
                               else (select coalesce(sum(gross), 0) from lines)::text end,
           'kinds', coalesce((select jsonb_agg(jsonb_build_object(
                      'kind', k.kind, 'lines', k.n,
                      'net_minor', case when v_mixed then null else k.net::text end,
                      'gross_minor', case when v_mixed then null else k.gross::text end)
                    order by k.net desc nulls last, k.kind) from kinds k), '[]'::jsonb),
           'months', coalesce((select jsonb_agg(jsonb_build_object(
                       'month', m.period,
                       'net_minor', case when v_mixed then null else m.net::text end,
                       'gross_minor', case when v_mixed then null else m.gross::text end)
                     order by m.period) from months m), '[]'::jsonb))
    into v_revenue;

  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      invoice_id uuid, period text, currency text, kind text, label text, gross bigint, net bigint)
  ), services as (
    select l.label, l.kind, count(*) as n, sum(l.net) as net, sum(l.gross) as gross,
           row_number() over (order by sum(l.net) desc nulls last, l.label, l.kind) as rank
      from lines l where l.kind in ('service', 'package') group by 1, 2
  )
  select jsonb_build_object(
           'services', count(*),
           'net_minor', case when v_mixed or (count(*) > 0 and count(net) = 0) then null
                             else coalesce(sum(net), 0)::text end,
           'rows', coalesce(jsonb_agg(jsonb_build_object(
                     'rank', rank, 'name', label, 'kind', kind, 'lines', n,
                     'net_minor', case when v_mixed then null else net::text end,
                     'gross_minor', case when v_mixed then null else gross::text end)
                   order by rank) filter (where rank <= c_rows), '[]'::jsonb))
    into v_services
    from services;

  if v_rooms_on then
    with charged as (
      select c.rental_id, count(*) as uses, sum(c.amount_cents)::bigint as charges
        from public.reservation_charges c
       where c.workspace_id = p_workspace_id and c.reversed_at is null
         and c.period between p_from and p_to
       group by 1
    ), expected as (
      select s.contract_id as rental_id, sum(o.amount_cents)::bigint as cost
        from public.expense_schedules s
        join public.expense_occurrences o on o.schedule_id = s.id
       where s.workspace_id = p_workspace_id and s.origin = 'workspace_contract'
         and o.status <> 'rejected' and o.due_on between v_start and v_cut
       group by 1
    ), rooms as (
      select r.id, r.office_id, btrim(o.name) as name, r.cost_kind,
             coalesce(c.uses, 0) as uses, coalesce(c.charges, 0) as charges,
             case when r.cost_kind = 'per_use' then r.cost_cents * coalesce(c.uses, 0)
                  else coalesce(e.cost, 0) end as cost
        from public.room_rentals r
        join public.offices o on o.id = r.office_id
        left join charged c on c.rental_id = r.id
        left join expected e on e.rental_id = r.id
       where r.workspace_id = p_workspace_id
         and (c.rental_id is not null or e.rental_id is not null
              or (r.status = 'active' and r.available_from <= v_cut
                  and (r.available_until is null or r.available_until >= v_start)))
    )
    select jsonb_build_object(
             'rooms', count(*),
             'uses', coalesce(sum(uses), 0),
             'charges_minor', case when v_mixed then null else coalesce(sum(charges), 0)::text end,
             'cost_minor', case when v_mixed then null else coalesce(sum(cost), 0)::text end,
             'margin_minor', case when v_mixed then null else coalesce(sum(charges - cost), 0)::text end,
             'rows', coalesce(jsonb_agg(jsonb_build_object(
                       'office_id', office_id, 'name', name, 'cost_kind', cost_kind, 'uses', uses,
                       'charges_minor', case when v_mixed then null else charges::text end,
                       'cost_minor', case when v_mixed then null else cost::text end,
                       'margin_minor', case when v_mixed then null else (charges - cost)::text end)
                     order by charges - cost desc, name, office_id), '[]'::jsonb))
      into v_rooms
      from rooms;
  end if;

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  if exists (select 1 from jsonb_array_elements(v_lines) e where e -> 'net' = 'null'::jsonb) then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'net_unknown'::text;
  end if;
  if not v_rooms_on then
    v_reasons := v_reasons || 'external_rooms_off'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'sales.quality', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz, 'cutoff', v_cut,
    'currency', v_currency,
    'revenue', v_revenue,
    'services', v_services,
    'rooms', v_rooms,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now());
end
$function$
