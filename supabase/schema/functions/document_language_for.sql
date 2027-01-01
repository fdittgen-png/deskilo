-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_language_for(p_workspace_id uuid, p_member_id uuid, p_parties jsonb DEFAULT '{}'::jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.invoice_document_language(w.id, p_member_id,
           coalesce(nullif(p_parties #>> '{seller,country}', ''), public.member_issuer_country(w.id, p_member_id)),
           coalesce(nullif(p_parties #>> '{seller,subdivision}', ''), w.invoice_legal ->> 'subdivision', ''),
           public.workspace_today(w.id))
    from public.workspaces w where w.id = p_workspace_id
$function$
