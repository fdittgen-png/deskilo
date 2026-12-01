-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_price_negotiation(p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_me public.members;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member'; end if;
  if not public.may_view_member_negotiations(p_member_id) then
    raise exception 'not allowed to see this member''s deal';
  end if;
  select * into v_me from public.members
    where workspace_id = v_member.workspace_id and user_id = auth.uid() and status = 'active';
  if v_me.id is not null and v_me.id <> v_member.id then
    insert into public.data_access_log
      (workspace_id, actor_member_id, subject_member_id, category)
    values (v_member.workspace_id, v_me.id, v_member.id, 'negotiations');
  end if;
  return jsonb_build_object(
    'default', public.default_tariff_of(p_member_id),
    'active', (select to_jsonb(n) from public.price_negotiations n
                where n.member_id = p_member_id and n.status = 'active'),
    'pending', (select to_jsonb(n) from public.price_negotiations n
                 where n.member_id = p_member_id and n.status = 'pending'));
end;
$function$
