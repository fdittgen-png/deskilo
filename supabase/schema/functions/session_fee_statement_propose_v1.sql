-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statement_propose_v1(p_workspace_id uuid, p_supplier_id uuid, p_day date, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_supplier_id, p_day));
  v_done jsonb;
  v_period text := public.setting_value(p_workspace_id, 'sessions.fee_period') #>> '{}';
  v_start date;
  t public.session_fee_statements;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_propose', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  if not exists (select 1 from public.suppliers s where s.workspace_id = p_workspace_id and s.id = p_supplier_id) then
    perform public.refuse('DKO18', '{"reason": "supplier_unknown"}'::jsonb, 'no such supplier of this business');
  end if;
  if not exists (select 1 from public.session_practitioner_engagement_suppliers l
                  where l.workspace_id = p_workspace_id and l.supplier_id = p_supplier_id) then
    perform public.refuse('DKO18', '{"reason": "supplier_without_teacher"}'::jsonb, 'no teacher is engaged through this supplier');
  end if;
  v_start := date_trunc(v_period, p_day::timestamp)::date;
  if v_start is null or v_start > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO18', '{"reason": "period_future"}'::jsonb, 'a statement is of a period that has begun');
  end if;
  insert into public.session_fee_statements (workspace_id, supplier_id, period_start, period_end, currency)
  values (p_workspace_id, p_supplier_id, v_start, (v_start + ('1 ' || v_period)::interval)::date,
          (select w.currency_code from public.workspaces w where w.id = p_workspace_id))
  on conflict (workspace_id, supplier_id, period_start) do nothing;
  select * into t from public.session_fee_statements x
   where x.workspace_id = p_workspace_id and x.supplier_id = p_supplier_id and x.period_start = v_start for update;
  if t.state = 'proposed' then
    perform public.session_fee_refresh(t.id);
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_propose', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$
