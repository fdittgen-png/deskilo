-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_effective_in(p_flags jsonb, p_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_parent text;
  v_default boolean;
  v_needs text[];
  v_on boolean;
  v_key text := p_key;
  v_open text[] := '{}';
  v_depth int := 0;
  v_steps int := 0;
begin
  -- no key names no feature: off, like an unknown one
  if p_key is null then
    return false;
  end if;
  loop
    while v_key is not null loop
      select e.parent, e.default_on and e.core, e.also_needs into v_parent, v_default, v_needs
        from public.feature_registry_entries e where e.feature_key = v_key;
      -- An unknown key is off: a gate must never open on a typo. One above it without a row follows what is stored for it.
      if not found and v_steps = 0 then
        return false;
      end if;
      -- the rule of feature_raw, on the row already read
      v_on := case when jsonb_typeof(p_flags -> v_key) = 'boolean' then (p_flags -> v_key)::boolean
                   else coalesce(v_default, false) end;
      if not v_on then
        return false;
      end if;
      if v_needs is not null and (p_flags -> (v_key || 'WithoutNeeds')) is distinct from 'true'::jsonb then
        v_open := v_open || v_needs;
      end if;
      v_key := v_parent;
      v_depth := v_depth + 1;
      v_steps := v_steps + 1;
      if v_depth > 32 or v_steps > 256 then
        raise exception 'feature registry cycle at %', p_key using errcode = 'XX000';
      end if;
    end loop;
    exit when cardinality(v_open) = 0;
    v_key := v_open[1];
    v_open := v_open[2:];
    v_depth := 0;
  end loop;
  return true;
end;
$function$
