-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delegate_instance_role(p_email text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_target auth.users;
  v_existing public.instance_delegates;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'instance roles are managed in the Deskilo app'; end if;
  if not exists (select 1 from public.platform_admins where user_id = auth.uid()) then
    raise exception 'only the instance owner delegates';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('instance_delegates', 1829));
  select * into v_target from auth.users where lower(email) = v_email and deleted_at is null;
  if v_target.id is null then
    return jsonb_build_object('status', 'refused', 'reason', 'no_account');
  end if;
  if v_target.email_confirmed_at is null or coalesce(v_target.is_anonymous, false)
     or coalesce(v_target.banned_until > now(), false) then
    return jsonb_build_object('status', 'refused', 'reason', 'unconfirmed');
  end if;
  if v_target.id = auth.uid() or exists (select 1 from public.platform_admins where user_id = v_target.id) then
    return jsonb_build_object('status', 'refused', 'reason', 'already_owner');
  end if;
  select * into v_existing from public.instance_delegates where user_id = v_target.id;
  if v_existing.user_id is not null and v_existing.status = 'active' then
    return jsonb_build_object('status', 'unchanged');
  end if;
  insert into public.instance_delegates (user_id, status, granted_by, granted_at, withdrawn_at)
  values (v_target.id, 'active', auth.uid(), now(), null)
  on conflict (user_id) do update
    set status = 'active', granted_by = auth.uid(), granted_at = now(), withdrawn_at = null;
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id)
  values (public.installation_id(), 'instance_delegate_granted', 'owner:' || auth.uid(), v_target.id);
  return jsonb_build_object('status', 'delegated');
end;
$function$
