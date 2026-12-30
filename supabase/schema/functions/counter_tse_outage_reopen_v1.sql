-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_outage_reopen_v1(p_workspace_id uuid, p_outage_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_outage public.counter_tse_outages;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner reopens selling during a TSE outage');
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 1000 then
    perform public.refuse('DKL02', '{"reason": "reopen_reason"}'::jsonb, 'selling is reopened with a reason');
  end if;
  select * into v_outage from public.counter_tse_outages o
   where o.workspace_id = p_workspace_id and o.id = p_outage_id and o.ended_at is null for update;
  if v_outage.id is null then
    perform public.refuse('DKL02', '{"reason": "outage"}'::jsonb, 'no open TSE outage of this business');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  insert into public.counter_tse_reopenings (workspace_id, outage_id, reason, decided_by_member_id, open_until)
  values (p_workspace_id, v_outage.id, btrim(p_reason), v_me, now() + public.counter_tse_outage_cutoff(p_workspace_id)); -- real time: an outage lasts real hours
  return coalesce((select e from jsonb_array_elements(public.counter_tse_outage_state(p_workspace_id, v_outage.till_id)) e
                    where e ->> 'outage_id' = v_outage.id::text), '{}'::jsonb);
end;
$function$
