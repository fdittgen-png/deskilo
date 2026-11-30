-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_denominations_set_v1(p_workspace_id uuid, p_till_id uuid, p_values bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_till public.counter_tills;
  v_currency text;
  v_bad bigint;
begin
  perform public.command_actor(p_workspace_id, 'manageSites', 'counterTillSessions',
    'only who manages the sites sets up a till', 'till sessions are off in this business');
  select * into v_till from public.counter_tills where id = p_till_id and workspace_id = p_workspace_id for update;
  if v_till.id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'no such till in this business');
  end if;
  select currency_code into v_currency from public.workspaces where id = p_workspace_id;
  select v into v_bad from unnest(coalesce(p_values, '{}')) v
   where not exists (select 1 from public.cash_denominations d where d.currency = v_currency and d.value_minor = v and d.withdrawn_on is null)
   limit 1;
  if v_bad is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'denomination', 'value', v_bad), 'a value the currency has no note or coin of');
  end if;
  update public.counter_tills set denominations = case when cardinality(coalesce(p_values, '{}')) = 0 then null
    else (select array_agg(distinct v order by v desc) from unnest(p_values) v) end
   where id = p_till_id
  returning * into v_till;
  return jsonb_build_object('till_id', v_till.id, 'denominations', to_jsonb(v_till.denominations),
                            'values', to_jsonb(public.counter_till_cash_values(v_till)));
end;
$function$
