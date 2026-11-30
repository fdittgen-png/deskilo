-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_einvoice_address(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object(
             'endpoint_id', coalesce(w.invoice_legal ->> 'einvoice_endpoint_id', ''),
             'endpoint_scheme', coalesce(w.invoice_legal ->> 'einvoice_endpoint_scheme', ''),
             'subdivision', coalesce(w.invoice_legal ->> 'subdivision', ''),
             'email', coalesce(w.invoice_legal ->> 'contact_email', ''),
             'phone', coalesce(w.invoice_legal ->> 'contact_phone', ''))
      from public.workspaces w where w.id = p_workspace_id), '{}'::jsonb);
$function$
