-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_personal_preferences(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_defaults jsonb; v_overrides jsonb := '{}'::jsonb; v_member uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  perform public.mcp_require_native();
  select d.preferences into v_defaults from public.directory_people d
    join public.profiles p on p.person_id=d.id where p.id=auth.uid();
  if p_workspace_id is not null then
    select id into v_member from public.members where workspace_id=p_workspace_id
      and user_id=auth.uid() and status in ('active','paused','pending');
    if v_member is null then raise exception 'membership unavailable'; end if;
    select preferences into v_overrides from public.member_preference_overrides where member_id=v_member;
  end if;
  return jsonb_build_object('defaults',coalesce(v_defaults,'{}'::jsonb),
    'overrides',coalesce(v_overrides,'{}'::jsonb));
end;
$function$
