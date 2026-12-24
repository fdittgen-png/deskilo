-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_document_make(t session_fee_statements)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_names text;
  v_bill jsonb;
begin
  if not exists (select 1 from public.suppliers s where s.id = t.supplier_id and s.status = 'active') then
    perform public.refuse('DKO18', '{"reason": "supplier_archived"}'::jsonb, 'this supplier is archived');
  end if;
  select string_agg(distinct p.display_name, ', ' order by p.display_name) into v_names
    from public.session_fee_lines l join public.session_practitioners p on p.id = l.practitioner_id where l.statement_id = t.id;
  v_bill := public.save_purchase_draft_v1(t.workspace_id, gen_random_uuid(), 0, jsonb_build_object(
    'kind', 'bill', 'supplier_id', t.supplier_id, 'currency', t.currency, 'payer_kind', 'unpaid',
    -- booked on the day it is recorded: the period it is about may be closed by then
    'original_date', public.workspace_today(t.workspace_id), 'received_on', public.workspace_today(t.workspace_id), 'service_from', t.period_start, 'service_to', t.period_end - 1,
    'lines', jsonb_build_array(jsonb_build_object('description', left(concat_ws(' · ', v_names, to_char(t.period_start, 'YYYY-MM')), 500),
                                                  'gross_cents', public.session_fee_total(t.id), 'recognition_kind', 'operating'))));
  perform public.submit_purchase_v1(t.workspace_id, (v_bill ->> 'purchase_id')::uuid, (v_bill ->> 'revision')::int, gen_random_uuid());
  return (v_bill ->> 'purchase_id')::uuid;
end;
$function$
