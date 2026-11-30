-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.withdraw_instance_delegation(p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'instance roles are managed in the Deskilo app'; end if;
  if not exists (select 1 from public.platform_admins where user_id = auth.uid()) then
    raise exception 'only the instance owner withdraws a delegation';
  end if;
  update public.instance_delegates set status = 'withdrawn', withdrawn_at = now()
   where user_id = p_user and status = 'active';
  get diagnostics v_count = row_count;
  if v_count > 0 then
    insert into public.database_authority_audit (installation_id, action, actor, target_user_id)
    values (public.installation_id(), 'instance_delegate_withdrawn', 'owner:' || auth.uid(), p_user);
  end if;
  return jsonb_build_object('status', case when v_count > 0 then 'withdrawn' else 'unchanged' end);
end;
$function$
