-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kiosk_devices_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.may_manage_kiosk_devices(p_workspace_id) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'name', d.name,
             'enrolled_by', public.profile_full_name(p),
             'enrolled_at', d.enrolled_at, 'last_used_at', d.last_used_at,
             'revoked_at', d.revoked_at) order by d.enrolled_at desc, d.id)
      from public.kiosk_devices d
      left join public.members m on m.id = d.enrolled_by
      left join public.profiles p on p.id = m.user_id
     where d.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
