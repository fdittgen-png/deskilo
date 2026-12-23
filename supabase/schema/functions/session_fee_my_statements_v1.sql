-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_my_statements_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionFreelanceFees') then
    perform public.refuse('DKN01', null, 'reading fees is not allowed');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', t.id, 'period_start', t.period_start, 'period_end', t.period_end, 'currency', t.currency,
             'confirmed_at', t.confirmed_at, 'total_minor', own.total, 'lines', own.lines) order by t.period_start desc, t.id)
      from public.session_fee_statements t
      join lateral (
        select sum(l.fee_minor)::bigint as total,
               jsonb_agg(public.session_fee_line_json(l) order by l.kind = 'session' desc, l.starts_at, l.created_datetime, l.id) as lines
          from public.session_fee_lines l
          join public.session_practitioners p on p.id = l.practitioner_id
         where l.statement_id = t.id and coalesce(l.member_id, p.member_id) = v_me
        having count(*) > 0) own on true
     where t.workspace_id = p_workspace_id and t.state = 'confirmed'), '[]'::jsonb);
end;
$function$
