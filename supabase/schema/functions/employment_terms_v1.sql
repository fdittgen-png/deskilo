-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_terms_v1(p_workspace_id uuid, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active');
  v_account boolean;
  v_terms boolean;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'employees') then
    perform public.employment_closed();
  end if;
  v_account := v_me is not distinct from p_member_id or public.has_permission(p_workspace_id, 'managePay');
  v_terms := v_account or public.has_permission(p_workspace_id, 'viewPay');
  if p_member_id is null then
    if not v_terms then
      perform public.employment_closed();
    end if;
    return jsonb_build_object('today', public.workspace_today(p_workspace_id), 'items', coalesce((
      select jsonb_agg(public.employment_answer(p_workspace_id, x.member_id, true, false, false) order by x.member_id)
        from (select t.member_id from public.employment_terms t where t.workspace_id = p_workspace_id
              union select b.member_id from public.employee_bank_revisions b where b.workspace_id = p_workspace_id) x), '[]'::jsonb));
  end if;
  -- the owner's side sees the switch (member_employment_status) also where its role holds neither right
  if not (v_terms or public.is_owner_of(p_workspace_id))
     or not exists (select 1 from public.members m
                     where m.workspace_id = p_workspace_id and m.id = p_member_id and m.status <> 'customer') then
    perform public.employment_closed();
  end if;
  return jsonb_build_object('today', public.workspace_today(p_workspace_id), 'items', jsonb_build_array(
    public.employment_answer(p_workspace_id, p_member_id, v_terms, v_account, true)));
end;
$function$
