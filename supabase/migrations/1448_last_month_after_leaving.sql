-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature changes; an app of the last release is answered as before, and an invoice it was refused is now issued)
--
-- The last month of somebody who left is invoiced, once.
--   * member_there_in_month says whether somebody was a member on at least one day of a month, from the recorded changes of their
--     status and the day an erasure was recorded, in the calendar of the business. Where no day was kept the answer is no.
--   * An invoice of a month is written for somebody who left when they were there in it, by hand, by the run and as a replacement.
--     For somebody active or paused nothing changes. Fee and terms are those of the first day of the month, for the whole month.
--   * A month that began after the last day has no fee any more in the statement of somebody who left.
--   * The run takes in who left since the first day of the last month, for the months it still owes.
--   * What the run cannot issue is kept with its reason, also when the member's own state is the reason, and it stays in the list
--     when the person leaves, until the month is issued or over.

-- ── 1. was somebody there ────────────────────────────────────────────────────────────────────────────────────────────
-- Finds who left a business since a day without reading everybody who ever left.
create index member_term_changes_left on public.member_term_changes (workspace_id, due_on)
  where kind = 'status' and state = 'applied' and to_status = 'exited';
create index client_record_disposals_erased on public.client_record_disposals (workspace_id, disposed_at)
  where record_id is null and cause = 'membership_erasure';

-- The changes of a person's status that took effect, each with its day in the calendar of the business. An erasure writes none:
-- the day it was recorded stands for it, unless the person was out already. A record joined with another was out before it was
-- joined, so an erasure that reaches it says nothing about when that was.
create function public.member_status_days(p_member_id uuid)
returns table (day date, from_status text, to_status text, at timestamptz, seq bigint)
language sql stable security definer set search_path = public as $function$
  select c.due_on, c.from_status, c.to_status, c.released_at, c.seq
    from public.member_term_changes c
   where c.member_id = p_member_id and c.kind = 'status' and c.state = 'applied'
  union all
  select public.business_day(d.workspace_id, d.disposed_at), 'active', 'exited', d.disposed_at, 0
    from public.client_record_disposals d
    join public.members m on m.id = d.member_id and m.joined_into is null
   where d.member_id = p_member_id and d.record_id is null and d.cause = 'membership_erasure'
     and coalesce((select c.to_status from public.member_term_changes c
                    where c.member_id = d.member_id and c.kind = 'status' and c.state = 'applied'
                      and c.created_datetime <= d.disposed_at
                    order by c.created_datetime desc, c.seq desc limit 1), 'active') in ('active', 'paused')
$function$;
revoke execute on function public.member_status_days(uuid) from public, anon, authenticated;
comment on function public.member_status_days(uuid) is
  'The changes of a person''s status that took effect, with their days; the day of an erasure stands for the leaving it does not record';

