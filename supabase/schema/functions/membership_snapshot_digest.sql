-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_snapshot_digest(p_entries jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select encode(extensions.digest(convert_to(coalesce(string_agg(
           (e->>0) || ' ' || (e->>1) || ' ' || (e->>2) || ' ' || (e->>3), E'\n'
           order by (e->>0) collate "C", (e->>1) collate "C"), ''), 'UTF8'), 'sha256'), 'hex')
    from jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) e;
$function$
