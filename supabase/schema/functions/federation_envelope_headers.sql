-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.federation_envelope_headers(p_purpose text, p_target uuid, p_event uuid, p_path text, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key public.federation_keys;
  v_secret text;
  v_source uuid := public.installation_id();
  v_digest text := encode(extensions.digest(convert_to(p_body::text, 'UTF8'), 'sha256'), 'hex');
  v_ts bigint := floor(extract(epoch from now()))::bigint;
begin
  select * into v_key from public.federation_keys
   where peer_installation_id = p_target and direction = 'outbound'
     and purpose = p_purpose and retired_at is null;
  select decrypted_secret into v_secret from vault.decrypted_secrets
   where id = v_key.vault_secret_id;
  if v_secret is null then
    raise exception 'no outbound % key for installation %', p_purpose, p_target
      using errcode = 'P0002';
  end if;
  return jsonb_build_object(
    'x-deskilo-protocol', '1', 'x-deskilo-purpose', p_purpose,
    'x-deskilo-source', v_source, 'x-deskilo-target', p_target,
    'x-deskilo-event', p_event, 'x-deskilo-timestamp', v_ts::text,
    'x-deskilo-digest', v_digest, 'x-deskilo-key', v_key.key_id,
    'x-deskilo-signature', encode(extensions.hmac(
      convert_to(public.federation_signing_input('POST', p_path, p_purpose, v_source, p_target,
        p_event, v_ts, v_digest, v_key.key_id), 'UTF8'),
      convert_to(v_secret, 'UTF8'), 'sha256'), 'hex'));
end;
$function$
