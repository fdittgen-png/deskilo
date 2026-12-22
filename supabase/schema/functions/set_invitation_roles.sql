-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_invitation_roles(p_workspace_id uuid, p_code text, p_role_keys text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invitations;
  v_me uuid;
  v_key text;
  v_role public.workspace_roles;
  v_keys text[] := coalesce(p_role_keys, '{}'::text[]);
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  -- Who asks comes first: an active member of the business. The sentence is the one below, so the answer does not say
  -- whether the invitation exists.
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me is null then
    raise exception 'only the person who created an invitation sets its roles' using errcode = 'DKN01';
  end if;
  select * into v_inv from public.invitations
   where workspace_id = p_workspace_id and code = upper(btrim(p_code));
  if v_inv.id is null or v_inv.created_by is distinct from auth.uid() then
    raise exception 'only the person who created an invitation sets its roles';
  end if;
  if v_inv.redeemed_at is not null then
    raise exception 'that invitation was already used';
  end if;
  if v_inv.is_admin or v_inv.member_id is not null then
    raise exception 'this invitation carries no roles';
  end if;
  foreach v_key in array v_keys loop
    select * into v_role from public.workspace_roles r
     where r.workspace_id = p_workspace_id and r.key = v_key;
    if v_role.id is null then
      raise exception 'unknown role %', v_key;
    end if;
    if not public.member_may_give_role(v_me, v_role) then
      raise exception 'the role % is not yours to give', v_key;
    end if;
  end loop;
  update public.invitations
     set role_keys = (select coalesce(array_agg(distinct k order by k), '{}'::text[])
                        from unnest(v_keys) k)
   where id = v_inv.id;
end $function$
