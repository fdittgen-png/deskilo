-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.floor_plan_rows(p_tree jsonb)
 RETURNS TABLE(key text, data jsonb)
 LANGUAGE sql
 IMMUTABLE
AS $function$
  with lv as (select value as l from jsonb_array_elements(coalesce(p_tree, '[]'::jsonb))),
  ok as (select l, o.value as o, case when coalesce(o.value->>'name', '') <> '' then o.value->>'name' else 'xy:' || (o.value->>'x') || ',' || (o.value->>'y') end as okey
         from lv, jsonb_array_elements(coalesce(l->'offices', '[]'::jsonb)) o),
  dk as (select l, o, okey, d.value as d, case when coalesce(d.value->>'name', '') <> '' then d.value->>'name' else 'xy:' || (d.value->>'x') || ',' || (d.value->>'y') end as dkey
         from ok, jsonb_array_elements(coalesce(o->'desks', '[]'::jsonb)) d),
  sk as (select l, okey, dkey, s.value as s, case when coalesce(s.value->>'name', '') <> '' then s.value->>'name' else 'xy:' || (s.value->>'x') || ',' || (s.value->>'y') end as skey
         from dk, jsonb_array_elements(coalesce(d->'seats', '[]'::jsonb)) s)
  -- the background compares by file name: the prefix is each side's own
  select 'L:' || (l->>'name'), (l - 'offices' - 'images' - 'background_path') || jsonb_build_object('background', regexp_replace(coalesce(l->>'background_path', ''), '^.*/', '')) from lv
  union all
  select 'I:' || (l->>'name') || '/' || regexp_replace(i.value->>'storage_path', '^.*/', ''), i.value - 'storage_path' from lv, jsonb_array_elements(coalesce(l->'images', '[]'::jsonb)) i
  union all
  select 'O:' || (l->>'name') || '/' || okey, o - 'desks' from ok
  union all
  select 'D:' || (l->>'name') || '/' || okey || '/' || dkey, d - 'seats' from dk
  union all
  select 'S:' || (l->>'name') || '/' || okey || '/' || dkey || '/' || skey, s from sk;
$function$
