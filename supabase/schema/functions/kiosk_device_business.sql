-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kiosk_device_business(p_device_id uuid, p_secret text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_presented text := encode(extensions.digest(coalesce(p_secret, ''), 'sha256'), 'hex');
  v_row public.kiosk_devices;
  v_same boolean;
begin
  select * into v_row from public.kiosk_devices
   where id = p_device_id and revoked_at is null;
  v_same := public.same_sha256_hex(v_presented,
    coalesce(v_row.secret_hash, repeat('0', 64)));
  if v_row.id is null or not v_same or coalesce(p_secret, '') = ''
     or not public.feature_effective(v_row.workspace_id, 'kioskEnrolment') then
    return null;
  end if;
  return v_row.workspace_id;
end;
$function$
