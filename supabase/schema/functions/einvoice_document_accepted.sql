-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_document_accepted(p_phase text, p_verdict jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_phase = 'accepted', false)
     and coalesce(p_verdict ->> 'status', '') = 'accepted'
     and coalesce(p_verdict ->> 'document', '') <> 'rejected'
$function$
