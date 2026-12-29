-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_differs(p_entry einvoice_inbox, p_due_date date, p_xml text, p_lines jsonb, p_pay_to jsonb, p_whole boolean)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select array_remove(array[
      case when p_entry.due_date <> p_due_date or p_whole and p_entry.due_date is distinct from p_due_date then 'due_date' end,
      case when public.einvoice_lines_differ(o.lines, n.lines) or p_whole and (o.lines is null) <> (n.lines is null) then 'lines' end,
      case when o.accounts <> n.accounts and (p_whole or o.accounts <> '{}' and n.accounts <> '{}') then 'pay_to' end], null)
    from (select public.einvoice_lines_compared(p_entry.source_xml, p_entry.lines) as lines, public.einvoice_entry_accounts(p_entry) as accounts) o
   cross join (select public.einvoice_lines_compared(p_xml, p_lines) as lines,
                      case when p_xml is null then public.einvoice_pay_to_accounts(p_pay_to) else public.einvoice_file_accounts(p_xml) end as accounts) n;
$function$
