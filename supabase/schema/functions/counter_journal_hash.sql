-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_hash(p_position bigint, p_previous text, p_kind text, p_body text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select encode(extensions.digest(convert_to(p_position::text || '|' || p_previous || '|' || p_kind || '|' || p_body, 'UTF8'),
                                  'sha256'), 'hex')
$function$
