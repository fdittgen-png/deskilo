-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customer_becomes_member_v1(p_workspace uuid, p_subject uuid, p_expected_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_member public.members;
  v_party public.billing_parties;
  v_identity jsonb;
begin
  perform public.billing_manage_guard(p_workspace);
  if not public.has_permission(p_workspace, 'manageMembers') then
    raise exception 'a customer becomes a member by whoever manages the members too' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace, 'managedProfiles');
  v_done := public.command_request_begin(p_workspace, p_request_id, 'billing_customer_becomes_member',
    md5(jsonb_build_array(p_subject, p_expected_revision)::text));
  if v_done is not null then return v_done; end if;
  -- the member's row first, as billing_party_save_v1 takes them, so the two never wait for each other
  select * into v_member from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace and m.status = 'customer'
   for update;
  select * into v_party from public.billing_parties b
   where b.member_id = v_member.id and b.workspace_id = p_workspace
   for update;
  if v_party.member_id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if v_party.revision is distinct from p_expected_revision then
    raise exception 'the billing identity changed since it was read' using errcode = 'DKU05', detail = v_party.revision::text;
  end if;
  if v_party.archived_at is not null then
    raise exception 'an archived customer is brought back before they become a member' using errcode = 'DKU17';
  end if;
  if v_member.one_time then
    raise exception 'a customer met once is kept before they become a member' using errcode = 'DKU18';
  end if;
  v_identity := public.managed_identity_clean(public.billing_party_buyer(p_workspace, v_member.id));
  if public.managed_identity_name(v_identity) = '' then
    raise exception 'a managed profile needs a name' using errcode = 'DKN02', detail = 'name';
  end if;
  perform set_config('deskilo.customer_handover', 'on', true);
  update public.members
     set status = 'active', managed_by = auth.uid(), managed_access = '{}'::jsonb,
         managed_identity = public.managed_identity_public(v_identity),
         managed_name = public.managed_identity_name(v_identity),
         subscription_pct = 0, overage_policy = public.new_member_overage(p_workspace, 0)
   where id = v_member.id;
  perform set_config('deskilo.customer_handover', '', true);
  insert into public.managed_identities (member_id, workspace_id, identity)
  values (v_member.id, p_workspace, v_identity)
  on conflict (member_id) do update set identity = excluded.identity;
  insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category)
  select p_workspace, me.id, v_member.id, 'profile' from public.members me
   where me.workspace_id = p_workspace and me.user_id = auth.uid();
  return public.command_request_end(p_workspace, p_request_id,
    jsonb_build_object('subject_id', v_member.id, 'revision', v_party.revision));
end;
$function$
