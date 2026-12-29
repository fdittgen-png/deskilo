-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_take(p_workspace_id uuid, p_syntax text, p_xml text, p_parsed jsonb, p_compare boolean, OUT inbox_id uuid, OUT outcome text)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_hash text := encode(sha256(convert_to(p_xml, 'UTF8')), 'hex');
  v_linked public.einvoice_inbox;
  v_agrees boolean := true;
begin
  if not public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery') then
    raise exception 'e-invoicing is switched off in this space' using errcode = 'DKI14', detail = 'feature_off';
  end if;
  if p_parsed is null or jsonb_typeof(p_parsed) <> 'object' then
    raise exception 'the parsed invoice is missing' using errcode = 'DKI16', detail = 'nothing_read';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('einvoice-inbox:' || p_workspace_id::text, 0));
  select i.id into inbox_id from public.einvoice_inbox i where i.workspace_id = p_workspace_id and i.document_hash = v_hash;
  if inbox_id is not null then
    outcome := 'known';
    return;
  end if;
  if (p_parsed ->> 'gross_cents')::bigint is distinct from
     (p_parsed ->> 'net_cents')::bigint + (p_parsed ->> 'tax_cents')::bigint then
    outcome := 'totals_differ';
    return;
  end if;
  select e.* into v_linked from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, null) e
   where e.source_xml is null and public.einvoice_inbox_same_content(e, p_parsed)
     and not public.einvoice_inbox_differs(e, nullif(p_parsed ->> 'due_date', '')::date, p_xml, null, null, false) && '{due_date,lines}'
     and public.supplier_record_has_tax_number(p_workspace_id, e.supplier_id, p_parsed ->> 'supplier_vat_id')
   order by e.id limit 1;
  if v_linked.id is not null then
    -- a decision taken at this moment is waited for
    select i.* into v_linked from public.einvoice_inbox i where i.id = v_linked.id for update;
    v_agrees := public.einvoice_file_agrees_on_account(p_xml, v_linked.pay_to);
    if v_linked.status = 'rejected' or v_linked.status = 'matched' and not v_agrees then v_linked := null; end if;
  end if;
  if p_compare then
    outcome := public.einvoice_aside_reason(p_workspace_id, p_parsed);
    -- the same number alone makes no copy: what differs in anything waits for a person
    if outcome = 'already_here' and not public.einvoice_file_is_copy(p_workspace_id, p_xml, p_parsed) then outcome := null; end if;
    -- here already as the linked business's own delivery: this file is its original
    if outcome is not null and not (outcome = 'already_here' and v_linked.id is not null) then return; end if;
  end if;
  outcome := 'stored';
  if v_linked.id is not null then
    -- a matched entry gains its original and nothing else
    update public.einvoice_inbox set syntax = p_syntax, source_xml = p_xml, document_hash = v_hash,
           check_reasons = case when status = 'received' and not v_agrees
                                then array_append(check_reasons, 'pay_to') else check_reasons end
     where id = v_linked.id;
    inbox_id := v_linked.id;
    return;
  end if;
  insert into public.einvoice_inbox
    (workspace_id, syntax, document_hash, source_xml, document_type, invoice_number, issue_date, due_date, currency,
     supplier_name, supplier_vat_id, supplier_endpoint, net_cents, tax_cents, gross_cents, same_number_as, check_reasons)
  values
    (p_workspace_id, p_syntax, v_hash, p_xml, coalesce(nullif(p_parsed ->> 'document_type', ''), '380'),
     p_parsed ->> 'number', (p_parsed ->> 'issue_date')::date, nullif(p_parsed ->> 'due_date', '')::date,
     p_parsed ->> 'currency', p_parsed ->> 'supplier_name', coalesce(p_parsed ->> 'supplier_vat_id', ''),
     coalesce(p_parsed ->> 'supplier_endpoint', ''), (p_parsed ->> 'net_cents')::bigint,
     (p_parsed ->> 'tax_cents')::bigint, (p_parsed ->> 'gross_cents')::bigint,
     public.einvoice_same_number_as(p_workspace_id, p_parsed, null, nullif(p_parsed ->> 'due_date', '')::date, p_xml, null, null),
     array_remove(array[
       case when exists (select 1 from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, null)) then 'same_number' end,
       case when not v_agrees then 'pay_to' end], null))
  returning id into inbox_id;
  perform public.supplier_link_source('einvoice_inbox', inbox_id);
end;
$function$
