-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statements_v1(p_workspace_id uuid, p_day date DEFAULT NULL::date, p_supplier_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.session_fee_actor(p_workspace_id);
  if p_day is null and p_supplier_id is null then
    perform public.refuse('DKO18', '{"reason": "period_missing"}'::jsonb, 'the statements are read by period or by supplier');
  end if;
  return jsonb_build_object(
    'statements', coalesce((
      select jsonb_agg(public.session_fee_statement_json(t) order by t.period_start desc, s.name, t.id)
        from public.session_fee_statements t join public.suppliers s on s.id = t.supplier_id
       where t.workspace_id = p_workspace_id and (p_day is null or (t.period_start <= p_day and p_day < t.period_end))
         and (p_supplier_id is null or t.supplier_id = p_supplier_id)), '[]'::jsonb),
    'suppliers', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'status', s.status, 'teachers', (
               select jsonb_agg(distinct p.display_name) from public.session_practitioner_engagement_suppliers l
                 join public.session_practitioner_engagements e on e.id = l.engagement_id
                 join public.session_practitioners p on p.id = e.practitioner_id where l.supplier_id = s.id)) order by s.name, s.id)
        from public.suppliers s
       where s.workspace_id = p_workspace_id
         and exists (select 1 from public.session_practitioner_engagement_suppliers l where l.supplier_id = s.id)), '[]'::jsonb));
end;
$function$
