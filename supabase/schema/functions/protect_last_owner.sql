-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.protect_last_owner()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  remaining int;
  v_successor uuid;
begin
  if old.is_owner and old.status = 'active'
     and (tg_op = 'DELETE' or (not new.is_owner or new.status <> 'active')) then
    select count(*) into remaining from public.members
    where workspace_id = old.workspace_id and is_owner and status = 'active' and id <> old.id;
    if remaining = 0 then
      -- Promote the best co-owner: active first, then passive; oldest
      -- appointment order is not tracked, so id keeps it deterministic.
      select id into v_successor from public.members
        where workspace_id = old.workspace_id and status = 'active'
          and id <> old.id and co_owner <> 'none'
        order by (co_owner = 'active') desc, id
        limit 1;
      if v_successor is null then
        raise exception 'cannot remove the last owner of a workspace';
      end if;
      update public.members
        set is_owner = true, is_admin = true, co_owner = 'none'
        where id = v_successor;
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$
