-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_basics_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_now jsonb;
  v_new jsonb;
  v_changes jsonb := '[]'::jsonb;
  k text;
begin
  select jsonb_build_object('timezone', coalesce(w.timezone, ''),
                            'default_locale', coalesce(w.default_locale, ''),
                            'address', coalesce(w.address, ''))
    into v_now
    from public.workspaces w
   where w.id = p_workspace_id;
  if v_now is null then
    raise exception 'unknown workspace' using errcode = '22023';
  end if;
  v_new := v_now;
  if p_args ? 'timezone' then
    if not exists (select 1 from pg_timezone_names n where n.name = p_args->>'timezone') then
      raise exception 'timezone is an IANA name such as Europe/Paris' using errcode = '22023';
    end if;
    v_new := jsonb_set(v_new, '{timezone}', to_jsonb(p_args->>'timezone'));
  end if;
  if p_args ? 'default_locale' then
    if coalesce(p_args->>'default_locale', '') <> all (array['en', 'fr', 'de', 'es', 'it']) then
      raise exception 'default_locale is one of en, fr, de, es, it' using errcode = '22023';
    end if;
    v_new := jsonb_set(v_new, '{default_locale}', to_jsonb(p_args->>'default_locale'));
  end if;
  if p_args ? 'address' then
    if length(btrim(coalesce(p_args->>'address', ''))) > 300 or coalesce(p_args->>'address', '') ~ '[\r\n]' then
      raise exception 'address is one line of at most 300 characters' using errcode = '22023';
    end if;
    v_new := jsonb_set(v_new, '{address}', to_jsonb(btrim(p_args->>'address')));
  end if;
  foreach k in array array['timezone', 'default_locale', 'address'] loop
    if v_new->k <> v_now->k then
      v_changes := v_changes || jsonb_build_object('field', k, 'from', v_now->k, 'to', v_new->k);
    end if;
  end loop;
  return jsonb_build_object('changes', v_changes, 'revision', md5(v_now::text));
end;
$function$
