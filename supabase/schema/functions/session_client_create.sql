-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_client_create(p_workspace_id uuid, p_client jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_identity jsonb;
  v_id uuid;
begin
  v_identity := public.managed_identity_clean(jsonb_strip_nulls(jsonb_build_object(
    'first_name', p_client ->> 'first_name', 'last_name', p_client ->> 'last_name')));
  if public.managed_identity_name(v_identity) = '' then
    perform public.refuse('DKO08', '{"reason": "client_name"}'::jsonb, 'a new client needs a name');
  end if;
  insert into public.members
    (workspace_id, user_id, is_admin, status, managed_identity, managed_by, managed_access, managed_name, origin,
     subscription_pct, overage_policy, customer_capacity)
  values (p_workspace_id, null, false, 'active', public.managed_identity_public(v_identity), auth.uid(), '{}'::jsonb,
          public.managed_identity_name(v_identity), 'guest', 0, 'blocked', 'consumer')
  returning id into v_id;
  update public.members set member_number = public.next_document_number(p_workspace_id, 'member')
   where id = v_id and member_number = '';
  insert into public.managed_identities (member_id, workspace_id, identity) values (v_id, p_workspace_id, v_identity);
  insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category)
  values (p_workspace_id, public.session_caller_member(p_workspace_id), v_id, 'profile');
  return v_id;
end;
$function$
