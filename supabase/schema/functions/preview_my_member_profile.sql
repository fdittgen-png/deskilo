-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_my_member_profile(p_as text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_as is null or p_as not in ('space_mate', 'personal_data', 'privacy_admin') then
    raise exception 'unknown audience';
  end if;
  return public.member_profile_projection(auth.uid(), case p_as
    when 'space_mate' then array['community']
    when 'personal_data' then array['community', 'operational']
    else array['community', 'operational', 'birthday'] end, null);
end;
$function$
