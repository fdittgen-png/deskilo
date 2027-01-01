-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_transfers_v1(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.accounting_connector_member(p_workspace_id, 'read');
  if p_to < p_from then raise exception 'the period ends before it starts' using errcode = 'DKA03'; end if;
  return jsonb_build_object(
    'files', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'format_id', e.format_id, 'period_from', e.period_from, 'period_to', e.period_to,
        'sha256', e.sha256, 'byte_count', e.byte_count, 'row_count', e.row_count,
        'document_count', e.document_count, 'closed_period', e.closed_period,
        'exported_at', e.exported_at, 'exported_by_member_id', e.exported_by_member_id,
        'deliveries', coalesce((select jsonb_agg(public.accounting_delivery_json(d)
                                                 order by d.event_date, public.document_number_key(d.document_number) collate "C", d.document_number, d.document_kind)
                                  from public.accounting_deliveries d where d.book_export_id = e.id), '[]'::jsonb))
        order by e.exported_at desc)
      from public.book_exports e
     where e.workspace_id = p_workspace_id and e.period_from <= p_to and e.period_to >= p_from), '[]'::jsonb),
    'deliveries', coalesce((select jsonb_agg(public.accounting_delivery_json(d)
                                             order by d.event_date desc, public.document_number_key(d.document_number) collate "C", d.document_number)
      from public.accounting_deliveries d
     where d.workspace_id = p_workspace_id and d.connection_id is not null
       and d.event_date between p_from and p_to), '[]'::jsonb));
end;
$function$
