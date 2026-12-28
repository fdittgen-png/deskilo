-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_set_state_v1(p_link_id uuid, p_state text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.remote_business_links := public.remote_link_mine(p_link_id, false, false);
begin
  if p_state is null or p_state not in ('active', 'paused', 'ended') then
    raise exception 'a link is active, paused or ended' using errcode = 'DKU07';
  end if;
  if (p_state = 'ended' and l.state = 'ended') or (l.state <> 'ended' and l.active_at is not null
      and ((p_state = 'paused' and l.we_paused_at is not null) or (p_state = 'active' and l.we_paused_at is null))) then
    return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', true);
  elsif p_state = 'ended' then
    perform public.remote_link_end(p_link_id, true);
  elsif l.state = 'ended' or l.active_at is null then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'this link is not active');
  else
    update public.remote_business_links set we_paused_at = case p_state when 'paused' then clock_timestamp() end where link_id = p_link_id;
    if p_state = 'paused' then
      perform public.business_outbox_recall(p_link_id);
    end if;
    perform public.business_outbox_put(p_link_id, case p_state when 'paused' then 'link.paused' else 'link.resumed' end);
  end if;
  perform public.business_outbox_tick();
  return jsonb_build_object('link_id', p_link_id, 'replayed', false,
                            'state', (select k.state from public.remote_business_links k where k.link_id = p_link_id));
end;
$function$
