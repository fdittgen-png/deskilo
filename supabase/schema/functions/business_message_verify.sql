-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_message_verify(p_method text, p_path text, p_headers jsonb, p_raw bytea)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  h jsonb := coalesce(p_headers, '{}'::jsonb);
  v_key_id text := h ->> 'x-deskilo-key';
  v_digest text := lower(h ->> 'x-deskilo-digest');
  v_source uuid;
  v_target uuid;
  v_event uuid;
  v_link uuid;
  v_ts bigint;
  v_given bytea;
  v_key text;
  v_nonce bytea := extensions.gen_random_bytes(32);
  v_claim boolean := v_key_id like 'claim:%';
  v_next boolean := false;
begin
  begin
    v_source := (h ->> 'x-deskilo-source')::uuid;
    v_target := (h ->> 'x-deskilo-target')::uuid;
    v_event := (h ->> 'x-deskilo-event')::uuid;
    v_ts := (h ->> 'x-deskilo-timestamp')::bigint;
    v_given := decode(h ->> 'x-deskilo-signature', 'hex');
    v_link := split_part(v_key_id, ':', 2)::uuid;
  exception when data_exception or statement_too_complex then
    return jsonb_build_object('outcome', 'malformed');
  end;
  if h ->> 'x-deskilo-protocol' is distinct from '1' or h ->> 'x-deskilo-purpose' is distinct from 'business_link'
     or v_source is null or v_target is null or v_event is null or v_ts is null or v_given is null or v_link is null
     or coalesce(v_digest, '') !~ '^[0-9a-f]{64}$' then
    return jsonb_build_object('outcome', 'malformed');
  end if;
  if v_claim then
    select coalesce(
      (select public.remote_link_key(s.decrypted_secret, 'deskilo-claim-v1|' || i.link_id)
         from public.remote_link_invitations i join vault.decrypted_secrets s on s.id = i.ticket_secret_id where i.link_id = v_link
        order by i.generation desc limit 1),
      (select s.decrypted_secret from public.remote_link_handshakes k join vault.decrypted_secrets s on s.id = k.claim_secret_id
        where k.link_id = v_link and k.inviting))
      into v_key;
  elsif v_target = public.installation_id() then
    select s.decrypted_secret into v_key
      from public.remote_business_links l join vault.decrypted_secrets s on s.id = l.in_secret_id
     where l.link_id = v_link and l.in_key_id = v_key_id and l.peer_installation_id = v_source;
    if v_key is null then
      -- the next keys of the link: only the side that claimed waits for them, and their use says that the inviting side agreed
      select s.decrypted_secret into v_key
        from public.remote_link_handshakes k join vault.decrypted_secrets s on s.id = k.in_secret_id
       where k.link_id = v_link and k.in_key_id = v_key_id and not k.inviting and (k.peer_card ->> 'installation_id')::uuid = v_source;
      v_next := v_key is not null;
    end if;
  end if;
  -- without a key the same work is done with a random one, so the time tells nothing either
  if extensions.hmac(extensions.hmac(convert_to(public.federation_signing_input(p_method, p_path, 'business_link', v_source, v_target,
         v_event, v_ts, v_digest, v_key_id), 'UTF8'), convert_to(coalesce(v_key, encode(v_nonce, 'hex')), 'UTF8'), 'sha256'), v_nonce, 'sha256')
     <> extensions.hmac(v_given, v_nonce, 'sha256') or v_key is null then
    return jsonb_build_object('outcome', 'unauthorized');
  end if;
  if encode(extensions.digest(p_raw, 'sha256'), 'hex') <> v_digest then
    return jsonb_build_object('outcome', 'bad_digest');
  end if;
  if abs(v_ts - extract(epoch from now())) > public.business_clock_tolerance() then
    return jsonb_build_object('outcome', 'clock_differs');
  end if;
  return jsonb_build_object('outcome', 'verified', 'by', case when v_claim then 'claim' when v_next then 'next' else 'link' end, 'link_id', v_link,
                            'source', v_source, 'event', v_event, 'digest', v_digest);
end;
$function$
