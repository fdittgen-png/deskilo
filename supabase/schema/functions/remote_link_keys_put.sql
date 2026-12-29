-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_keys_put(p_link_id uuid, p_ticket text, p_peer_nonce text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  h public.remote_link_handshakes;
  k jsonb;
  v_out text;
  v_in text;
begin
  select * into h from public.remote_link_handshakes where link_id = p_link_id;
  k := public.remote_link_keys(p_ticket, h.link_id, h.generation, case when h.inviting then h.own_nonce else p_peer_nonce end,
                               case when h.inviting then p_peer_nonce else h.own_nonce end);
  v_out := case when h.inviting then 'inviting-to-accepting' else 'accepting-to-inviting' end;
  v_in := case when h.inviting then 'accepting-to-inviting' else 'inviting-to-accepting' end;
  update public.remote_link_handshakes
     set out_key_id = concat_ws(':', 'link', link_id, generation, v_out), out_secret_id = public.remote_link_secret_put(k ->> v_out),
         in_key_id = concat_ws(':', 'link', link_id, generation, v_in), in_secret_id = public.remote_link_secret_put(k ->> v_in)
   where link_id = p_link_id;
end;
$function$
