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
  v_from_at timestamptz;
  v_to_at timestamptz;
  v_start_month int;
  v_close public.counter_journal_entries;
  v_streams jsonb;
  v_open bigint;
  v_unsigned bigint;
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
  -- a fiscal year starts on the first of its configured month and is named by the year it starts in
  v_start_month := coalesce((public.setting_value(p_workspace_id, 'counter.fiscal_year_start_month') #>> '{}')::int, 1);
  v_from := case p_kind when 'month' then (p_period || '-01')::date else make_date(p_period::int, v_start_month, 1) end;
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
    v_from_at := v_from::timestamp at time zone v_tz;
    v_to_at := v_to::timestamp at time zone v_tz;
    if p_kind = 'year' then
      -- two closes never cover one day: a year starting elsewhere than a closed year it overlaps is refused
      if exists (select 1 from public.counter_journal_entries e
                  where e.workspace_id = p_workspace_id and e.stream = 'business' and e.kind = 'year_close'
                    and (e.body::jsonb ->> 'from')::date < v_to and (e.body::jsonb ->> 'to')::date > v_from) then
        perform public.refuse('DKL14', jsonb_build_object('reason', 'year_overlap'));
      end if;
      select count(*) into v_open from generate_series(v_from, v_to - 1, make_interval(months => 1)) m(d)
       where not exists (select 1 from public.counter_journal_entries e
                          where e.workspace_id = p_workspace_id and e.stream = 'business' and e.kind = 'month_close'
                            and e.body::jsonb ->> 'period' = to_char(m.d, 'YYYY-MM'));
      if v_open > 0 then
        perform public.refuse('DKL14', jsonb_build_object('reason', 'months_open', 'months', v_open));
      end if;
    else
      -- each day of the month is closed first: no session it opened is still open or outside a day close
      select count(*) into v_open from public.counter_till_sessions s
       where s.workspace_id = p_workspace_id and s.opened_at >= v_from_at and s.opened_at < v_to_at
         and (s.state <> 'closed' or s.day_close_id is null);
      if v_open > 0 then
        perform public.refuse('DKL14', jsonb_build_object('reason', 'day_open', 'sessions', v_open));
      end if;
    end if;
    v_streams := public.counter_journal_bounds(p_workspace_id, v_from_at, v_to_at);
    -- every entry up to the period's end is signed, and the business stream up to the close
    select count(*) into v_unsigned from public.counter_journal_entries e
      left join jsonb_each(v_streams) b on b.key = e.stream
     where e.workspace_id = p_workspace_id and e.signature = ''
       and (e.stream = 'business' or e.position <= (b.value #>> '{end,position}')::bigint);
    if v_unsigned > 0 then
      perform public.refuse('DKL14', jsonb_build_object('reason', 'unsigned', 'entries', v_unsigned));
    end if;
    v_close := public.counter_journal_append(p_workspace_id, 'business', p_kind || '_close', null, jsonb_build_object(
      'period', p_period, 'from', v_from, 'to', v_to, 'closed_by_member_id', v_me,
      'period_totals', public.counter_journal_period_totals(p_workspace_id, v_streams),
      'grand_totals', public.counter_journal_totals(p_workspace_id), 'heads', public.counter_journal_heads(p_workspace_id),
      'bounds_format', 1, 'time_zone', v_tz, 'from_at', v_from_at, 'to_at', v_to_at, 'streams', v_streams,
      'grand_totals_as_of', public.counter_journal_totals_as_of(p_workspace_id, v_streams))
      || case when p_kind = 'year' then jsonb_build_object('fiscal_year_start_month', v_start_month) else '{}'::jsonb end);
  end if;
  v_result := jsonb_build_object('entry_id', v_close.id, 'position', v_close.position, 'hash', v_close.hash,
                                 'body', v_close.body::jsonb, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_period_close', v_digest, v_result);
end;
$function$
