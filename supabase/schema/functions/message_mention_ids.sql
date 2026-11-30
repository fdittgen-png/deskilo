-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_mention_ids(p_body text)
 RETURNS uuid[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(distinct (m[1])::uuid), '{}'::uuid[])
    from regexp_matches(coalesce(p_body, ''), '\[at:([0-9a-fA-F-]{36})\|', 'g') as m
$function$
