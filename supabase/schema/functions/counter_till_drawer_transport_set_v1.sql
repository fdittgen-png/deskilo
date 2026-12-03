-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_drawer_transport_set_v1(p_workspace_id uuid, p_till_id uuid, p_transport text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_till public.counter_tills;
begin
  perform public.command_actor(p_workspace_id, 'manageSites', 'counterTillSessions',
    'only who manages the sites sets up a till', 'till sessions are off in this business');
  select * into v_till from public.counter_tills where id = p_till_id and workspace_id = p_workspace_id for update;
  if v_till.id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'no such till in this business');
  end if;
  if p_transport is not null and p_transport not in ('none', 'printer', 'terminal') then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'drawer_transport', 'value', p_transport),
      'a till''s drawer opens from nothing, its printer or its board');
  end if;
  if (p_transport = 'printer' and not public.feature_effective(p_workspace_id, 'counterReceiptPrinter'))
     or (p_transport = 'terminal' and not public.feature_effective(p_workspace_id, 'counterEmbeddedTerminal')) then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'drawer_transport_off', 'value', p_transport),
      'this business does not use that way of opening a drawer');
  end if;
  update public.counter_tills set drawer_transport = p_transport where id = p_till_id returning * into v_till;
  return jsonb_build_object('till_id', v_till.id, 'drawer_transport', v_till.drawer_transport);
end;
$function$
