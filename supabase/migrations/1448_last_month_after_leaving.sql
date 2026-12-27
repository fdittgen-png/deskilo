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
--   * An invoice after an erased membership uses the details the business kept, never the person's profile; so do the address and the
--     language of a letter about it, and the name beside a payment.
--   * The bills of a month name who left and still owes it beside the members.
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
           lateral (select date_trunc('month', p_day)::date as first, (date_trunc('month', p_day) + make_interval(months => 1))::date as next) t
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
     and d.disposed_at >= p_day - make_interval(days => 1)
$function$;
revoke execute on function public.members_left_since(uuid, date) from public, anon, authenticated;
comment on function public.members_left_since(uuid, date) is 'Who left a business since a day, by a recorded leaving or an erasure';

-- ── 2. the terms of the last month stay what they were ───────────────────────────────────────────────────────────────
-- Whether a member is paused on a day. For somebody who left, the day of leaving is a day they were there: the leaving itself, and
-- a wish to come back asked on that day, do not hide the pause they left from.
-- restates 0766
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
revoke execute on function public.member_paused_on(uuid, date, text) from public, anon, authenticated;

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
-- restates 0766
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
revoke execute on function public.member_billable_in(uuid, text, text) from public, anon, authenticated;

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

-- The run stays silent about a month that is invoiced already, that has no lines, or that is not owed, and about nothing else.
select pg_temp.patch('public.billing_invoice_try(uuid,uuid,text,text,boolean)',
  'or not public.member_billable_in(p_member_id, p_period, p_kind) then',
  'or not public.billing_month_owed(p_member_id, p_period, p_kind) then');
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
      select m.id, m.status from public.members_left_since(p_workspace_id, (v_first - make_interval(months => 1))::date) l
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
revoke execute on function public.billing_refusals_leave_with_member() from public, anon, authenticated;
comment on function public.billing_refusals_leave_with_member() is
  'Drops what was not issued for the months after a person''s last day; what they still owe stays in the list';

-- The bills of a month also name who left and still owes it, with the last day and the part that may be invoiced: a list of the
-- members of today does not hold them. An app of the last release reads "members" and passes over the rest.
-- restates 1324: 30 of 86 lines change
create or replace function public.preview_invoices_v1(p_workspace_id uuid, p_period text, p_member_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_tz text;
  v_first date;
  v_id uuid;
  v_gone jsonb;
  v_lines jsonb;
  v_total int;
  v_bill jsonb;
  v_out jsonb := '[]'::jsonb;
  v_left jsonb := '[]'::jsonb;
begin
  -- the rights preview_invoice asks for the bill of somebody else
  if not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'not allowed to preview the charges of others');
  end if;
  if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be a month YYYY-MM');
  end if;
  if cardinality(p_member_ids) > 100 then
    perform public.refuse('DKG11', '{"field": "member_ids", "reason": "too_many"}'::jsonb, 'at most 100 people in one call');
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_first := to_date(p_period || '-01', 'YYYY-MM-DD');

  -- Only whoever may have something in the month is computed. A bill is made of the fee, the entries of the account and
  -- what the bookings cost: without an entry, a booking, terms frozen by an invoice, a fee agreed with the person and a
  -- band with a fee at their share, it is empty. The window of the bookings is a day wider on each side than the month
  -- in any time zone, and an agreed fee counts whatever its first day: in doubt the bill is computed.
  for v_id, v_gone in
    select m.id, null::jsonb
      from public.members m
     where m.workspace_id = p_workspace_id
       and m.id = any(p_member_ids)
       -- of who left only a month that may still be invoiced
       and (m.status in ('active', 'paused') or public.member_billable_in(m.id, p_period, 'usage'))
       and (exists (select 1 from public.ledger_entries le where le.member_id = m.id and le.period = p_period)
         or exists (select 1 from public.reservations r
                     where r.member_id = m.id
                       and r.starts_at >= v_first - make_interval(days => 1)
                       and r.starts_at < v_first + make_interval(months => 1, days => 1))
         or exists (select 1 from public.member_period_terms t where t.member_id = m.id and t.period = p_period)
         -- nobody owes a fee for a month before they joined
         or ((p_period < to_char(m.joined_at at time zone v_tz, 'YYYY-MM')) is not true
             and (exists (select 1 from public.price_negotiations n
                           where n.member_id = m.id and n.status = 'active' and n.fee_cents is not null)
               or exists (select 1
                            from public.member_pct_in(m.id, v_first, coalesce(m.subscription_pct, 100)) as share(pct)
                            join public.fee_bands b on b.workspace_id = p_workspace_id
                                                   and b.from_pct < share.pct and share.pct <= b.to_pct
                           where b.fee_cents > 0))))
    union all
    -- who left since the month began and may be invoiced for it, whether asked for or not
    select m.id, jsonb_build_object(
             'name', public.billing_customer_name(m.id),
             'until', (select max(d.day) from public.member_status_days(m.id) d
                        where d.to_status = 'exited' and d.from_status in ('active', 'paused')),
             'kind', case when public.member_billable_in(m.id, p_period, 'subscription') then 'full' else 'usage' end)
      from public.members_left_since(p_workspace_id, v_first) l
      join public.members m on m.id = l
     where m.workspace_id = p_workspace_id and m.status not in ('active', 'paused') and not m.is_kiosk
       and public.member_billable_in(m.id, p_period, 'usage')
     order by 1
  loop
    v_bill := null;
    begin
      v_lines := public.invoice_lines_for(v_id, p_period);
      if jsonb_array_length(v_lines) > 0 then
        select coalesce(sum((l ->> 'amount_cents')::int), 0) into v_total from jsonb_array_elements(v_lines) l;
        v_bill := jsonb_build_object('member_id', v_id, 'lines', v_lines, 'total_cents', v_total);
      end if;
    -- others leaves out a call stopped by the time limit (57014): that one ends the whole call
    exception when others then
      raise warning 'preview_invoices_v1: the bill of % for % could not be computed (%)', v_id, p_period, sqlstate;
      v_bill := jsonb_build_object('member_id', v_id, 'failed', true);
    end;
    if v_gone is null then
      v_out := v_out || coalesce(v_bill, '[]'::jsonb);
    else
      v_left := v_left || coalesce(v_bill || v_gone, '[]'::jsonb);
    end if;
  end loop;
  return jsonb_build_object('members', v_out, 'left', v_left);
