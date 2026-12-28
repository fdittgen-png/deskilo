-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_agree_v1(p_link_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.remote_business_links := public.remote_link_mine(p_link_id, true, true);
begin
  if l.state = 'waiting_us' then
    update public.remote_business_links set agreed_at = now(),
           agreed_by = (select m.id from public.members m where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active')
     where link_id = p_link_id returning * into l;
    perform public.business_outbox_put(p_link_id, 'link.agreed');
    perform public.business_outbox_tick();
    return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', false);
  elsif l.state = 'ended' then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'this link has ended');
  end if;
  return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', true);
end;
$function$
