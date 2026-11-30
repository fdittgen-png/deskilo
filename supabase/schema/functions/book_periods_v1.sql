-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_periods_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.book_actor(p_workspace_id, false);
  if not (public.is_owner_of(p_workspace_id) or public.has_permission(p_workspace_id, 'viewFinances')
          or public.has_permission(p_workspace_id, 'exportData')) then
    raise exception 'you may not read the periods';
  end if;
  return jsonb_build_object(
    'periods', coalesce((select jsonb_agg(public.book_period_json(p) order by p.period_from desc, p.closed_at desc)
                           from public.book_periods p where p.workspace_id = p_workspace_id), '[]'::jsonb),
    'exports', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'format_id', x.format_id,
                           'period_from', x.period_from, 'period_to', x.period_to, 'sha256', x.sha256,
                           'byte_count', x.byte_count, 'row_count', x.row_count, 'document_count', x.document_count,
                           'closed_period', x.closed_period, 'exported_at', x.exported_at)
                           order by x.exported_at desc)
                           from (select * from public.book_exports e where e.workspace_id = p_workspace_id
                                  order by e.exported_at desc limit 100) x), '[]'::jsonb));
end;
$function$
