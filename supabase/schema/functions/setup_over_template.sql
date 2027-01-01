-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_over_template(p_setup jsonb, p_brought workspace_setup_journeys, p_vat_asked boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_setup jsonb := p_setup;
  v_undecided jsonb := coalesce(p_setup -> 'undecided', '[]'::jsonb);
  v_part text;
  v_sent jsonb;
  v_sources jsonb;
  v_there jsonb;
  v_there_sources jsonb;
  v_counts text[];
begin
  foreach v_part in array array['answer', 'level'] loop
    v_sent := coalesce(p_setup -> (v_part || 's'), '{}'::jsonb);
    v_sources := coalesce(p_setup -> (v_part || '_sources'), '{}'::jsonb);
    -- what is no answer goes on as it was sent: the store refuses it by its name
    if jsonb_typeof(v_sent) <> 'object' or jsonb_typeof(v_sources) <> 'object' or jsonb_typeof(v_undecided) <> 'array' then
      return p_setup;
    end if;
    v_there := case v_part when 'answer' then p_brought.answers else p_brought.levels end;
    v_there_sources := case v_part when 'answer' then p_brought.answer_sources else p_brought.level_sources end;
    select coalesce(array_agg(e.key), '{}') into v_counts from jsonb_each(v_sent) e
     where not v_there ? e.key
        or (v_sources ->> e.key = 'owner' and not v_undecided ? e.key)
        or (e.key = 'vat_registered' and p_vat_asked);
    v_setup := v_setup || jsonb_build_object(
      v_part || 's', v_there || (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(v_sent) e where e.key = any (v_counts)),
      v_part || '_sources', (v_there_sources - v_counts)
        || (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(v_sources) e where e.key = any (v_counts)));
    if v_part = 'answer' then
      v_setup := v_setup || jsonb_build_object('undecided', (select coalesce(jsonb_agg(q), '[]'::jsonb)
        from jsonb_array_elements_text(v_undecided) q where not v_there ? q or q = any (v_counts)));
    end if;
  end loop;
  return v_setup;
end;
$function$
