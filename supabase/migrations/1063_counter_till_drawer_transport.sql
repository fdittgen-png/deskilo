-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4368 (CS6) -- what opens a till's cash drawer, one choice per till, so a receipt printer and a till board never both
-- open the same drawer:
--   * counter_tills.drawer_transport  'none' (nothing opens it by itself), 'printer' (the till's receipt printer kicks it
--                                     after a cash sale), 'terminal' (the till's board; no printer kicks it); null is the
--                                     device's own printer setting, as before.
--   * counter_till_drawer_transport_set_v1(workspace, till, transport)  sets it (null clears it); refused DKL02 for a
--                                     till of another business, an unknown transport, or one whose feature is off
--                                     (printer: counterReceiptPrinter, terminal: counterEmbeddedTerminal).

-- audience: all row readers
alter table public.counter_tills add column drawer_transport text
  check (drawer_transport is null or drawer_transport in ('none', 'printer', 'terminal'));

-- Who manages the tills sets what opens a till's drawer; null is the device's printer setting. Answers the transport.
create or replace function public.counter_till_drawer_transport_set_v1(p_workspace_id uuid, p_till_id uuid, p_transport text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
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
$fn$;
revoke execute on function public.counter_till_drawer_transport_set_v1(uuid, uuid, text) from public, anon;
grant execute on function public.counter_till_drawer_transport_set_v1(uuid, uuid, text) to authenticated;

select public.set_deskilo_schema_version(1063);
