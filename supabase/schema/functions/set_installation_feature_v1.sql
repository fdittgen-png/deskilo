-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_installation_feature_v1(p_key text, p_on boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner switches the installation''s features');
  end if;
  if p_key is null or not (p_key = any (public.installation_feature_keys())) or p_on is null then
    raise exception 'not a feature of the installation' using errcode = 'DKN02', detail = 'installation_feature';
  end if;
  insert into public.installation_features as f (feature_key, enabled) values (p_key, p_on)
  on conflict (feature_key) do update set enabled = excluded.enabled;
  return public.installation_features_v1();
end;
$function$
