-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_period_close_v1(p_workspace_id uuid, p_request_id uuid, p_kind text, p_period text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_from date;
  v_to date;
  v_tz text;
  v_close public.counter_journal_entries;
  v_unsigned bigint;
  v_sales jsonb;
  v_result jsonb;
begin
  v_me := public.counter_finance_actor(p_workspace_id);
  if p_request_id is null or p_kind not in ('month', 'year')
     or (p_kind = 'month' and p_period !~ '^\d{4}-(0[1-9]|1[0-2])$') or (p_kind = 'year' and p_period !~ '^\d{4}$') then
    perform public.refuse('DKL14', '{"reason": "period"}'::jsonb, 'a period is closed with a request id, month or year, and its period');
  end if;
  if not public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'journal_off'));
  end if;
  v_from := case p_kind when 'month' then (p_period || '-01')::date else (p_period || '-01-01')::date end;
  v_to := case p_kind when 'month' then (v_from + make_interval(months => 1))::date else (v_from + make_interval(years => 1))::date end;
  if v_to > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'future'));
  end if;
  v_digest := md5(p_kind || '|' || p_period);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_period_close', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  perform pg_advisory_xact_lock(hashtextextended('counter_journal:' || p_workspace_id::text || ':business', 0));
  -- closed twice is closed once: the first close is the answer
  select * into v_close from public.counter_journal_entries e
   where e.workspace_id = p_workspace_id and e.stream = 'business' and e.kind = p_kind || '_close'
     and e.body::jsonb ->> 'period' = p_period;
  if v_close.id is null then
    select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
    select count(*) into v_unsigned from public.counter_journal_entries e
     where e.workspace_id = p_workspace_id and e.signature = '' and (e.occurred_at at time zone v_tz)::date < v_to;
    if v_unsigned > 0 then
      perform public.refuse('DKL14', jsonb_build_object('reason', 'unsigned', 'entries', v_unsigned));
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('currency', s.currency, 'sales_minor', s.sales, 'corrections_minor', s.corrections,
                                                 'receipts', s.receipts) order by s.currency), '[]'::jsonb)
      into v_sales
      from (select b ->> 'currency' currency,
                   sum(case when e.kind = 'receipt' then greatest((b ->> 'total_minor')::bigint, 0) else 0 end) sales,
                   sum(case when e.kind = 'correction' then abs((b ->> 'total_minor')::bigint) else 0 end) corrections,
                   count(*) receipts
              from public.counter_journal_entries e, lateral (select e.body::jsonb b) x
             where e.workspace_id = p_workspace_id and e.kind in ('receipt', 'correction')
               and (e.occurred_at at time zone v_tz)::date >= v_from and (e.occurred_at at time zone v_tz)::date < v_to
             group by 1) s;
    v_close := public.counter_journal_append(p_workspace_id, 'business', p_kind || '_close', null, jsonb_build_object(
      'period', p_period, 'from', v_from, 'to', v_to, 'closed_by_member_id', v_me, 'period_totals', v_sales,
      'grand_totals', public.counter_journal_totals(p_workspace_id), 'heads', public.counter_journal_heads(p_workspace_id)));
  end if;
  v_result := jsonb_build_object('entry_id', v_close.id, 'position', v_close.position, 'hash', v_close.hash,
                                 'body', v_close.body::jsonb, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_period_close', v_digest, v_result);
end;
$function$
