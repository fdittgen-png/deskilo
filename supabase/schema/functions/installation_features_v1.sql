-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.installation_features_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'sign in to read the installation''s features');
  end if;
  return (
    select coalesce(jsonb_object_agg(r.feature_key, coalesce(c.enabled, r.default_on) order by r.feature_key), '{}'::jsonb)
      from public.feature_registry_entries r
      left join public.installation_features c on c.feature_key = r.feature_key
     where r.feature_key = any (public.installation_feature_keys()));
end;
$function$
