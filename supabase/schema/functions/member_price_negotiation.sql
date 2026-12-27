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
  v_now public.price_negotiations;
  v_next public.price_negotiations;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKN01'; end if;
  if not public.may_view_member_negotiations(p_member_id) then
    raise exception 'not allowed to see this member''s deal' using errcode = 'DKN01';
  end if;
  select * into v_me from public.members
    where workspace_id = v_member.workspace_id and user_id = auth.uid() and status = 'active';
  if v_me.id is not null and v_me.id <> v_member.id then
    insert into public.data_access_log
      (workspace_id, actor_member_id, subject_member_id, category)
    values (v_member.workspace_id, v_me.id, v_member.id, 'negotiations');
  end if;
  v_now := public.member_deal_in(p_member_id, public.workspace_today(v_member.workspace_id));
  -- the first deal to begin that holds in its own first month: one that a later decision replaced never begins
  select n.* into v_next from public.price_negotiations n
   where n.member_id = p_member_id and n.status in ('active', 'superseded')
     and n.valid_from > date_trunc('month', public.workspace_today(v_member.workspace_id))::date
     and (public.member_deal_in(p_member_id, (n.valid_from + make_interval(months => 1, days => -1))::date)).id = n.id
   order by n.valid_from limit 1;
  if v_now.id is null then
    v_now := v_next;
    v_next := null;
  end if;
  return jsonb_build_object(
    'default', public.default_tariff_of(p_member_id),
    'active', (select to_jsonb(n) || jsonb_build_object('status', 'active') from public.price_negotiations n
                where n.id = v_now.id),
    'next', case when v_next.id is not null then to_jsonb(v_next) end,
    'pending', (select to_jsonb(n) from public.price_negotiations n
                 where n.member_id = p_member_id and n.status = 'pending'));
end;
$function$
