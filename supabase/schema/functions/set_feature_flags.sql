-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_feature_flags(p_workspace_id uuid, p_flags jsonb, p_expected jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only an owner changes the features' using errcode = 'DKN01';
  end if;
  return public.feature_flags_write(p_workspace_id, p_flags, p_expected, '{"source": "by_hand"}'::jsonb);
end $function$
