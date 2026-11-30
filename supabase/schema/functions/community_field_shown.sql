-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.community_field_shown(p_owner uuid, p_field text, p_viewer uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_audience text;
begin
  if p_viewer is not null then
    return public.account_field_visible_to(p_owner, p_field, p_viewer);
  end if;
  v_audience := public.account_audience_of(p_owner, p_field);
  return v_audience in ('signed_in', 'my_spaces')
    or (v_audience = 'chosen_spaces' and exists (
      select 1 from public.account_field_audience_spaces s
       where s.user_id = p_owner and s.field = p_field));
end;
$function$
