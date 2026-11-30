-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_query_batch_v1(p_workspace_id uuid, p_requests jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r jsonb;
  v_out jsonb := '[]'::jsonb;
  v_res jsonb;
  v_metric text;
  v_def jsonb;
  v_meta jsonb;
  v_started timestamptz := clock_timestamp();
  v_budget interval;
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if p_requests is null or jsonb_typeof(p_requests) <> 'array'
     or jsonb_array_length(p_requests) not between 1 and public.bi_batch_limit(p_workspace_id) then
    raise exception 'a batch has between 1 and % requests', public.bi_batch_limit(p_workspace_id)
      using errcode = '22023';
  end if;
  -- The caller's rights come first, for every metric the batch names: a
  -- refusal never depends on how far the time budget got.
  for v_metric in
    select distinct e ->> 'metric_id'
      from jsonb_array_elements(p_requests) e
     where e ->> 'metric_id' in ('capacity.seat_utilisation', 'finance.invoiced', 'finance.collected')
  loop
    if public.mcp_is_delegated() or not public.kpi_readable(p_workspace_id, v_metric) then
      raise exception 'not allowed to read the % figures of this workspace', v_metric
        using errcode = '42501';
    end if;
  end loop;
  -- Read after the batch's own checks, so they answer first.
  v_budget := make_interval(secs => public.bi_batch_time_budget_ms(p_workspace_id) / 1000.0);
  for r in select * from jsonb_array_elements(p_requests) loop
    v_metric := r ->> 'metric_id';
    -- Only the metrics this batch answers; their descriptor is the registry's.
    v_def := case when v_metric in ('capacity.seat_utilisation', 'finance.invoiced', 'finance.collected')
                  then public.kpi_registry() -> v_metric end;
    v_meta := jsonb_build_object('request_key', r ->> 'request_key', 'metric_id', v_metric)
      || case when v_def is null then '{}'::jsonb
              else jsonb_build_object('metric_version', v_def -> 'version', 'unit', v_def -> 'unit',
                                      'date_basis', v_def -> 'date_basis', 'coverage', v_def -> 'coverage') end;
    begin
      -- #2578 -- the time bound: once the batch has computed for its budget,
      -- the figures not reached yet are answered as over budget (54000; a
      -- handler never catches 57014), each named, so the page shows what it has
      -- and never waits for the server's request timeout to drop the read.
      if clock_timestamp() - v_started > v_budget then
        raise exception 'over the batch time budget' using errcode = '54000';
      end if;
      if v_def is null then
        raise exception 'unsupported metric' using errcode = '0A000';
      end if;
      if r ? 'metric_version' and r -> 'metric_version' <> v_def -> 'version' then
        raise exception 'this metric is at another version here' using errcode = '0A000';
      end if;
      if v_metric = 'capacity.seat_utilisation' then
        v_res := public.kpi_seat_capacity(
          p_workspace_id, (r ->> 'from')::timestamptz, (r ->> 'to')::timestamptz,
          nullif(r ->> 'level_id', '')::uuid);
      else
        v_res := public.kpi_finance_summary(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
      end if;
      v_out := v_out || jsonb_build_array(v_meta || jsonb_build_object('ok', true, 'result', v_res));
    exception when others then
      -- The reader's own refusal refuses the batch: no quiet gaps.
      if sqlstate = '42501' then raise; end if;
      v_out := v_out || jsonb_build_array(v_meta || jsonb_build_object(
        'ok', false, 'code', sqlstate, 'message', left(sqlerrm, 200)));
    end;
  end loop;
  return jsonb_build_object('computed_at', now(), 'results', v_out);
end;
$function$