end;
$function$;
revoke execute on function public.preview_invoices_v1(uuid, text, uuid[]) from public, anon;
grant execute on function public.preview_invoices_v1(uuid, text, uuid[]) to authenticated;

-- ── 5. who the invoice is for ────────────────────────────────────────────────────────────────────────────────────────
-- Whether a business may no longer read the profile of somebody it has a record of: they erased their membership here and did not
-- come back. Their profile may still be filled, because they are a member of another business; it is not this one's to read.
create function public.member_profile_closed(p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $function$
  select exists (select 1 from public.members m
                  where m.id = p_member_id and m.status not in ('active', 'paused') and public.member_erased(m.id))
$function$;
revoke execute on function public.member_profile_closed(uuid) from public, anon, authenticated;
comment on function public.member_profile_closed(uuid) is
  'Whether somebody erased their membership here and did not come back: the business reads only the billing record it kept';

-- The buyer of an invoice: the billing record the business kept, else the profile, else the profile the business wrote itself. After
-- an erased membership only the first of the three is read; without it the invoice is refused for the details that are missing.
do $buyer$
declare
  v_function regprocedure;
begin
  foreach v_function in array array[
    'public.create_invoice(uuid,uuid,text,uuid,boolean,text,boolean,text,text,text)',
    'public.standalone_invoice_buyer(uuid,uuid)']::regprocedure[] loop
    perform pg_temp.patch(v_function, 'from public.profiles p where p.id = v_subject.user_id)',
      'from public.profiles p where p.id = v_subject.user_id and not public.member_profile_closed(v_subject.id))');
    perform pg_temp.patch(v_function, 'where mi.member_id = v_subject.id)',
      'where mi.member_id = v_subject.id and not public.member_profile_closed(v_subject.id))');
  end loop;
end $buyer$;
-- the name in the list of what was not issued follows the same rule, else it is the member number
select pg_temp.patch('public.billing_customer_name(uuid)', 'where p.id = m.user_id)',
  'where p.id = m.user_id and not public.member_profile_closed(m.id))');
select pg_temp.patch('public.billing_customer_name(uuid)', 'where mi.member_id = m.id)',
  'where mi.member_id = m.id and not public.member_profile_closed(m.id))');
-- where a letter about an invoice goes, and in which language: an invoice, a reminder and the state of both read this address
-- restates 1446
create or replace function public.invoice_customer_address(p_invoice_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  with typed as (
    select a.email
      from public.invoices i
      left join lateral (
        select e.email
          from (values (1, public.member_record_kept(i.member_id)), (2, i.member_id)) r(n, id)
          join public.members m on m.id = r.id
          left join public.billing_parties b on b.member_id = m.id and b.workspace_id = i.workspace_id
          left join public.profiles p on p.id = m.user_id and not public.member_profile_closed(m.id)
          left join public.managed_identities mi on mi.member_id = m.id and mi.workspace_id = i.workspace_id and not public.member_profile_closed(m.id)
          cross join lateral (select coalesce(nullif(btrim(b.email), ''),
                    case when m.user_id is not null then nullif(btrim(p.email), '')
                         else nullif(btrim(mi.identity ->> 'email'), '') end) as email) e
         where e.email is not null
         order by r.n limit 1) a on true
     where i.id = p_invoice_id
  ), judged as (
    select t.email, t.email ~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$'
                    and t.email !~ '[\r\n]' as fits
      from typed t
  )
  select jsonb_build_object('address', case when j.fits then j.email end,
                            'problem', case when not j.fits then j.email end)
    from judged j
$function$;
revoke execute on function public.invoice_customer_address(uuid) from public, anon, authenticated;
select pg_temp.patch('public.invoice_document_language(uuid,uuid,text,text,date)', 'on p.id = m.user_id',
  'on p.id = m.user_id and not public.member_profile_closed(m.id)');
-- the name beside a payment
select pg_temp.patch('public.bank_statement_candidates(uuid,boolean,boolean)', 'where pr.id = m.user_id)',
  'where pr.id = m.user_id and not public.member_profile_closed(m.id))');
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'where pr.id = m.user_id)',
  'where pr.id = m.user_id and not public.member_profile_closed(m.id))');
select pg_temp.patch('public.move_payment_credit_v1(uuid,uuid,text,uuid)', 'where p.id = v_to.user_id)',
  'where p.id = v_to.user_id and not public.member_profile_closed(v_to.id))');
do $lines$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
  v_old constant text := 'pr.id = m.user_id';
begin
  -- the payer of a customer's payment and of a declared one, the payee of a bill and of a refund
  if length(v_def) - length(replace(v_def, v_old, '')) <> 4 * length(v_old) then
    raise exception 'the four names of bank_statement_lines_v1 are not found' using errcode = 'XX000';
  end if;
  execute replace(v_def, v_old, v_old || ' and not public.member_profile_closed(m.id)');
end $lines$;
-- the region of the buyer
select pg_temp.patch('public.member_einvoice_address(uuid)', 'coalesce(nullif(case',
  'coalesce(nullif(case when public.member_profile_closed(m.id) then null');

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1448);
