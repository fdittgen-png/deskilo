-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_category_activity(p_row service_categories, p_category jsonb)
 RETURNS service_categories
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.service_categories := p_row;
  v_variant text := p_category ->> 'variant';
  v_words jsonb := nullif(p_category -> 'words', 'null'::jsonb);
  v_rules jsonb := nullif(p_category -> 'rules', 'null'::jsonb);
begin
  if p_category ? 'variant' then
    -- a kind switched off later stays with the category that has it: its sheet sends it back unchanged
    if v_variant is distinct from p_row.variant and v_variant is not null
       and not exists (select 1 from public.session_variants v where v.code = v_variant and v.active) then
      raise exception 'this kind of activity is not offered' using errcode = 'DKX04', detail = 'variant_unknown';
    end if;
    v_row.variant := v_variant;
  end if;
  if p_category ? 'words' then
    if v_words is null then
      v_row.words := '{}'::jsonb;
    else
      if jsonb_typeof(v_words) <> 'object' or jsonb_path_exists(v_words, 'strict $.* ? (@.type() != "object")') then
        raise exception 'the words of an activity stand by language and key' using errcode = 'DKX04', detail = 'words_malformed';
      end if;
      if exists (
           select 1 from jsonb_each(v_words) l(locale, words)
             left join lateral jsonb_each_text(l.words) w(key, word) on true
             left join public.lexicon_allowed_keys() k on k.key = w.key and starts_with(k.key, 'session')
            where l.locale not in ('en', 'fr', 'de', 'es', 'it')
               or (w.key is not null and k.key is null)
               or jsonb_typeof(l.words -> w.key) not in ('string', 'null')
               or btrim(w.word) = '' or char_length(w.word) > 120
               or (w.word is not null and k.placeholders is distinct from
                     (select coalesce(array_agg(distinct m[1] order by m[1]), '{}'::text[]) from regexp_matches(w.word, '\{(\w+)\}', 'g') m))) then
        raise exception 'a word of an activity is one of the words of the sessions' using errcode = 'DKX04', detail = 'words_malformed';
      end if;
      select coalesce(jsonb_object_agg(x.locale, x.words), '{}'::jsonb) into v_row.words
        from (select l.locale, jsonb_strip_nulls(coalesce(p_row.words -> l.locale, '{}'::jsonb) || coalesce(v_words -> l.locale, '{}'::jsonb)) as words
                from unnest(array['en', 'fr', 'de', 'es', 'it']) l(locale)) x
       where x.words <> '{}'::jsonb;
    end if;
  end if;
  if p_category ? 'rules' then
    if v_rules is null then
      -- every rule named and empty
      select jsonb_object_agg(k, null) into v_rules from jsonb_object_keys(public.service_category_rules(p_row)) k;
    end if;
    if jsonb_typeof(v_rules) <> 'object' then
      raise exception 'the booking rules of an activity stand by key' using errcode = 'DKX04', detail = 'rules_malformed';
    end if;
    if exists (
         select 1 from jsonb_each(v_rules) r(key, value)
          where not public.service_category_rules(p_row) ? r.key
             or jsonb_typeof(r.value) not in ('null', case when r.key in ('late_cost', 'no_show_cost') then 'string'
                                                           when r.key = 'waiting_list' then 'boolean' else 'number' end)
             or (jsonb_typeof(r.value) = 'number' and r.value::text !~ '^[0-9]{1,6}$')) then
      raise exception 'a booking rule of an activity is one a service can have' using errcode = 'DKX04', detail = 'rules_malformed';
    end if;
    select x.* into v_row
      from jsonb_populate_record(v_row, (select coalesce(jsonb_object_agg('session_' || r.key, r.value), '{}'::jsonb)
                                           from jsonb_each(v_rules) r(key, value))) x;
  end if;
  return v_row;
end;
$function$
