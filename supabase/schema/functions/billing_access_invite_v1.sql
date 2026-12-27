-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_access_invite_v1(p_workspace uuid, p_subject uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old public.billing_access_grants;
  v_new public.billing_access_grants;
begin
  perform public.billing_manage_guard(p_workspace);
  if p_request_id is null then
    raise exception 'an invitation names its request id' using errcode = '22023';
  end if;
  select g.* into v_old from public.billing_access_grants g
   where g.workspace_id = p_workspace and g.request_id = p_request_id;
  if v_old.id is not null then
    if v_old.financial_subject_id <> p_subject then
      raise exception 'this request id was used for another invitation' using errcode = 'DKH05';
    end if;
    return jsonb_build_object('grant_id', v_old.id, 'code', v_old.code, 'expires_at', v_old.expires_at,
                              'replayed', true);
  end if;
  -- A customer who is no member: a member already reads and pays their documents through their membership, which whoever
  -- left does no more.
  if not exists (select 1 from public.members m
                  where m.id = p_subject and m.workspace_id = p_workspace 
                    and (m.status = 'customer' or public.former_member_is_customer(m))) then
    raise exception 'an access invitation is for a billing customer of this business' using errcode = 'DKH02';
  end if;
  insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id)
  values (p_workspace, p_subject, p_request_id, auth.uid())
  returning * into v_new;
  return jsonb_build_object('grant_id', v_new.id, 'code', v_new.code, 'expires_at', v_new.expires_at,
                            'replayed', false);
end
$function$
