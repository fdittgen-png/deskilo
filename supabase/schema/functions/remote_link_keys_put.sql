-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_keys_put(p_link_id uuid, p_ticket text, p_peer_nonce text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  l public.remote_business_links;
  k jsonb;
  v_out text;
  v_in text;
begin
  select * into l from public.remote_business_links where link_id = p_link_id;
  k := public.remote_link_keys(p_ticket, l.link_id, l.generation, case when l.inviting then l.own_nonce else p_peer_nonce end,
                               case when l.inviting then p_peer_nonce else l.own_nonce end);
  v_out := case when l.inviting then 'inviting-to-accepting' else 'accepting-to-inviting' end;
  v_in := case when l.inviting then 'accepting-to-inviting' else 'inviting-to-accepting' end;
  update public.remote_business_links
     set out_key_id = concat_ws(':', 'link', link_id, generation, v_out), out_secret_id = public.remote_link_secret_put(k ->> v_out),
         in_key_id = concat_ws(':', 'link', link_id, generation, v_in), in_secret_id = public.remote_link_secret_put(k ->> v_in)
   where link_id = p_link_id;
end;
$function$
