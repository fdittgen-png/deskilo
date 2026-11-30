-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_bank_entry(p_workspace_id uuid, p_invoice_id uuid, p_entry jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when facts = '{}'::jsonb then p_entry
              else jsonb_build_array((p_entry -> 0) || facts) end
    from (select public.bank_line_facts(p_workspace_id, p_invoice_id) as facts) f;
$function$
