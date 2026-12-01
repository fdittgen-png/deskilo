-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tell_owners_kiosk_device(p_workspace_id uuid, p_change text, p_device kiosk_devices)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  select p_workspace_id, 'kiosk_device', 'created',
         (select a.id from public.members a
           where a.workspace_id = p_workspace_id and a.user_id = auth.uid() limit 1),
         m.id,
         jsonb_build_object('change', p_change, 'device_id', p_device.id, 'device_name', p_device.name),
         'applied'
    from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active'
     and (m.is_owner or m.co_owner = 'active')
$function$
