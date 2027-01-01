-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_businesses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return jsonb_build_object('items', coalesce((
    select jsonb_agg(jsonb_build_object(
        -- test_side as my_business_capacities_v1 says it: a business to try things in, with a real one beside it or alone
        'id', w.id, 'network_id', w.network_id, 'name', w.name, 'pair_id', w.pair_id, 'test_side', w.environment = 'dev',
        'country', w.country_code, 'currency', upper(w.currency_code), 'timezone', w.timezone, 'house_id', w.organisation_id,
        'kind', (select v.value #>> '{}' from public.setting_values v
                  where v.workspace_id = w.id and v.key = 'business.kind' and v.scope = 'workspace' and v.valid_to is null),
        -- its icon: letters and colour for everybody here, and when its picture changed for whoever may load it, a member. Its
        -- pattern where it has its own look switched on, as on its own pages
        'look', jsonb_strip_nulls(jsonb_build_object('symbol_text', w.branding -> 'symbol_text', 'symbol_color', w.branding -> 'symbol_color',
            'seed_color', w.branding -> 'seed_color',
            'emblem', case when m.status in ('active', 'paused') then (select o.updated_at from storage.objects o
                       where o.bucket_id = 'floor-plans' and o.name = w.id::text || '/brand/emblem.png') end,
            'pattern', case when public.feature_effective(w.id, 'workspaceBranding') then w.branding -> 'pattern' end)),
        'member', m.id, 'status', m.status, 'role', case when m.is_owner then 'owner' when m.is_admin then 'admin' else 'member' end,
        -- what Me may offer this person at this business
        'doors', case when m.status = 'active' then (select coalesce(jsonb_agg(d.door order by d.n), '[]'::jsonb) from (values
            (1, 'attention', public.feature_effective(w.id, 'decisionSurface')),
            (2, 'absences', public.feature_effective(w.id, 'memberAbsences')),
            (3, 'own_rooms', public.feature_effective(w.id, 'sessionRoomReservations') and public.has_permission(w.id, 'reserveRooms')),
            (4, 'own_fees', public.feature_effective(w.id, 'sessions') and public.feature_effective(w.id, 'sessionFreelanceFees') and exists (
                  select 1 from public.session_fee_statements t join public.session_fee_lines l on l.statement_id = t.id
                   where t.workspace_id = w.id and t.state = 'confirmed' and l.member_id = m.id)),
            (5, 'export', public.feature_effective(w.id, 'memberDataExport')),
            (6, 'task_recorder', public.feature_effective(w.id, 'taskRecorder')),
            (7, 'holdings', public.feature_effective(w.id, 'sessions') and public.feature_effective(w.id, 'sessionPasses')),
            -- the figures of the business: as business_receivables_summary_v1, supplier_balances_v1 and member_reimbursements_summary_v1 ask
            (8, 'business_money', (public.has_permission(w.id, 'viewFinances') and public.feature_effective(w.id, 'invoicing'))
                  or ((public.has_permission(w.id, 'viewFinances') or public.has_permission(w.id, 'managePurchases')) and public.feature_effective(w.id, 'purchases'))))
            d(n, door, is_open) where d.is_open) else '[]'::jsonb end,
        -- how many of its people a message does not reach, for who manages them
        'without_account', case when m.status = 'active' and public.has_permission(w.id, 'manageMembers') then (select count(*) from public.members x
            where x.workspace_id = w.id and x.user_id is null and x.status = 'active' and not x.is_kiosk and not x.one_time) else 0 end)
        order by lower(w.name), w.environment = 'dev', w.id)
      from public.members m join public.workspaces w on w.id = m.workspace_id
     -- a business the person left, or that refused them, is theirs no longer. A row that still stands there names it itself
     where m.user_id = auth.uid() and not m.is_kiosk and m.status in ('active', 'paused', 'pending')), '[]'::jsonb),
    -- whoever answers for this installation gets two more doors in Me
    'operator', exists (select 1 from public.platform_admins a where a.user_id = auth.uid())
             or exists (select 1 from public.instance_delegates d where d.user_id = auth.uid() and d.status = 'active'));
end;
$function$
