-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.inquiry_request_digest(p_kind text, p_target uuid, p_body text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select encode(sha256(convert_to(jsonb_build_object(
    'kind', p_kind, 'target', p_target, 'body', btrim(coalesce(p_body, '')))::text, 'UTF8')), 'hex')
$function$
