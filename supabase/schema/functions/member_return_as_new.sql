-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_return_as_new(p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_defaults jsonb;
begin
  select m.workspace_id into v_ws from public.members m where m.id = p_member and m.status = 'exited';
  if v_ws is null then return; end if;
  select coalesce(w.billing_rules->'new_member_defaults', '{}'::jsonb)
    into v_defaults from public.workspaces w where w.id = v_ws;
  -- the guard lets this row, and only this row, out of 'exited'
  perform set_config('deskilo.member_return', p_member::text, true);
  -- in one statement: pending, the business's terms for a new member, and
  -- every other right and term back to the column's default
  execute format('update public.members set status = %L, subscription_pct = $2, overage_policy = $3%s where id = $1',
    'pending',
    (select coalesce(string_agg(format(', %I = default', c), ''), '')
       from jsonb_array_elements_text(public.house_member_return_columns()->'reset') c
      where c not in ('status', 'subscription_pct', 'overage_policy')))
    using p_member, coalesce((v_defaults->>'subscription_pct')::int, 100),
          coalesce(v_defaults->>'overage_policy', 'blocked');
  perform set_config('deskilo.member_return', '', true);
  delete from public.workspace_role_members where member_id = p_member;
end;
$function$
