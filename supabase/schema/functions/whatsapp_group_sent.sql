-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_sent(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
select coalesce(jsonb_object_agg(e.key, case
      when e.key in ('name', 'purpose', 'link') then to_jsonb(btrim(coalesce(e.value #>> '{}', '')))
      when e.key = 'audience' and jsonb_typeof(e.value) = 'object' then jsonb_build_object('kind', e.value -> 'kind') || case
        when e.value ->> 'kind' = 'everybody' then '{}'::jsonb
        when e.value ->> 'kind' = 'roles' then jsonb_build_object('roles', (
          select coalesce(jsonb_agg(distinct r collate "C" order by r collate "C"), '[]'::jsonb)
            from jsonb_array_elements_text(case when jsonb_typeof(e.value -> 'roles') = 'array' then e.value -> 'roles' else '[]'::jsonb end) r))
        else jsonb_build_object('id', e.value -> 'id') end
      else e.value end), '{}'::jsonb)
    from jsonb_each(case when jsonb_typeof(p) = 'object' then p else '{}'::jsonb end) e
$function$
