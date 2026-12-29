-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.records_of_access_at_rest()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['bi_export_evidence', 'book_exports', 'client_record_exports', 'client_record_reads', 'data_access_log',
               'platform_access_log', 'workspace_recovery_evidence']
$function$
