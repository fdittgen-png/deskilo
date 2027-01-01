-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_dsfinvk_period_v1(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
  v_from timestamptz;
  v_to timestamptz;
begin
  perform public.counter_dsfinvk_exporter(p_workspace_id);
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    perform public.refuse('DKL02', '{"reason": "export_period"}'::jsonb, 'an export covers one to 367 days');
  end if;
  select coalesce(w.timezone, 'Europe/Berlin') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_from := p_from::timestamp at time zone v_tz;
  v_to := (p_to + 1)::timestamp at time zone v_tz;
  if exists (select 1 from public.counter_till_sessions s
              where s.workspace_id = p_workspace_id and s.state = 'open' and s.opened_at < v_to) then
    perform public.refuse('DKL14', '{"reason": "sessions_open"}'::jsonb, 'close every till first');
  end if;
  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to, 'time_zone', v_tz),
    'business', (select jsonb_build_object('name', w.name, 'country', w.country_code, 'currency', w.currency_code,
        'street', coalesce(nullif(w.street, ''), coalesce(w.address, '')),
        'postal_code', coalesce(w.postal_code, ''),
        'city', coalesce(w.city, ''),
        'vat_id', coalesce(w.vat_id, ''))
      from public.workspaces w where w.id = p_workspace_id),
    'tills', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'active', t.active,
        'created_at', coalesce(t.happened_at, t.created_datetime)) order by coalesce(t.happened_at, t.created_datetime), t.id)
      from public.counter_tills t where t.workspace_id = p_workspace_id and coalesce(t.happened_at, t.created_datetime) < v_to), '[]'::jsonb),
    'receipts', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'number', r.number,
        'finalized_at', r.finalized_at, 'till_id', s.till_id, 'currency', r.currency, 'total_minor', r.total_minor,
        'tax_minor', r.tax_minor, 'corrects', o.number, 'frozen', r.frozen,
        'tenders', coalesce((select jsonb_agg(jsonb_build_object('kind', t.kind, 'amount_minor', t.amount_minor) order by t.part)
                               from public.counter_tenders t where t.receipt_id = r.id and t.state = 'accepted'), '[]'::jsonb))
        || public.counter_dsfinvk_filed_under(p_workspace_id, r.till_session_id, r.id)
        order by r.finalized_at, r.number)
      from public.counter_receipts r
      left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = r.till_session_id
      left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
      where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= v_from and r.finalized_at < v_to), '[]'::jsonb),
    'cash_entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'amount_minor', e.amount_minor,
        'reason', e.reason, 'at', coalesce(e.happened_at, e.created_datetime), 'till_id', s.till_id,
        'tse', public.counter_dsfinvk_transfer_tse(p_workspace_id, e.request_id))
        || public.counter_dsfinvk_filed_under(p_workspace_id, e.session_id, null) order by coalesce(e.happened_at, e.created_datetime), e.id)
      from public.counter_cash_entries e
      join public.counter_till_sessions s on s.workspace_id = e.workspace_id and s.id = e.session_id
      where e.workspace_id = p_workspace_id and coalesce(e.happened_at, e.created_datetime) >= v_from and coalesce(e.happened_at, e.created_datetime) < v_to), '[]'::jsonb),
    'refunds', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'receipt', r.number, 'kind', f.kind,
        'amount_minor', f.amount_minor, 'at', coalesce(f.happened_at, f.created_datetime),
        'till_id', (select s.till_id from public.counter_till_sessions s where s.workspace_id = f.workspace_id and s.id = f.till_session_id),
        'tse', public.counter_dsfinvk_transfer_tse(p_workspace_id, f.request_id))
        || public.counter_dsfinvk_filed_under(p_workspace_id, f.till_session_id, f.receipt_id) order by coalesce(f.happened_at, f.created_datetime), f.id)
      from public.counter_refunds f join public.counter_receipts r on r.id = f.receipt_id
      where f.workspace_id = p_workspace_id and coalesce(f.happened_at, f.created_datetime) >= v_from and coalesce(f.happened_at, f.created_datetime) < v_to), '[]'::jsonb),
    'day_closes', coalesce((select jsonb_agg(jsonb_build_object('number', d.number, 'business_date', d.business_date,
        'site_key', d.site_key, 'closed_at', coalesce(d.happened_at, d.created_datetime), 'report', d.report) order by d.business_date, d.number)
      from public.counter_day_closes d
      where d.workspace_id = p_workspace_id and d.business_date between p_from and p_to), '[]'::jsonb),
    'tse', public.counter_tse_units(p_workspace_id, v_to));
end;
$function$
