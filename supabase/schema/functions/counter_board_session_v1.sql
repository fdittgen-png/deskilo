-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_session_v1(p_workspace_id uuid, p_till_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_till public.counter_tills;
  v_session public.counter_till_sessions;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  select * into v_till from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id;
  if v_till.id is null then
    raise exception 'not an active till of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'till_unknown')::text;
  end if;
  select * into v_session from public.counter_till_sessions s
   where s.till_id = v_till.id and s.workspace_id = p_workspace_id and s.state = 'open';
  return jsonb_build_object(
    'till_id', v_till.id,
    'active', v_till.active,
    'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id),
    'business_date', public.workspace_today(p_workspace_id),
    'blind_count', coalesce((public.setting_value(p_workspace_id, 'counter.blind_count') #>> '{}')::boolean, true),
    'by_denomination', coalesce((public.setting_value(p_workspace_id, 'counter.count_by_denomination') #>> '{}')::boolean, false),
    'denominations', to_jsonb(public.counter_till_cash_values(v_till)),
    -- the reasons the board offers: of cash in, of cash out and of a count's difference, in the business's order
    'reasons', coalesce((select jsonb_agg(jsonb_build_object('code', r.code, 'name', r.name,
                                  'processes', to_jsonb(array(select p from unnest(r.processes) p where p in ('paid_in', 'paid_out', 'count_difference'))))
                                  order by r.sort_order, r.code)
                           from (select * from public.counter_cash_reasons c
                                  where c.workspace_id = p_workspace_id and not c.archived
                                    and c.processes && array['paid_in', 'paid_out', 'count_difference']
                                  order by c.sort_order, c.code limit 16) r), '[]'::jsonb),
    'session', case when v_session.id is null then null
                    else jsonb_build_object('id', v_session.id, 'float_minor', v_session.float_minor::text, 'opened_at', v_session.opened_at) end);
end;
$function$
