-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_balance_v1(p_workspace_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := public.workspace_today(p_workspace_id);
begin
  -- a person of the business today: active, paused or pending
  if not exists (select 1 from public.members m where m.id = p_member_id and m.workspace_id = p_workspace_id
                   and m.status in ('active', 'paused', 'pending')) then
    perform public.refuse('DKO03', '{"reason": "member_unknown"}'::jsonb, 'no such person in this business');
  end if;
  if not exists (select 1 from public.members m where m.id = p_member_id and m.user_id = auth.uid()
                   and m.status in ('active', 'paused', 'pending'))
     and not public.has_permission(p_workspace_id, 'viewFinances')
     and not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKO03', '{"reason": "not_allowed"}'::jsonb, 'not allowed to read what this person holds');
  end if;
  return jsonb_build_object(
    'left', coalesce((select jsonb_object_agg(t.unit, t.n) from (
        select e.unit, sum(e.sessions_left)::int n from public.session_entitlements e
         where e.workspace_id = p_workspace_id and e.member_id = p_member_id and e.state = 'active'
           and e.sessions_left is not null and e.valid_from <= v_today
           and (e.valid_until is null or e.valid_until >= v_today)
         group by e.unit) t), '{}'::jsonb),
    'memberships', coalesce((select jsonb_agg(jsonb_build_object('product_id', e.product_id, 'name', e.product ->> 'name',
                                  'unit', e.unit, 'share_pct', p.share_pct, 'valid_until', e.valid_until) order by e.valid_from)
        from public.session_entitlements e join public.session_entitlement_products p on p.id = e.product_id
       where e.workspace_id = p_workspace_id and e.member_id = p_member_id and e.state = 'active'
         and p.kind = 'membership' and e.valid_from <= v_today and (e.valid_until is null or e.valid_until >= v_today)),
      '[]'::jsonb));
end
$function$
