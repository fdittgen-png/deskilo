-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.badge_pin_needs_review(p_workspace_id uuid, p_member_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id,'operateKiosk') then
    raise exception 'not allowed';
  end if;
  if not public.feature_effective(p_workspace_id,'badgeSignIn') then return false; end if;
  return exists (
    select 1 from public.members m join public.account_badge_pins k on k.user_id=m.user_id
     where m.workspace_id=p_workspace_id and m.id=p_member_id
       and (k.pin_length is null or k.pin_length <
         (public.setting_value(null,'security.badge_pin_min_length') #>> '{}')::int)
  );
end;
$function$
