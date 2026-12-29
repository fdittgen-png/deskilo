-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_agree_v1(p_link_id uuid, p_seen text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.remote_business_links := public.remote_link_mine(p_link_id, true, true);
  v_renews boolean := l.active_at is not null and exists (
    select 1 from public.remote_link_handshakes h where h.link_id = p_link_id and h.inviting and h.generation > l.generation);
begin
  if l.state = 'ended' then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'this link has ended');
  elsif l.state <> 'waiting_us' and not v_renews then
    return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', true);
  end if;
  if p_seen is null or p_seen is distinct from (select public.remote_link_seen(h) from public.remote_link_handshakes h where h.link_id = p_link_id) then
    perform public.refuse('DKR14', null, 'what the other business says has changed, look again');
  end if;
  if v_renews then
    perform public.remote_link_adopt(p_link_id);
  end if;
  update public.remote_business_links set agreed_at = now(),
         agreed_by = (select m.id from public.members m where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active')
   where link_id = p_link_id returning * into l;
  perform public.business_outbox_put(p_link_id, 'link.agreed');
  perform public.business_outbox_tick();
  return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', false);
end;
$function$
