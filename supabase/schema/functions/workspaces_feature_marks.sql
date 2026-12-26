-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_feature_marks()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_flags jsonb;
  v_mark text;
  v_key text;
begin
  if coalesce(current_setting('deskilo.feature_marks', true), '') = 'write' then
    return new;
  end if;
  v_flags := public.feature_flags_without_marks(new.feature_flags);
  if tg_op = 'UPDATE' then
    for v_mark in select m.key from jsonb_each(coalesce(old.feature_flags, '{}'::jsonb)) m
                   where m.key ~ 'WithoutNeeds$' and m.value = 'true'::jsonb loop
      v_key := left(v_mark, -length('WithoutNeeds'));
      if public.feature_raw(v_flags, v_key)
         and exists (select 1 from public.feature_registry_entries e cross join lateral unnest(e.also_needs) n(key)
                      where e.feature_key = v_key and not public.feature_effective_in(v_flags, n.key)) then
        v_flags := coalesce(v_flags, '{}'::jsonb) || jsonb_build_object(v_mark, true);
      end if;
    end loop;
  end if;
  new.feature_flags := v_flags;
  return new;
end;
$function$
