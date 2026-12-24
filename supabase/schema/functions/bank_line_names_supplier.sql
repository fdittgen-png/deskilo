-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_names_supplier(l bank_statement_lines, p_supplier_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.suppliers su
     where su.id = p_supplier_id and su.workspace_id = l.workspace_id
       and (exists (select 1 from public.supplier_bank_revisions br
                     where br.supplier_id = su.id and br.revision = su.bank_revision
                       and br.iban <> '' and br.iban = l.counterparty_iban)
            or (btrim(coalesce(l.counterparty_name, '')) <> ''
                and public.template_search_fold(btrim(l.counterparty_name)) = public.template_search_fold(btrim(su.name)))));
$function$
