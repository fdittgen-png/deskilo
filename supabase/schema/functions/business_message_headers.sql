-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_message_headers(p_key_id text, p_key text, p_target uuid, p_event uuid, p_body text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_source uuid := public.installation_id();
  v_target uuid := coalesce(p_target, '00000000-0000-0000-0000-000000000000');
  v_digest text := encode(extensions.digest(convert_to(p_body, 'UTF8'), 'sha256'), 'hex');
  v_ts bigint := floor(extract(epoch from now()))::bigint;
begin
  return jsonb_build_object(
    'x-deskilo-protocol', '1', 'x-deskilo-purpose', 'business_link', 'x-deskilo-source', v_source, 'x-deskilo-target', v_target,
    'x-deskilo-event', p_event, 'x-deskilo-timestamp', v_ts::text, 'x-deskilo-digest', v_digest, 'x-deskilo-key', p_key_id,
    'x-deskilo-signature', encode(extensions.hmac(
      convert_to(public.federation_signing_input('POST', '/business-inbox', 'business_link', v_source, v_target, p_event, v_ts,
                                                 v_digest, p_key_id), 'UTF8'),
      convert_to(p_key, 'UTF8'), 'sha256'), 'hex'));
end;
$function$
