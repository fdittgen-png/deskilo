-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.enrol_kiosk_device_v1(p_workspace_id uuid, p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_credential text;
  v_row public.kiosk_devices;
begin
  if not public.may_manage_kiosk_devices(p_workspace_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'kioskEnrolment') then
    raise exception 'kiosk enrolment is off' using errcode = '42501';
  end if;
  if length(btrim(coalesce(p_name, ''))) not between 1 and 80 then
    raise exception 'a name of 1 to 80 characters is required' using errcode = '22023';
  end if;
  v_credential := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.kiosk_devices (workspace_id, name, secret_hash, enrolled_by)
  values (p_workspace_id, btrim(p_name),
          encode(extensions.digest(v_credential, 'sha256'), 'hex'),
          (select m.id from public.members m
            where m.workspace_id = p_workspace_id and m.user_id = auth.uid() limit 1))
  returning * into v_row;
  perform public.tell_owners_kiosk_device(p_workspace_id, 'enrolled', v_row);
  return jsonb_build_object('device_id', v_row.id, 'credential', v_credential);
end;
$function$
