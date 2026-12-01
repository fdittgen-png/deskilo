-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_responsibles()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_owner boolean;
  v_delegate boolean;
  v_claimable boolean;
  v_owners jsonb;
  v_delegates jsonb;
begin
  if v_me is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'the instance owner is shown in the Deskilo app'; end if;
  v_owner := exists (select 1 from public.platform_admins where user_id = v_me);
  v_delegate := exists (select 1 from public.instance_delegates where user_id = v_me and status = 'active');
  v_claimable := not exists (select 1 from public.platform_admins)
    and exists (select 1 from auth.users u
                  join public.instance_owner_claims c on c.email = lower(u.email)
                 where u.id = v_me and u.email_confirmed_at is not null);

  select coalesce(jsonb_agg(jsonb_build_object(
           'name', coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), split_part(u.email, '@', 1)),
           'email', u.email)
         order by pa.added_at), '[]'::jsonb)
    into v_owners
    from public.platform_admins pa
    join auth.users u on u.id = pa.user_id
    left join public.profiles p on p.id = pa.user_id;

  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'user_id', case when v_owner then d.user_id end,
           'name', coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), split_part(u.email, '@', 1)),
           'email', u.email,
           'since', d.granted_at))
         order by d.granted_at), '[]'::jsonb)
    into v_delegates
    from public.instance_delegates d
    join auth.users u on u.id = d.user_id
    left join public.profiles p on p.id = d.user_id
   where d.status = 'active';

  return jsonb_build_object(
    'installation_id', public.installation_id(),
    'you', case when v_owner then 'owner' when v_delegate then 'delegate' end,
    'claimable', v_claimable,
    'owners', v_owners,
    'delegates', v_delegates);
end;
$function$
