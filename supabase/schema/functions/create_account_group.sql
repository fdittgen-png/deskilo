-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_account_group(p_title text, p_users uuid[], p_expected_account uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_user uuid;
  v_users uuid[];
begin
  perform public.mcp_require_native();
  if auth.uid() is null or p_expected_account is distinct from auth.uid() then
    raise exception 'account changed';
  end if;
  if p_title is null or char_length(btrim(p_title)) not between 1 and 60 then
    raise exception 'invalid group name';
  end if;
  select coalesce(array_agg(distinct u), '{}') into v_users
    from unnest(coalesce(p_users, '{}')) x(u) where u is not null and u <> auth.uid();
  if cardinality(v_users) < 1 or cardinality(v_users) > 49 then
    raise exception 'a group needs between 2 and 50 people';
  end if;
  foreach v_user in array v_users loop
    if not public.account_field_visible_to(v_user, 'reachability', auth.uid()) then
      raise exception 'recipient unavailable';
    end if;
  end loop;
  if (select count(*) from public.account_groups
       where created_by = auth.uid() and created_at > now() - interval '1 hour') >= (public.setting_value(null, 'messaging.group_creation_per_hour') #>> '{}')::int then
    raise exception 'group limit reached';
  end if;
  insert into public.account_groups (title, created_by) values (btrim(p_title), auth.uid())
    returning id into v_id;
  insert into public.account_group_members (group_id, user_id, is_admin, added_by)
    values (v_id, auth.uid(), true, auth.uid());
  insert into public.account_group_members (group_id, user_id, added_by)
    select v_id, u, auth.uid() from unnest(v_users) x(u);
  return v_id;
end;
$function$
