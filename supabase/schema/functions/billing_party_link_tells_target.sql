-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_link_tells_target()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_owner uuid;
begin
  select m.id into v_owner from public.members m
   where m.workspace_id = new.target_workspace_id and m.is_owner and m.status = 'active'
   order by m.joined_at, m.id limit 1;
  if v_owner is null then
    return new;
  end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (new.target_workspace_id, 'billing_party_link_requested', 'created', v_owner, v_owner,
          jsonb_build_object('link', new.id),
          'applied')
  on conflict ((payload ->> 'link')) where type = 'billing_party_link_requested' and not (payload ? 'ended') do nothing;
  return new;
end;
$function$
