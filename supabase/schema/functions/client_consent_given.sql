-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_consent_given(p_workspace_id uuid, p_member_id uuid, p_purpose text, p_document_version text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select c.decision = 'given' and c.document_version = btrim(p_document_version)
                     from public.client_record_consents c
                    where c.workspace_id = p_workspace_id and c.member_id = p_member_id and c.purpose = btrim(p_purpose)
                    order by c.version desc limit 1), false)
$function$
