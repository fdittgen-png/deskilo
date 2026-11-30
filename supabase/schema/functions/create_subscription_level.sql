-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_subscription_level(p_workspace_id uuid, p_percent integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_min int;
  v_max int;
  v_presets jsonb;
  v_levels jsonb;
  v_enabled jsonb;
  v_extra jsonb;
begin
  if auth.uid() is null or p_workspace_id is null
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only whoever manages billing may add a subscription level' using errcode = '42501';
  end if;
  -- The billing screen sits behind the money functionality (route /billing).
  if not public.feature_effective(p_workspace_id, 'moneyTab') then
    raise exception 'money is switched off in this space' using errcode = '55000';
  end if;

  select (f->>'min')::int, (f->>'max')::int into v_min, v_max
    from jsonb_array_elements(public.template_field_registry()) f
   where f->>'id' = 'workspace.subscription_levels.extra_levels';
  if v_min is null or v_max is null then
    raise exception 'the bounds of a subscription level are not defined' using errcode = 'XX000';
  end if;
  if p_percent is null or p_percent < v_min or p_percent > v_max then
    raise exception 'a subscription level is a percentage from % to %', v_min, v_max using errcode = '22023';
  end if;

  select substring(pg_get_expr(d.adbin, d.adrelid) from '^''(.*)''::jsonb$')::jsonb -> 'enabled_presets'
    into v_presets
    from pg_attrdef d
    join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
   where d.adrelid = 'public.workspaces'::regclass and a.attname = 'subscription_levels';
  if v_presets is null then
    raise exception 'the preset levels are not defined' using errcode = 'XX000';
  end if;

  select subscription_levels into v_levels from public.workspaces where id = p_workspace_id for update;
  v_enabled := coalesce(v_levels -> 'enabled_presets', '[]'::jsonb);
  v_extra := coalesce(v_levels -> 'extra_levels', '[]'::jsonb);
  if v_enabled @> to_jsonb(p_percent) or v_extra @> to_jsonb(p_percent) then
    raise exception 'this subscription level is already offered' using errcode = '23505';
  end if;

  if v_presets @> to_jsonb(p_percent) then
    select jsonb_agg(x order by (x #>> '{}')::int) into v_enabled
      from jsonb_array_elements(v_enabled || to_jsonb(p_percent)) x;
  else
    select jsonb_agg(x order by (x #>> '{}')::int) into v_extra
      from jsonb_array_elements(v_extra || to_jsonb(p_percent)) x;
  end if;
  v_levels := coalesce(v_levels, '{}'::jsonb)
              || jsonb_build_object('enabled_presets', v_enabled, 'extra_levels', v_extra);

  update public.workspaces set subscription_levels = v_levels where id = p_workspace_id;
  return v_levels;
end;
$function$
