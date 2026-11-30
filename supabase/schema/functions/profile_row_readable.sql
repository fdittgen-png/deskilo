-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.profile_row_readable(p_subject uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid := auth.uid();
begin
  if v_me is null or p_subject is null then return false; end if;
  if p_subject = v_me then return true; end if;
  if exists (
    select 1 from public.members a
      join public.members b on b.workspace_id = a.workspace_id
     where a.user_id = v_me and b.user_id = p_subject
       and a.status in ('active', 'paused') and b.status in ('active', 'paused')
       and (public.has_permission(a.workspace_id, 'viewPersonalData')
            or public.has_permission(a.workspace_id, 'issueInvoices'))) then
    return true;
  end if;
  if coalesce(current_setting('request.path', true), '') = '/profiles'
     and coalesce(current_setting('request.method', true), '') in ('GET', 'HEAD')
     and public.shares_workspace_with(p_subject) then
    raise exception 'client update required: space mates are read through member_profiles (#1833)'
      using errcode = 'PT426', hint = 'Update Deskilo to the current version.';
  end if;
  return false;
end;
$function$
