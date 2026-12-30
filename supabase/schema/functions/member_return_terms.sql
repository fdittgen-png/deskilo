-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_return_terms(p_member uuid, p_as_admin boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_share int;
begin
  select m.workspace_id into v_ws from public.members m where m.id = p_member and m.status = 'pending' for update;
  if v_ws is null then return; end if;
  v_share := public.new_member_share(v_ws);
  -- in one statement: the business's terms for a new member, and every other right and term back to the column's default
  execute format('update public.members set subscription_pct = $2, overage_policy = $3%s where id = $1',
    (select coalesce(string_agg(format(', %I = default', c), ''), '')
       from jsonb_array_elements_text(public.house_member_return_columns()->'reset') c
      where c not in ('status', 'subscription_pct', 'overage_policy')))
    using p_member, v_share, public.new_member_overage(v_ws, v_share);
  delete from public.workspace_role_members where member_id = p_member;
  if p_as_admin then
    update public.members set is_admin = true where id = p_member;
  end if;
end;
$function$
