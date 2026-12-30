-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_mirror_to_twin()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_twin public.workspaces;
  v_status text;
begin
  if new.user_id is null or pg_trigger_depth() > 1 then return new; end if;
  select * into v_ws from public.workspaces where id = new.workspace_id;
  if v_ws.pair_id is null then return new; end if;
  select * into v_twin from public.workspaces
   where pair_id = v_ws.pair_id and id <> v_ws.id order by id limit 1;
  if v_twin.id is null then return new; end if;
  if not exists (
    select 1 from public.members a
      join public.members b on b.user_id = a.user_id
     where a.workspace_id = v_ws.id and a.is_owner and a.status = 'active'
       and b.workspace_id = v_twin.id and b.is_owner and b.status = 'active') then
    return new;
  end if;
  if not exists (select 1 from public.members where workspace_id = v_twin.id and user_id = new.user_id) then
    if tg_op = 'UPDATE' and new.status not in ('active', 'paused') then return new; end if;
    v_status := new.status;
    if v_twin.environment = 'prod' and new.status = 'active' and not new.is_owner
       and not public.role_holds(v_twin.id,
             case when new.co_owner = 'active' then 'co_owner' when new.is_admin then 'admin' else 'member' end,
             'accessProd') then
      v_status := 'paused';
    end if;
    insert into public.members (workspace_id, user_id, is_admin, is_owner, co_owner, status, subscription_pct)
    values (v_twin.id, new.user_id, new.is_admin, false, new.co_owner, v_status, new.subscription_pct);
  elsif tg_op = 'UPDATE' then
    if v_ws.environment = 'prod' and new.status in ('active', 'paused') then
      update public.members
         set is_admin = new.is_admin, co_owner = new.co_owner
       where workspace_id = v_twin.id and user_id = new.user_id and not is_owner
         and (is_admin, co_owner) is distinct from (new.is_admin, new.co_owner);
    end if;
    if new.status = 'exited' then
      update public.members set status = 'exited'
       where workspace_id = v_twin.id and user_id = new.user_id and not is_owner and status <> 'exited';
    end if;
  end if;
  return new;
end;
$function$
