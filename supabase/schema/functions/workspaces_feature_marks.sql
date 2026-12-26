-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_feature_marks()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_flags jsonb;
  v_key text;
begin
  if coalesce(current_setting('deskilo.feature_marks', true), '') = 'write' then
    return new;
  end if;
  v_flags := public.feature_flags_without_marks(new.feature_flags);
  if tg_op = 'UPDATE' then
    for v_key in select e.feature_key
                   from jsonb_each(coalesce(old.feature_flags, '{}'::jsonb)) m
                   join public.feature_registry_entries e on e.feature_key || 'WithoutNeeds' = m.key
                  where m.value = 'true'::jsonb
                    and public.feature_raw(v_flags, e.feature_key)
                    and exists (select 1 from unnest(e.also_needs) n(key) where not public.feature_effective_in(v_flags, n.key)) loop
      v_flags := coalesce(v_flags, '{}'::jsonb) || jsonb_build_object(v_key || 'WithoutNeeds', true);
    end loop;
  end if;
  new.feature_flags := v_flags;
  return new;
end;
$function$
