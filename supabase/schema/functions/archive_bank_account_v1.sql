-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.archive_bank_account_v1(p_workspace_id uuid, p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.bank_import_actor(p_workspace_id, 'issueInvoices');
begin
  update public.bank_accounts set archived = true where id = p_id and workspace_id = p_workspace_id and not archived;
  return found;
end;
$function$
