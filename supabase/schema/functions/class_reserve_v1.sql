-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_reserve_v1(p_workspace uuid, p_id uuid, p_cancel uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  subject uuid;
  guest uuid;
  s public.sessions;
  b public.session_bookings;
begin
  perform pg_advisory_xact_lock(hashtextextended('class:'||p_workspace::text||actor::text,0));
  select id into subject from public.members where workspace_id=p_workspace and user_id=actor and status='active' for share;
  -- the guest record of this account, also once a purchase made it a billing customer
  select m.id into guest from public.members m where m.id=public.class_guest_of(p_workspace,actor) for share;
  if p_cancel is not null then
    select * into strict b from public.session_bookings where workspace_id=p_workspace and session_id=p_id and id=p_cancel
      and member_id in (subject,guest) and state in ('booked','cancelled');
    if b.member_id=subject and not public.session_may_act_for(p_workspace,subject) then raise exception 'denied' using errcode='DKN01'; end if;
    if not exists(select from public.sessions where id=p_id and state='scheduled' and starts_at>public.business_now(p_workspace) and public.feature_effective(p_workspace,'sessions'))
      then raise exception 'closed' using errcode='DKO08'; end if;
    perform public.session_cancel_core(p_workspace,gen_random_uuid(),b.id);
    return 'cancelled';
  end if;
  if subject is not null and not public.session_may_act_for(p_workspace,subject) then raise exception 'denied' using errcode='DKN01'; end if;
  if not exists(select from public.sessions a where a.workspace_id=p_workspace and a.id=p_id and public.class_visible_v1(a))
    then raise exception 'unavailable' using errcode='DKN01'; end if;
  if subject is null and guest is null then
    insert into public.members(workspace_id,user_id,status,origin,subscription_pct,overage_policy,managed_name)
      values(p_workspace,null,'exited','guest',0,'blocked','Guest '||left(gen_random_uuid()::text,8)) returning id into guest;
    insert into public.class_guest_keys values(p_workspace,actor,guest)
      on conflict (workspace_id, account_id) do update set member_id = excluded.member_id;
  end if;
  subject := coalesce(subject,guest);
  perform pg_advisory_xact_lock(hashtextextended('session_member:'||subject::text,0));
  select * into strict s from public.sessions where workspace_id=p_workspace and id=p_id for update;
  if not public.class_visible_v1(s) then raise exception 'unavailable' using errcode='DKN01'; end if;
  if exists(select from public.session_bookings where session_id=p_id and member_id in (subject,guest) and state='booked') then return 'booked'; end if;
  b := public.session_book_core(p_workspace,p_id,subject,false);
  return b.state;
end $function$
