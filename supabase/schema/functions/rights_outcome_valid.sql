-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rights_outcome_valid(p_outcome jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_typeof(p_outcome) = 'object'
     and not exists (
       select 1 from jsonb_object_keys(p_outcome) k
        where k not in ('removed', 'corrected', 'restricted', 'retained',
                        'pending_external', 'failed'))
     and not exists (
       select 1 from jsonb_each(p_outcome) e
        where jsonb_typeof(e.value) <> 'array')
     and exists (
       select 1 from jsonb_each(p_outcome) e, jsonb_array_elements(e.value) i)
     and not exists (
       select 1 from jsonb_each(p_outcome) e, jsonb_array_elements(e.value) i
        where coalesce(btrim(i->>'store'), '') = '')
     -- Kept data says why and for how long.
     and not exists (
       select 1 from jsonb_array_elements(coalesce(p_outcome->'retained', '[]'::jsonb)) i
        where coalesce(btrim(i->>'basis'), '') = ''
           or coalesce(btrim(i->>'period'), '') = '');
$function$
