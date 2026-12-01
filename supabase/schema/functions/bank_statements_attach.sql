-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_statements_attach(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n integer;
begin
  update public.bank_statements s set bank_account_id = a.id
    from public.bank_accounts a
   where s.workspace_id = p_workspace_id and a.workspace_id = p_workspace_id and not a.archived
     and s.bank_account_id is null and public.bank_account_key(s.account) = any (public.bank_account_keys(a))
     and s.currency = a.currency;
  get diagnostics v_n = row_count;
  update public.bank_statement_lines l set bank_account_id = s.bank_account_id
    from public.bank_statements s
   where l.statement_id = s.id and s.workspace_id = p_workspace_id
     and s.bank_account_id is not null and l.bank_account_id is distinct from s.bank_account_id;
  return v_n;
end;
$function$
