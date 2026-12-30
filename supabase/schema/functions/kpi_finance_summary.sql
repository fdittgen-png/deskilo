-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_finance_summary(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_currency text; v_tz text; v_now_month text;
  v_start timestamptz; v_end timestamptz;
  v_invoiced bigint; v_credit_notes bigint; v_invoices int;
  v_collected bigint; v_matches int; v_last timestamptz;
  v_mixed boolean;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'finance.invoiced')
     or not public.kpi_readable(p_workspace_id, 'finance.collected') then
    raise exception 'not allowed to read the finance figures of this workspace'
      using errcode = '42501';
  end if;
  if not (public.feature_effective(p_workspace_id, 'workspaceStatus')
          or public.feature_effective(p_workspace_id, 'invoicing')) then
    raise exception 'the workspace status is not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + make_interval(months => (public.setting_value(null, 'kpi.finance_range_months') #>> '{}')::int) then
    raise exception 'the KPI months must be YYYY-MM, from <= to, at most % months', (public.setting_value(null, 'kpi.finance_range_months') #>> '{}')::int + 1
      using errcode = '22023';
  end if;

  select w.currency_code, coalesce(w.timezone, 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  if v_currency is null or btrim(v_currency) = '' then
    raise exception 'the workspace has no currency' using errcode = '22023';
  end if;
  v_now_month := to_char(public.business_now(p_workspace_id) at time zone v_tz, 'YYYY-MM');
  -- [local midnight of the first month, local midnight after the last).
  v_start := to_date(p_from, 'YYYY-MM')::timestamp at time zone v_tz;
  v_end := (to_date(p_to, 'YYYY-MM') + interval '1 month')::timestamp
             at time zone v_tz;

  select coalesce(sum(i.total_cents) filter (where i.total_cents > 0), 0),
         coalesce(-sum(i.total_cents) filter (where i.total_cents < 0), 0),
         count(*) filter (where i.total_cents > 0),
         bool_or(upper(coalesce(i.currency, v_currency)) <> upper(v_currency)),
         case when public.workspace_was_dated(p_workspace_id) then max(i.issued_at) else max(i.modified_datetime) end
    into v_invoiced, v_credit_notes, v_invoices, v_mixed, v_last
    from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to;

  select coalesce(sum(mp.amount_cents), 0), count(*),
         coalesce(v_mixed, false)
           or coalesce(bool_or(upper(coalesce(i.currency, v_currency)) <> upper(v_currency)), false),
         greatest(v_last, case when public.workspace_was_dated(p_workspace_id) then max(mp.matched_at) else max(mp.modified_datetime) end)
    into v_collected, v_matches, v_mixed, v_last
    from public.invoice_match_payments mp
    left join public.invoices i on i.id = mp.invoice_id
   where mp.workspace_id = p_workspace_id
     and mp.matched_at >= v_start and mp.matched_at < v_end;

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'finance.summary', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz,
    'currency', upper(v_currency),
    'invoiced_minor', v_invoiced::text,
    'credit_notes_minor', v_credit_notes::text,
    'invoices', v_invoices,
    'collected_minor', v_collected::text,
    'matches', v_matches,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'last_change_at', v_last,
    'computed_at', public.business_now(p_workspace_id)) || public.kpi_till_figures(p_workspace_id, v_start, v_end, v_currency);
end
$function$
