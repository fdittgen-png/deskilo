-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_account_to_pay(p_entry einvoice_inbox)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_accounts text[] := public.einvoice_entry_accounts(p_entry);
  v_bill public.einvoice_inbox;
  v_day date;
begin
  if v_accounts = '{}' then return 'none'; end if;
  for v_bill in
    select i.* from public.einvoice_inbox i
     where i.workspace_id = p_entry.workspace_id and i.supplier_id = p_entry.supplier_id and i.id <> p_entry.id
       and i.document_type not in ('381', '396', '261') and i.status <> 'rejected'
       and (i.status = 'matched' or exists (
             select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
              where s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id and d.state = 'approved'))
     order by i.issue_date desc, i.id
  loop
    exit when v_bill.issue_date < v_day;
    continue when coalesce(public.einvoice_entry_accounts(v_bill), '{}') = '{}';
    v_day := v_bill.issue_date;
    if 'pay_to' = any (p_entry.check_reasons) or not coalesce(case
         when p_entry.source_xml is null and v_bill.source_xml is not null
           then public.einvoice_file_agrees_on_account(v_bill.source_xml, p_entry.pay_to)
         when p_entry.source_xml is not null and v_bill.source_xml is null
           then public.einvoice_file_agrees_on_account(p_entry.source_xml, v_bill.pay_to)
         else v_accounts <@ public.einvoice_entry_accounts(v_bill) end, false) then
      return 'changed';
    end if;
  end loop;
  return case when v_day is null then 'first' else 'same' end;
end;
$function$
