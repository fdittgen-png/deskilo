-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_told(p_link_id uuid, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  l public.remote_business_links;
  v_kind text := p_body ->> 'kind';
  v_sequence bigint := case when p_body ->> 'sequence' ~ '^[0-9]{1,15}$' then (p_body ->> 'sequence')::bigint end;
begin
  select * into l from public.remote_business_links where link_id = p_link_id;
  if l.ended_at is null and l.we_paused_at >= l.keys_since then
    -- paused here with these keys: perhaps because somebody else has them, so nothing they open is applied until it goes on
    return '{"outcome": "link_paused"}';
  elsif v_kind = 'link.ended' then
    if l.state <> 'ended' then
      perform public.remote_link_end(p_link_id, false);
    end if;
    return '{"outcome": "applied"}';
  elsif l.state = 'ended' then
    return '{"outcome": "link_ended"}';
  elsif l.peer_origin <> all (public.instance_linked_servers()) then
    return '{"outcome": "server_not_allowed"}';
  elsif v_sequence is null then
    return '{"outcome": "malformed"}';
  elsif v_kind like 'order.%' and l.state = 'active' then
    return public.remote_order_taken(l, p_body);
  elsif v_kind not in ('link.agreed', 'link.paused', 'link.resumed', 'link.moved') then
    return jsonb_build_object('outcome', case when l.state = 'active' then 'unknown_kind' else 'link_paused' end);
  elsif v_kind = 'link.agreed' then
    -- it goes before older messages that still wait, so it does not pass over them
    if l.inviting then
      return '{"outcome": "malformed"}';
    end if;
    update public.remote_business_links set active_at = coalesce(active_at, now()), sequence_in = least(sequence_in, v_sequence - 1)
     where link_id = p_link_id;
    return '{"outcome": "applied"}';
  elsif l.active_at is null then
    return '{"outcome": "link_paused"}';
  elsif v_sequence <= l.sequence_in then
    return '{"outcome": "superseded"}';
  elsif v_kind = 'link.moved' and (public.server_origin_valid(p_body ->> 'address') and p_body ->> 'address' <> l.peer_origin) is not true then
    return '{"outcome": "malformed"}';
  end if;
  update public.remote_business_links set sequence_in = v_sequence,
         they_paused_at = case v_kind when 'link.paused' then now() when 'link.resumed' then null else they_paused_at end,
         -- a business that pauses or goes on with these keys is at home again
         moved_to = case v_kind when 'link.moved' then p_body ->> 'address' end, moved_said_at = case v_kind when 'link.moved' then now() end
   where link_id = p_link_id;
  return '{"outcome": "applied"}';
end;
$function$
