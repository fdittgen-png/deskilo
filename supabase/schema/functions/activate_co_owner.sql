-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.activate_co_owner(p_member_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_subject public.members;
begin
  select * into v_subject from public.members where id = p_member_id;
  if v_subject.id is null then raise exception 'unknown member'; end if;
  if not public.is_owner_of(v_subject.workspace_id) then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  if v_subject.co_owner = 'none' then
    raise exception 'not a co-owner';
  end if;
  if v_subject.status <> 'active' then
    raise exception 'not an active member';
  end if;
  if not public.user_has_email((select user_id from public.members where id = p_member_id)) then
    raise exception 'an owner must have an e-mail address';
  end if;
  update public.members
    set is_owner = true, is_admin = true, co_owner = 'none'
    where id = p_member_id;
end;
$function$
