-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.asset_candidate_lines_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.asset_actor(p_workspace_id, false);
  return jsonb_build_object('lines', coalesce((
    select jsonb_agg(x.j order by x.sort_at desc, x.line_no)
      from (select jsonb_build_object(
                     'purchase_id', d.id, 'line_no', l.line_no, 'description', l.description,
                     'gross_cents', l.gross_cents, 'currency', d.currency,
                     'recoverable_tax_cents', l.recoverable_tax_cents,
                     'supplier_name', (select s.name from public.suppliers s
                                        where s.workspace_id = d.workspace_id and s.id = d.supplier_id),
                     'original_reference', d.original_reference, 'original_date', d.original_date) as j,
                   coalesce(d.original_date::timestamptz, coalesce(d.happened_at, d.created_datetime)) as sort_at,
                   l.line_no
              from public.purchase_lines l
              join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
             where l.workspace_id = p_workspace_id and l.recognition_kind = 'asset'
               and d.state not in ('rejected', 'cancelled')
               and not exists (select 1 from public.workspace_assets a
                                where a.purchase_line_id = l.id and a.workspace_id = l.workspace_id)
             order by sort_at desc, l.line_no
             limit 100) x), '[]'::jsonb));
end;
$function$
