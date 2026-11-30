-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.imported_lexicon(p_current jsonb, p_incoming jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_clean jsonb := '{}'::jsonb;
  v_locale record;
  v_term record;
  v_terms jsonb;
  v_out jsonb;
begin
  if p_incoming is null or jsonb_typeof(p_incoming) <> 'object' then
    return case when p_mode = 'merge' then coalesce(p_current, '{}'::jsonb) else '{}'::jsonb end;
  end if;
  for v_locale in select key, value from jsonb_each(p_incoming) loop
    if jsonb_typeof(v_locale.value) <> 'object' then continue; end if;
    v_terms := '{}'::jsonb;
    for v_term in select key, value from jsonb_each(v_locale.value) loop
      if jsonb_typeof(v_term.value) = 'string'
         and btrim(v_term.value #>> '{}') <> ''
         and exists (select 1 from public.lexicon_allowed_keys() k where k.key = v_term.key) then
        v_terms := v_terms || jsonb_build_object(v_term.key, v_term.value);
      end if;
    end loop;
    if v_terms <> '{}'::jsonb then
      v_clean := v_clean || jsonb_build_object(v_locale.key, v_terms);
    end if;
  end loop;
  if p_mode <> 'merge' then
    return v_clean;
  end if;
  v_out := coalesce(p_current, '{}'::jsonb);
  for v_locale in select key, value from jsonb_each(v_clean) loop
    v_out := v_out || jsonb_build_object(v_locale.key,
      coalesce(v_out->v_locale.key, '{}'::jsonb) || v_locale.value);
  end loop;
  return v_out;
end;
$function$
