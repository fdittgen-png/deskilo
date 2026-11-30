-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_kiosk_device_v1(p_device_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.kiosk_devices;
begin
  select * into v_row from public.kiosk_devices where id = p_device_id for update;
  if v_row.id is null or not public.may_manage_kiosk_devices(v_row.workspace_id) then
    raise exception 'unknown device' using errcode = '42501';
  end if;
  if v_row.revoked_at is not null then
    return false;
  end if;
  update public.kiosk_devices
     set revoked_at = now(),
         revoked_by = (select m.id from public.members m
                        where m.workspace_id = v_row.workspace_id and m.user_id = auth.uid() limit 1)
   where id = p_device_id
  returning * into v_row;
  perform public.tell_owners_kiosk_device(v_row.workspace_id, 'revoked', v_row);
  return true;
end;
$function$
