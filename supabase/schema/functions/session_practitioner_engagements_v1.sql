-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_engagements_v1(p_workspace_id uuid, p_practitioner_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_word_only boolean := public.mcp_is_delegated();
  v_suppliers boolean;
  v_pay boolean;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'only whoever reads the practitioners reads their engagements' using errcode = 'DKN01';
  end if;
  v_suppliers := not v_word_only and public.has_permission(p_workspace_id, 'managePurchases');
  v_pay := not v_word_only and public.has_permission(p_workspace_id, 'viewPay');
  return coalesce((
    select jsonb_agg(
             jsonb_build_object('id', e.id, 'practitioner_id', e.practitioner_id, 'kind', e.kind,
                                'valid_from', e.valid_from, 'valid_until', e.valid_until,
                                'service_ids', coalesce((select jsonb_agg(x.service_id order by x.service_id)
                                                           from public.session_practitioner_engagement_services x
                                                          where x.engagement_id = e.id), '[]'::jsonb),
                                'room_ids', coalesce((select jsonb_agg(x.room_id order by x.room_id)
                                                        from public.session_practitioner_engagement_rooms x
                                                       where x.engagement_id = e.id), '[]'::jsonb),
                                'hours', coalesce((select jsonb_agg(jsonb_build_object('weekday', x.weekday, 'starts', x.starts, 'ends', x.ends)
                                                                    order by x.weekday, x.starts, x.ends)
                                                     from public.session_practitioner_engagement_hours x
                                                    where x.engagement_id = e.id), '[]'::jsonb))
             || case when v_suppliers and l_s.supplier_id is not null then jsonb_build_object(
                  'supplier_id', l_s.supplier_id,
                  'supplier_name', (select s.name from public.suppliers s where s.workspace_id = e.workspace_id and s.id = l_s.supplier_id))
                else '{}'::jsonb end
             || case when v_pay and l_m.member_id is not null then jsonb_build_object('member_id', l_m.member_id,
                  'employment', jsonb_build_object(
                  'employed', public.employment_on(l_m.member_id, public.workspace_today(p_workspace_id))))
                else '{}'::jsonb end
             order by e.practitioner_id, e.valid_from nulls first, e.kind)
      from public.session_practitioner_engagements e
      left join public.session_practitioner_engagement_members l_m on l_m.engagement_id = e.id
      left join public.session_practitioner_engagement_suppliers l_s on l_s.engagement_id = e.id
     where e.workspace_id = p_workspace_id and (p_practitioner_id is null or e.practitioner_id = p_practitioner_id)), '[]'::jsonb);
end;
$function$