-- Whether somebody was a member, active or paused, on at least one day of the month p_day lies in: a change in the month says so
-- itself, otherwise the state they were in when it began. The day of leaving is the last day they were there.
create function public.member_there_in_month(p_member_id uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $function$
  select coalesce((
    select public.business_day(m.workspace_id, m.joined_at) < t.next
       and (exists (select 1 from public.member_status_days(m.id) d
                     where d.day >= t.first and d.day < t.next
                       and (d.from_status in ('active', 'paused') or d.to_status in ('active', 'paused')))
            or coalesce((select d.to_status from public.member_status_days(m.id) d
                          where d.day < t.first order by d.day desc, d.at desc, d.seq desc limit 1),
                        (select d.from_status from public.member_status_days(m.id) d
                          where d.day >= t.first order by d.day, d.at, d.seq limit 1),
                        m.status) in ('active', 'paused'))
      from public.members m,
           lateral (select date_trunc('month', p_day)::date as first, (date_trunc('month', p_day) + interval '1 month')::date as next) t
     where m.id = p_member_id), false)
$function$;
revoke execute on function public.member_there_in_month(uuid, date) from public, anon, authenticated;
comment on function public.member_there_in_month(uuid, date) is
  'Whether somebody was a member on at least one day of a month, from the recorded changes; no where no day of leaving was kept';

-- Whether a month began after somebody had left and before they came back. No where the day of leaving is not known: such a month
-- is stated as it always was.
create function public.member_gone_in_month(p_member_id uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $function$
  select exists (select 1 from public.member_status_days(p_member_id) d
                  where d.to_status = 'exited' and d.from_status in ('active', 'paused')
                    and d.day < date_trunc('month', p_day)::date)
     and not public.member_there_in_month(p_member_id, p_day)
$function$;
revoke execute on function public.member_gone_in_month(uuid, date) from public, anon, authenticated;
comment on function public.member_gone_in_month(uuid, date) is
  'Whether a month began after somebody''s last day, by a leaving whose day is known';

-- Who left a business since a day, whatever they are now.
create function public.members_left_since(p_workspace_id uuid, p_day date)
returns setof uuid language sql stable security definer set search_path = public as $function$
  select c.member_id from public.member_term_changes c
   where c.workspace_id = p_workspace_id and c.kind = 'status' and c.state = 'applied' and c.to_status = 'exited'
     and c.from_status in ('active', 'paused') and c.due_on >= p_day
  union
  -- a day wider than the calendar of any business: whether they were there in a month is asked for each
  select d.member_id from public.client_record_disposals d
   where d.workspace_id = p_workspace_id and d.record_id is null and d.cause = 'membership_erasure'
     and d.disposed_at >= p_day - interval '1 day'
$function$;
revoke execute on function public.members_left_since(uuid, date) from public, anon, authenticated;
comment on function public.members_left_since(uuid, date) is 'Who left a business since a day, by a recorded leaving or an erasure';

-- ── 2. the terms of the last month stay what they were ───────────────────────────────────────────────────────────────
-- Whether a member is paused on a day. For somebody who left, the day of leaving is a day they were there: the leaving itself, and
-- a wish to come back asked on that day, do not hide the pause they left from.
create or replace function public.member_paused_on(p_member_id uuid, p_day date, p_current text)
returns boolean language sql stable security definer set search_path = public as $function$
  select coalesce(
    (select c.to_status from public.member_term_changes c
      where c.member_id = p_member_id and c.kind = 'status'
        and c.state in ('applied', 'scheduled') and c.due_on <= p_day
        and not (p_current not in ('active', 'paused') and c.due_on = p_day and c.to_status in ('exited', 'pending'))
      order by c.due_on desc, c.released_at desc, c.seq desc limit 1),
    case when p_day < date_trunc('month', public.workspace_today(
                (select m.workspace_id from public.members m where m.id = p_member_id)))::date
         then 'active' end,
    (select c.from_status from public.member_term_changes c
      where c.member_id = p_member_id and c.kind = 'status' and c.state = 'applied'
        and c.due_on > p_day
      order by c.due_on, c.released_at, c.seq limit 1),
    p_current) = 'paused'
$function$;

create or replace function pg_temp.patch(p_function regprocedure, p_old text, p_new text)
returns void language plpgsql as $fn$
declare
  v_def text := pg_get_functiondef(p_function);
begin
  if (length(v_def) - length(replace(v_def, p_old, ''))) <> length(p_old) then
    raise exception 'anchor not found once in %', p_function using errcode = 'XX000';
  end if;
  execute replace(v_def, p_old, p_new);
end;
$fn$;

-- A change that was due on the day somebody leaves is in force already for every reader, though the job of that day has not come
-- by: it is applied with the leaving, not cancelled, so the month keeps the share and the pause it had.
select pg_temp.patch('public.members_term_history()',
  '  if new.status = ''exited'' and old.status is distinct from ''exited'' then',
  '  if new.status = ''exited'' and old.status is distinct from ''exited'' then
    -- what is due by today is in force already and stays so for the months until now
    update public.member_term_changes
       set state = ''applied'', applied_on = v_today,
           from_pct = case when kind = ''share'' then coalesce(old.subscription_pct, 100) end,
           from_status = case when kind = ''status'' then old.status end
     where member_id = new.id and state = ''scheduled'' and due_on <= v_today;');

-- ── 3. who is invoiced ───────────────────────────────────────────────────────────────────────────────────────────────
-- Whether the invoice of a month may be written for somebody: active or paused as ever; for somebody who left, or left and asks to
-- come back, a month they were there in, with the fee unless they were paused on its first day.
create or replace function public.member_billable_in(p_member_id uuid, p_period text, p_kind text)
returns boolean language plpgsql stable security definer set search_path = public as $function$
declare
  v_m public.members;
  v_first date;
begin
  select * into v_m from public.members where id = p_member_id;
  if v_m.status in ('exited', 'pending') then
    if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then return false; end if;
    v_first := to_date(p_period || '-01', 'YYYY-MM-DD');
    return public.member_there_in_month(p_member_id, v_first)
           and (p_kind = 'usage' or not public.member_paused_on(p_member_id, v_first, v_m.status));
  end if;
  if v_m.id is null or v_m.status not in ('active', 'paused') then return false; end if;
  if p_kind = 'usage' then return true; end if;
  if p_period is null or p_period !~ '^[0-9]{4}-[0-9]{2}$' then return v_m.status = 'active'; end if;
  return not public.member_paused_on(p_member_id, to_date(p_period || '-01', 'YYYY-MM-DD'), v_m.status);
end;
$function$;

-- The fee of a month that began after the last day.
select pg_temp.patch('public.member_statement(uuid,text)',
  'elsif public.member_paused_on(v_member.id, v_month_first, v_member.status) then',
  'elsif public.member_paused_on(v_member.id, v_month_first, v_member.status)
        -- nobody owes a fee for a month that began after they left
        or (v_member.status not in (''active'', ''paused'') and public.member_gone_in_month(v_member.id, v_month_first)) then');

-- The first invoice of a new business is looked for among its members of today.
select pg_temp.patch('public.setup_goal_fee_missing(uuid)',
  'where m.workspace_id = p_workspace_id and not m.is_owner and not m.is_kiosk',
  'where m.workspace_id = p_workspace_id and m.status in (''active'', ''paused'') and not m.is_owner and not m.is_kiosk');

-- ── 4. the run, and what it could not issue ──────────────────────────────────────────────────────────────────────────
-- Whether the run owes somebody a month, apart from the lines it has: all but who was not there in it, and the fee of who was
-- paused on its first day. Wider than member_billable_in on purpose: a month that is owed and may not be written is a refusal to
-- keep, whatever the reason, never a silence.
create function public.billing_month_owed(p_member_id uuid, p_period text, p_kind text)
returns boolean language sql stable security definer set search_path = public as $function$
  select public.member_billable_in(p_member_id, p_period, p_kind)
      or coalesce((select public.member_there_in_month(m.id, t.first)
                          and (p_kind = 'usage' or not public.member_paused_on(m.id, t.first, m.status))
                     from public.members m, lateral (select to_date(p_period || '-01', 'YYYY-MM-DD') as first) t
                    where m.id = p_member_id), false)
$function$;
revoke execute on function public.billing_month_owed(uuid, text, text) from public, anon, authenticated;
comment on function public.billing_month_owed(uuid, text, text) is
  'Whether the run owes somebody the invoice of a month: they were there in it and, for the fee, not paused on its first day';

-- Issues one month of one person for the run; what cannot be issued although there is something to invoice is kept with its reason.
create or replace function public.billing_invoice_try(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text, p_allow_zero boolean)
returns boolean language plpgsql security definer set search_path = public as $function$
declare
  v_state text;
  v_detail text;
begin
  -- nothing to say: invoiced already, not there in the month, or paused when it began
  if public.billing_month_done(p_member_id, p_period, p_kind)
     or not public.billing_month_owed(p_member_id, p_period, p_kind) then
    return false;
  end if;
  if not p_allow_zero and jsonb_array_length(public.invoice_lines_for(p_member_id, p_period, p_kind)) = 0 then
    delete from public.billing_refusals r
     where r.workspace_id = p_workspace_id and r.kind = p_kind and r.subject_id = p_member_id and r.period = p_period;
    return false;
  end if;
  perform public.create_invoice(p_workspace_id, p_member_id, p_period, null, false, p_kind, p_allow_zero);
  return true;
exception when others then
  if public.billing_run_collided(sqlstate) then raise; end if;
  get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
  perform public.billing_refusal_keep(p_workspace_id, p_member_id, p_kind, p_member_id, p_period, v_state, v_detail);
  return false;
end;
$function$;

select pg_temp.patch('public.billing_refusal_open(public.billing_refusals)',
  'public.member_billable_in(p_refusal.member_id, p_refusal.period, ''subscription'')',
  'public.billing_month_owed(p_refusal.member_id, p_refusal.period, ''subscription'')');
select pg_temp.patch('public.billing_refusal_open(public.billing_refusals)',
  'public.member_billable_in(p_refusal.member_id, p_refusal.period, ''usage'')',
  'public.billing_month_owed(p_refusal.member_id, p_refusal.period, ''usage'')');

select pg_temp.patch('public.billing_business_run(uuid)',
  '       where m.workspace_id = p_workspace_id and m.status in (''active'', ''paused'') and not m.is_kiosk',
  '       where m.workspace_id = p_workspace_id and m.status in (''active'', ''paused'') and not m.is_kiosk
      union all
      -- who left since the last month began; the months they were not there in are left out one by one below
      select m.id, m.status from public.members_left_since(p_workspace_id, (v_first - interval ''1 month'')::date) l
        join public.members m on m.id = l
       where m.workspace_id = p_workspace_id and m.status not in (''active'', ''paused'') and not m.is_kiosk');
select pg_temp.patch('public.billing_business_run(uuid)', '       order by m.id' || chr(10), '       order by id' || chr(10));

-- What was not issued for a month that begins after today goes with the person who leaves; a month they were there in is still
-- owed, and stays in the list until it is issued or the run finds it over.
create or replace function public.billing_refusals_leave_with_member()
returns trigger language plpgsql security definer set search_path = public as $function$
begin
  delete from public.billing_refusals r
   where r.member_id = new.id and r.kind in ('subscription', 'usage')
     and r.period > to_char(public.workspace_today(new.workspace_id), 'YYYY-MM');
  return new;
end;
$function$;
comment on function public.billing_refusals_leave_with_member() is
  'Drops what was not issued for the months after a person''s last day; what they still owe stays in the list';

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1448);
