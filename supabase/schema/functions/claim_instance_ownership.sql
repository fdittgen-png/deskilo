-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.claim_instance_ownership()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_email text;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'instance roles are managed in the Deskilo app'; end if;
  perform pg_advisory_xact_lock(hashtextextended('instance_ownership', 1829));
  if exists (select 1 from public.platform_admins) then
    return jsonb_build_object('status', 'refused', 'reason', 'owner_exists');
  end if;
  select lower(u.email) into v_email from auth.users u
   where u.id = auth.uid() and u.email_confirmed_at is not null;
  if v_email is null or not exists (select 1 from public.instance_owner_claims where email = v_email) then
    return jsonb_build_object('status', 'refused', 'reason', 'no_claim');
  end if;
  insert into public.platform_admins (user_id) values (auth.uid());
  delete from public.instance_owner_claims where email = v_email;
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id)
  values (public.installation_id(), 'instance_ownership_claimed', 'claim:' || auth.uid(), auth.uid());
  return jsonb_build_object('status', 'claimed');
end;
$function$
