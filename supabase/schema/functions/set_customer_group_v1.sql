-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_customer_group_v1(p_workspace_id uuid, p_subject uuid, p_group_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_group public.customer_groups;
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_group_id is not null then
    perform public.require_feature(p_workspace_id, 'billingCustomers');
  end if;
  select * into v_member from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace_id and public.customer_record_kept(m)
   for update;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if p_group_id is not null then
    -- held until the end, so the group is not archived between this check and the write
    select * into v_group from public.customer_groups g
     where g.id = p_group_id and g.workspace_id = p_workspace_id
     for share;
    if v_group.id is null then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
    if v_group.archived_at is not null and v_member.customer_group_id is distinct from v_group.id then
      raise exception 'an archived customer group is given to no customer' using errcode = 'DKU13';
    end if;
  end if;
  update public.members set customer_group_id = p_group_id
   where id = v_member.id and customer_group_id is distinct from p_group_id;
  return jsonb_build_object('subject_id', v_member.id,
                            'group', case when v_group.id is not null then public.customer_group_json(v_group) end);
end;
$function$
