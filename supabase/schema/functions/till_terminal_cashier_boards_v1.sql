-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_cashier_boards_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid;
begin
  v_me := public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'till_id', d.till_id, 'till_name', t.name, 'device_id', d.device_id,
             'fingerprint', d.fingerprint,
             'cashier_asked', public.till_terminal_cashier_asked(d.id),
             'lease', public.till_terminal_lease_shown(l),
             'mine', l.id is not null and l.member_id = v_me) order by t.name, d.id)
      from public.till_terminals d
      join public.counter_tills t on t.workspace_id = d.workspace_id and t.id = d.till_id
      left join lateral (select * from public.till_terminal_current_lease(d.id)) l on true
     where d.workspace_id = p_workspace_id and d.status = 'paired' and d.purpose = 'till'), '[]'::jsonb);
end;
$function$
