-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_partners_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rooms uuid[] := array(select w.id from public.workspaces w
                           where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
  v_main uuid := public.business_rest_main_room(v_rooms);
  v_left boolean := public.business_moved_away(p_workspace_id);
begin
  -- the owner of the live room, as business_move_owner_require asks, but without the second factor: nothing is changed and no secret is
  -- shown, and the app on the new server reads this from the old one over a session that was not raised again
  if public.mcp_is_delegated() or not exists (select 1 from public.members m where m.workspace_id = v_main and m.user_id = auth.uid()
                                                                               and m.is_owner and m.status = 'active') then
    raise exception 'only the owner reads who was told' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('left', v_left,
    'from_server', (select m.from_server from public.business_moves m where m.workspace_id = any (v_rooms) order by m.moved_at desc limit 1),
    'partners', coalesce((
      select jsonb_agg(jsonb_build_object('link_id', l.link_id, 'side', l.side, 'party_id', coalesce(l.supplier_id, l.member_id),
               'name', l.peer_name, 'server', l.peer_origin,
               'state', case when not v_left then case when l.out_secret_id is null then 'waits' else 'agreed' end
                             when o.state = 'delivered' then 'told' when o.state in ('pending', 'sending') then 'on_its_way' else 'not_reached' end,
               'told_at', case when v_left and o.state = 'delivered' then o.settled_at end) order by l.peer_name, l.link_id)
        from public.remote_business_links l
        left join lateral (select b.state, b.settled_at from public.business_outbox b where b.link_id = l.link_id and b.kind = 'link.moved'
                            order by b.sequence desc limit 1) o on true
       where l.workspace_id = any (v_rooms) and l.active_at is not null and l.ended_at is null
         and (v_left or l.out_secret_id is null or exists (select 1 from public.business_moves m where m.workspace_id = l.workspace_id))), '[]'));
end
$function$
