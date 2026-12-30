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
       and i.document_type not in ('381', '396', '261')
       and (i.status = 'matched' or i.status = 'received' and exists (
             select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
               left join public.events e on e.id = d.approved_event_id
              where s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id and d.state = 'approved'
                and not coalesce(s.linked_after_draft, coalesce(s.happened_at, s.created_datetime) > coalesce(d.decided_at, e.decided_at, d.legacy_decided_at), true)))
     order by i.issue_date desc, i.id
  loop
    exit when v_bill.issue_date < v_day;
    continue when coalesce(public.einvoice_entry_accounts(v_bill), '{}') = '{}';
    v_day := v_bill.issue_date;
    if 'pay_to' = any (p_entry.check_reasons) or not coalesce(v_accounts <@ public.einvoice_entry_accounts(v_bill), false) then
      return 'changed';
    end if;
  end loop;
  return case when v_day is null then 'first' else 'same' end;
end;
$function$
