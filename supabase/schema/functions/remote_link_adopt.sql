-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_adopt(p_link_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  h public.remote_link_handshakes;
begin
  select * into h from public.remote_link_handshakes where link_id = p_link_id;
  update public.remote_business_links
     set generation = h.generation, inviting = h.inviting, method = h.method, keys_since = clock_timestamp(),
         request_id = coalesce(h.request_id, request_id), peer_origin = h.peer_origin,
         out_key_id = h.out_key_id, out_secret_id = h.out_secret_id, in_key_id = h.in_key_id, in_secret_id = h.in_secret_id,
         -- a business that moved may count from one again, and whoever had the old keys may have counted on
         sequence_in = least(sequence_in, coalesce(h.peer_sequence - 1, sequence_in)),
         peer_trade_business_id = (h.peer_card ->> 'trade_business_id')::uuid, peer_installation_id = (h.peer_card ->> 'installation_id')::uuid,
         peer_name = h.peer_card ->> 'name', peer_country = nullif(h.peer_card ->> 'country', ''),
         peer_tax_number = h.peer_card ->> 'tax_number', peer_environment = h.peer_card ->> 'environment'
   where link_id = p_link_id;
  update public.business_outbox set next_attempt_at = now() where link_id = p_link_id and state = 'pending' and kind <> 'link.claim';
  if h.inviting then
    -- the claim may still be repeated: its answer was perhaps lost
    update public.remote_link_handshakes set out_secret_id = null, in_secret_id = null where link_id = p_link_id;
  else
    delete from public.remote_link_handshakes where link_id = p_link_id;
  end if;
end;
$function$
