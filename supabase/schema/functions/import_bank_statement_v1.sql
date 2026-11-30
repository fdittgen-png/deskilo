-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.import_bank_statement_v1(p_workspace_id uuid, p_statement jsonb, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key text := public.bank_account_key(p_statement ->> 'account');
  v_account uuid;
begin
  perform public.bank_import_actor(p_workspace_id, 'issueInvoices');
  select a.id into v_account from public.bank_accounts a
   where a.workspace_id = p_workspace_id and not a.archived and v_key = any (public.bank_account_keys(a));
  if v_account is null then
    raise exception 'no bank account of this business is known by %: add it under Master data, Bank accounts',
      coalesce(nullif(btrim(p_statement ->> 'account'), ''), '(no name)') using errcode = 'DKB03',
      detail = '{"reason": "bank_account"}';
  end if;
  return public.import_bank_statement_v2(p_workspace_id, v_account, p_statement, p_lines);
end;
$function$
