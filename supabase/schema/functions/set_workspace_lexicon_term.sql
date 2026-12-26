-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_lexicon_term(p_workspace_id uuid, p_locale text, p_key text, p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_lex jsonb; v_declared text[]; v_found text[];
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'workspaceSettings') then
    raise exception 'only workspace settings managers may change the wording' using errcode = 'DKN01';
  end if;
  if p_text is not null then
    perform public.require_feature(p_workspace_id, 'workspaceVocabulary');
  end if;
  if p_locale not in ('en','fr','de','es','it') then
    raise exception 'unsupported locale %', p_locale;
  end if;
  select placeholders into v_declared
    from public.lexicon_allowed_keys() where key = p_key;
  if v_declared is null then
    raise exception 'unknown wording key %', p_key;
  end if;

  if p_text is null then
    update public.workspaces
       set lexicon = case when lexicon->p_locale is null then lexicon
                          else jsonb_set(lexicon, array[p_locale],
                                         (lexicon->p_locale) - p_key) end
     where id = p_workspace_id
    returning lexicon into v_lex;
  else
    if length(p_text) > 120 then
      raise exception 'a word is at most 120 characters';
    end if;
    select coalesce(array_agg(distinct m[1] order by m[1]), '{}'::text[])
      into v_found from regexp_matches(p_text, '\{(\w+)\}', 'g') m;
    if v_found is distinct from v_declared then
      raise exception 'the wording must carry exactly the placeholders %', v_declared;
    end if;
    update public.workspaces
       set lexicon = jsonb_set(coalesce(lexicon, '{}'::jsonb), array[p_locale],
             coalesce(lexicon->p_locale, '{}'::jsonb)
               || jsonb_build_object(p_key, p_text), true)
     where id = p_workspace_id
    returning lexicon into v_lex;
  end if;

  if v_lex is null then raise exception 'unknown workspace'; end if;
  return v_lex;
end $function$
