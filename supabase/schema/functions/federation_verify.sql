-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.federation_verify(p_method text, p_path text, p_headers jsonb, p_raw bytea)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  h jsonb := coalesce(p_headers, '{}'::jsonb);
  v_purpose text := h->>'x-deskilo-purpose';
  v_digest text := lower(h->>'x-deskilo-digest');
  v_source uuid;
  v_target uuid;
  v_event uuid;
  v_ts bigint;
  v_given bytea;
  v_key public.federation_keys;
  v_secret text;
  v_expected bytea;
  v_nonce bytea := extensions.gen_random_bytes(32);
  v_skew int := (public.setting_value(null, 'identity.clock_skew_seconds') #>> '{}')::int;
begin
  begin
    v_source := (h->>'x-deskilo-source')::uuid;
    v_target := (h->>'x-deskilo-target')::uuid;
    v_event := (h->>'x-deskilo-event')::uuid;
    v_ts := (h->>'x-deskilo-timestamp')::bigint;
    v_given := decode(h->>'x-deskilo-signature', 'hex');
  exception when others then
    return jsonb_build_object('outcome', 'malformed');
  end;
  if h->>'x-deskilo-protocol' is distinct from '1' or v_purpose is null
     or v_source is null or v_target is null or v_event is null or v_ts is null
     or v_given is null or coalesce(v_digest, '') !~ '^[0-9a-f]{64}$' or p_raw is null then
    return jsonb_build_object('outcome', 'malformed');
  end if;
  if v_target <> public.installation_id() then
    return jsonb_build_object('outcome', 'unauthorized');
  end if;
  select * into v_key from public.federation_keys
   where peer_installation_id = v_source and direction = 'inbound'
     and purpose = v_purpose and retired_at is null;
  if v_key.key_id is null then
    return jsonb_build_object('outcome', 'unauthorized');
  end if;
  select decrypted_secret into v_secret from vault.decrypted_secrets
   where id = v_key.vault_secret_id;
  if v_secret is null or v_key.key_id is distinct from h->>'x-deskilo-key' then
    return jsonb_build_object('outcome', 'unauthorized');
  end if;
  v_expected := extensions.hmac(convert_to(public.federation_signing_input(p_method, p_path,
      v_purpose, v_source, v_target, v_event, v_ts, v_digest, v_key.key_id), 'UTF8'),
    convert_to(v_secret, 'UTF8'), 'sha256');
  if extensions.hmac(v_expected, v_nonce, 'sha256')
     <> extensions.hmac(v_given, v_nonce, 'sha256') then
    return jsonb_build_object('outcome', 'unauthorized');
  end if;
  if encode(extensions.digest(p_raw, 'sha256'), 'hex') <> v_digest then
    return jsonb_build_object('outcome', 'bad_digest');
  end if;
  if v_ts > extract(epoch from now()) + v_skew then
    return jsonb_build_object('outcome', 'future_request');
  end if;
  if v_ts < extract(epoch from now()) - v_skew
            - (public.setting_value(null, 'identity.status_assertion_lifetime_seconds') #>> '{}')::int then
    return jsonb_build_object('outcome', 'stale_request');
  end if;
  return jsonb_build_object('outcome', 'verified', 'purpose', v_purpose, 'source', v_source,
    'event', v_event, 'digest', v_digest, 'timestamp', v_ts);
end;
$function$
