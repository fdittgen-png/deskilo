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
  v_on boolean;
  v_key text := p_key;
  v_depth int := 0;
begin
  -- no key names no feature: off, like an unknown one
  if p_key is null then
    return false;
  end if;
  while v_key is not null loop
    select e.parent, e.default_on and e.core into v_parent, v_default
      from public.feature_registry_entries e where e.feature_key = v_key;
    -- An unknown key is off: a gate must never open on a typo. A parent without a row follows what is stored for it.
    if not found and v_depth = 0 then
      return false;
    end if;
    -- the rule of feature_raw, on the row already read
    v_on := case when jsonb_typeof(p_flags -> v_key) = 'boolean' then (p_flags -> v_key)::boolean
                 else coalesce(v_default, false) end;
    if not v_on then
      return false;
    end if;
    v_key := v_parent;
    v_depth := v_depth + 1;
    if v_depth > 32 then
      raise exception 'feature registry cycle at %', p_key using errcode = 'XX000';
    end if;
  end loop;
  return true;
end;
$function$
