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
  v_sequence bigint := case when jsonb_typeof(p_body -> 'sequence') = 'number' then (p_body ->> 'sequence')::numeric::bigint end;
begin
  select * into l from public.remote_business_links where link_id = p_link_id;
  if v_kind = 'link.ended' then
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
  elsif v_kind not in ('link.agreed', 'link.paused', 'link.resumed') then
    return jsonb_build_object('outcome', case when l.state = 'active' then 'unknown_kind' else 'link_paused' end);
  elsif v_sequence <= l.sequence_in then
    return '{"outcome": "superseded"}';
  elsif l.inviting and v_kind = 'link.agreed' or (l.active_at is null and v_kind <> 'link.agreed') then
    return '{"outcome": "link_paused"}';
  end if;
  update public.remote_business_links set sequence_in = v_sequence,
         active_at = coalesce(active_at, now()),
         they_paused_at = case v_kind when 'link.paused' then now() when 'link.resumed' then null else they_paused_at end
   where link_id = p_link_id;
  return '{"outcome": "applied"}';
end;
$function$
