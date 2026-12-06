-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminals_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'counterEmbeddedTerminal',
    'not allowed to see the till boards', 'till boards are off in this business');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'till_id', d.till_id, 'till_name', t.name, 'device_id', d.device_id,
             'board_profile', d.board_profile, 'fingerprint', d.fingerprint, 'firmware', d.firmware,
             'status', d.status, 'claimed_at', d.claimed_at, 'approved_at', d.approved_at,
             'last_seen_at', d.last_seen_at,
             'cashier_asked', d.status = 'paired' and public.till_terminal_cashier_asked(d.id),
             'lease', public.till_terminal_lease_shown(public.till_terminal_current_lease(d.id)),
             'pending', case when d.pending_payment is null then null
                             else d.pending_payment || jsonb_build_object('since', d.pending_since) end,
             'purpose', d.purpose, 'tag_item_id', d.tag_item_id,
             'tag_item_name', (select s.name from public.services s where s.workspace_id = d.workspace_id and s.id = d.tag_item_id),
             'place_kind', d.place_kind, 'place_id', d.place_id,
             'place_name', public.till_terminal_place_name(d.workspace_id, d.place_kind, d.place_id))
             order by d.claimed_at desc, d.id)
      from public.till_terminals d
      join public.counter_tills t on t.workspace_id = d.workspace_id and t.id = d.till_id
     where d.workspace_id = p_workspace_id and d.status <> 'revoked'), '[]'::jsonb);
end;
$function$
