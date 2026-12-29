-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new table, a new column and new functions; an app of the last release asks for none of them)
--
-- What a business that moves has to connect again on its new server, what the first run there will do, and the notices of a payment
-- that still reach the server it left.
--
-- Keys, codes and devices do not travel, so the new server cannot see what there was. The old one counts it when the copy is made and
-- the count travels in the manifest; the new server compares it with what it has itself, by the same function. So "connected again"
-- is never a tick somebody sets.
--
-- A payment is at its provider, not on a server. Once this server has let a business go it books nothing for it any more: it accepts the
-- notice, so that the provider stops asking, and keeps the number for the owner. The new server asks the provider for each open payment.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── 1. which connections there are ──────────────────────────────────────────────────────────────────────────────────
-- The one place that says it. Every table whose rows are made anew on the new server belongs to one line here; the test that holds the
-- decision for each table of a business compares the two.
create function public.business_connection_kinds()
returns table (place integer, kind text, group_key text, tables text[]) language sql immutable set search_path = public as $fn$
  values (1, 'payments', 'payments', array['payment_credentials']),
         (2, 'einvoices', 'einvoices', array['einvoice_credentials']),
         (3, 'tse', 'tills', array['counter_tse_connections']),
         (4, 'terminals', 'tills', array['till_terminals', 'till_terminal_codes', 'till_terminal_leases']),
         (5, 'boards', 'tills', array['kiosk_devices']),
         (6, 'badges', 'badges', array['member_badges']),
         (7, 'public_page', 'public_page', array['public_workspace_cards']),
         (8, 'accounting', 'accounting', array['accounting_connections']),
         (9, 'assistants', 'assistants', array['mcp_connection_scopes']),
         (10, 'calendars', 'assistants', array['me_calendar_feeds']),
         (11, 'partners', 'others', array['remote_business_links', 'remote_link_handshakes', 'remote_link_invitations']),
         (12, 'invitations', 'others', array['invitations', 'billing_access_grants', 'billing_party_link_codes'])
$fn$;
revoke execute on function public.business_connection_kinds() from public, anon, authenticated, service_role;
comment on function public.business_connection_kinds() is
  'The connections a business makes again on a new server, in the order they are shown, with the tables each stands in.';

-- What the live room has on this server now: a line for each kind and name with its number, nothing for what is not there. No key, no
-- address and no person: the name is the one of a provider or a program.
create function public.business_connections_here(p_rooms uuid[])
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v uuid := public.business_rest_main_room(p_rooms);
begin
  return (
    select coalesce(jsonb_agg(jsonb_build_object('kind', f.kind, 'name', f.name, 'count', f.n) order by k.place, f.name), '[]')
      from (select 'payments' as kind, c.provider as name, count(*) as n from public.payment_credentials c where c.workspace_id = v group by c.provider
            union all
            select 'einvoices', '', count(*) from public.einvoice_credentials c where c.workspace_id = v
            union all
            select 'tse', '', count(*) from public.counter_tse_connections c where c.workspace_id = v
            union all
            select 'terminals', '', count(*) from public.till_terminals t where t.workspace_id = v and t.status = 'paired'
            union all
            select 'boards', '', count(*) from public.kiosk_devices d where d.workspace_id = v and d.revoked_at is null
            union all
            select 'badges', '', count(*) from public.member_badges b where b.workspace_id = v and b.kind is distinct from 'qr' and b.revoked_at is null
            union all
            select 'public_page', '', count(*) from public.public_workspace_cards c where c.workspace_id = v
            union all
            select 'accounting', a.target_id, count(*) from public.accounting_connections a
             where a.workspace_id = v and a.status = 'connected' group by a.target_id
            union all
            select 'assistants', '', count(*) from public.mcp_connection_scopes s where s.workspace_id = v and s.revoked_at is null
            union all
            select 'calendars', '', count(*) from public.me_calendar_feeds f
             where exists (select 1 from public.members m where m.workspace_id = v and m.user_id = f.user_id and m.status <> 'exited')
            union all
            select 'partners', '', count(*) from public.remote_business_links l
             where l.workspace_id = v and l.state in ('active', 'paused_us', 'paused_them')
            union all
            select 'invitations', '', (select count(*) from public.invitations i where i.workspace_id = v and i.redeemed_at is null and i.expires_at > now())
                                    + (select count(*) from public.billing_access_grants g where g.workspace_id = v and g.revoked_at is null)) f
      join public.business_connection_kinds() k on k.kind = f.kind
     where f.n > 0);
end
$fn$;
revoke execute on function public.business_connections_here(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_connections_here(uuid[]) is
  'What a business is connected to on this server now, as numbers: asked by the tool for the copy and by the list of the owner.';

alter table public.business_moves add column connections jsonb check (jsonb_typeof(connections) = 'array');
revoke select (connections) on public.business_moves from public, anon, authenticated;
comment on column public.business_moves.connections is
  'What the business was connected to on the server it came from, as numbers; empty when the copy did not say it.';

-- ── 2. the first run ────────────────────────────────────────────────────────────────────────────────────────────────
-- What the jobs will do for the room [p_workspace_id] when it starts now. It asks what billing_business_run, sweep_payment_reminders and
-- expense_schedule_run ask, and being stable it can write nothing. The courses with a subscription are not in the number.
create function public.business_first_run(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  w public.workspaces;
  v_run public.billing_runs;
  v_today date := public.workspace_today(p_workspace_id);
  v_first date := date_trunc('month', v_today)::date;
  v_advance integer;
  v_looked date;
  v_due text[];
  v_subscriptions boolean;
  v_usage boolean;
  v_zero boolean;
  r record;
  v_invoices integer := 0;
  v_reminders integer := 0;
  v_entries integer := 0;
begin
  select * into w from public.workspaces x where x.id = p_workspace_id;
  select * into v_run from public.billing_runs x where x.workspace_id = p_workspace_id;
  v_advance := public.billing_advance_days(coalesce(w.billing_rules, '{}'));
  v_looked := coalesce(v_run.looked_through, (w.created_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date);
  v_due := array(select public.billing_periods_due(v_today, v_advance, v_looked)
                 union select public.billing_periods_due(v_today, least(v_advance, v_run.advance_days), v_looked));
  v_subscriptions := public.feature_effective_in(w.feature_flags, 'invoicing') and public.feature_effective_in(w.feature_flags, 'subscriptionInvoices')
                     and coalesce((w.billing_rules ->> 'subscription_auto')::boolean, true) and public.invoice_issuing_enabled(p_workspace_id, 'subscription');
  v_usage := public.feature_effective_in(w.feature_flags, 'invoicing') and public.feature_effective_in(w.feature_flags, 'usageInvoices')
             and coalesce((w.billing_rules ->> 'usage_auto')::boolean, true) and public.invoice_issuing_enabled(p_workspace_id, 'usage')
             and v_first > coalesce(v_run.started_on, v_looked);
  v_zero := coalesce((w.billing_rules ->> 'usage_when_zero')::boolean, false);
  for r in
    with people as (
      select m.id, m.status from public.members m where m.workspace_id = p_workspace_id and m.status in ('active', 'paused') and not m.is_kiosk
      union all
      select m.id, m.status from public.members_left_since(p_workspace_id, (v_first - make_interval(months => 1))::date) l
        join public.members m on m.id = l where m.workspace_id = p_workspace_id and m.status not in ('active', 'paused') and not m.is_kiosk)
    select p.id, d.period, 'subscription' as kind, false as zero
      from people p cross join lateral (
        select x as period from unnest(v_due) x where x > to_char(v_first, 'YYYY-MM') or public.billing_member_there_on(p.id, v_first)
        union
        select f.period from public.billing_refusals f
         where f.workspace_id = p_workspace_id and f.kind = 'subscription' and f.subject_id = p.id and f.period = to_char(v_first, 'YYYY-MM')
           and public.billing_member_there_on(p.id, v_first)) d
     where v_subscriptions
    union all
    select p.id, to_char(v_first - 1, 'YYYY-MM'), 'usage', v_zero and p.status = 'active' from people p where v_usage
  loop
    if not public.billing_month_done(r.id, r.period, r.kind) and public.billing_month_owed(r.id, r.period, r.kind)
       and (r.zero or jsonb_array_length(public.invoice_lines_for(r.id, r.period, r.kind)) > 0) then
      v_invoices := v_invoices + 1;
    end if;
  end loop;
  if public.feature_effective_in(w.feature_flags, 'paymentReminders') and coalesce((w.dunning_rules ->> 'automatic')::boolean, false) then
    select count(*) into v_reminders from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null and i.total_cents > 0 and i.settled_by_invoice_id is null
       and coalesce((public.invoice_dunning_state_core(i.id, now()) ->> 'automatic_allowed')::boolean, false);
  end if;
  if public.feature_effective_in(w.feature_flags, 'scheduledExpenses') then
    for r in
      select s.*, coalesce(s.anchor_on, s.starts_on) as anchor,
             public.expense_schedule_index(coalesce(s.anchor_on, s.starts_on), s.unit, s.every, s.next_due) as k
        from public.expense_schedules s where s.workspace_id = p_workspace_id and s.status = 'active' and s.next_due <= v_today
    loop
      for i in 0 .. v_today - r.next_due loop
        exit when public.expense_schedule_due(r.anchor, r.unit, r.every, r.k + i) > least(v_today, coalesce(r.ends_on, v_today))
               or r.occurrences_done + i >= r.repeat_count;
        v_entries := v_entries + 1;
      end loop;
    end loop;
  end if;
  return jsonb_build_object('invoices', v_invoices, 'reminders', v_reminders, 'entries', v_entries);
end
$fn$;
revoke execute on function public.business_first_run(uuid) from public, anon, authenticated, service_role;
comment on function public.business_first_run(uuid) is
  'How many invoices, reminders and recurring entries the jobs will make for a business when it starts now; writes nothing.';

-- ── 3. a payment that still arrives here ────────────────────────────────────────────────────────────────────────────
select pg_temp.patch('public.tables_open_at_rest()', array[
  [$a$  values ('businesses_at_rest', 'says who is at rest'),$a$,
  $a$  values ('businesses_at_rest', 'says who is at rest'),
         ('business_late_payments', 'what a provider still says of a business that has left'),$a$]]);

create table public.business_late_payments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  provider text not null check (provider ~ '^[a-z]{1,20}$'),
  number text not null check (char_length(number) between 1 and 200),
  kind text not null check (kind in ('payment', 'refund', 'chargeback', 'payout')),
  by_itself boolean not null,
  arrived_on date not null,
  unique (workspace_id, provider, number, kind)
);
comment on table public.business_late_payments is
  'Old server: what a provider said of a payment after the business had left, once each: provider, number, kind and day, never a person.';
comment on column public.business_late_payments.by_itself is
  'Whether the new server asks the provider for it and books it; the others are compared by hand.';
-- audience: no signed-in person
select public.ensure_system_columns('business_late_payments');
select public.ensure_table_guards('public.business_late_payments', array['workspaceSettings']);
revoke all on public.business_late_payments from public, anon, authenticated, service_role;

-- Asked by the function that hears a provider, once the notice is proven genuine. True: the business has left, the notice is kept and
-- the provider is told it was taken. False: go on as always; at rest without having left, the write is refused and the provider comes again.
create function public.payment_late_note_v1(p_provider text, p_number text, p_kind text, p_intent uuid default null, p_workspace uuid default null)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v public.payment_intents;
  v_business uuid := p_workspace;
begin
  if p_workspace is null then
    select * into v from public.payment_intents i
     where (i.provider = p_provider and i.order_id = p_number) or i.id = p_intent order by (i.id = p_intent) desc nulls last limit 1;
    v_business := v.workspace_id;
  end if;
  if v_business is null or not public.business_moved_away(v_business) then return false; end if;
  -- a payment that ended without money, and one that was booked before the business left, are nothing to look after
  if p_kind = 'none' or (p_kind = 'payment' and v.status in ('captured', 'reversed')) then return true; end if;
  insert into public.business_late_payments (workspace_id, provider, number, kind, by_itself, arrived_on)
  -- the new server can ask only for a payment whose number it has
  values (v_business, p_provider, p_number, p_kind, p_kind = 'payment' and v.order_id is not distinct from p_number, public.workspace_today(v_business))
  on conflict (workspace_id, provider, number, kind) do nothing;
  return true;
end
$fn$;
revoke execute on function public.payment_late_note_v1(text, text, text, uuid, uuid) from public, anon, authenticated;
grant execute on function public.payment_late_note_v1(text, text, text, uuid, uuid) to service_role;
comment on function public.payment_late_note_v1(text, text, text, uuid, uuid) is
  'For the functions that hear a payment provider: keeps the notice of a business that has left, once, and says whether it did.';

-- ── 4. what the owner reads ─────────────────────────────────────────────────────────────────────────────────────────
create function public.business_connections_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_main uuid := public.business_move_owner_require(p_workspace_id);
  v_rest text := (select r.reason from public.businesses_at_rest r where r.workspace_id = v_main);
  v_here jsonb := public.business_connections_here(array[v_main]);
  v_move public.business_moves;
  -- a business that came and now leaves again reads what it leaves behind
  v_arrived boolean := not exists (select 1 from public.business_departures d where d.business_id = v_main and d.ended_at is null);
begin
  select * into v_move from public.business_moves m where m.workspace_id = v_main order by m.moved_at desc limit 1;
  v_arrived := v_arrived and v_move.id is not null;
  return jsonb_build_object('arrived', v_arrived, 'at_rest', v_rest is not null, 'known', not v_arrived or v_move.connections is not null,
    'connections', (
      select coalesce(jsonb_agg(jsonb_build_object('kind', k.kind, 'group', k.group_key, 'name', h.e ->> 'name', 'had', (h.e ->> 'count')::integer,
               'now', case when v_arrived then coalesce((select (n ->> 'count')::integer from jsonb_array_elements(v_here) n
                                                          where n ->> 'kind' = k.kind and n ->> 'name' = h.e ->> 'name'), 0) end) order by k.place, h.e ->> 'name'), '[]')
        from jsonb_array_elements(case when v_arrived then coalesce(v_move.connections, '[]') else v_here end) h(e)
        join public.business_connection_kinds() k on k.kind = h.e ->> 'kind'),
    'first_run', case when v_rest = 'arrived' then public.business_first_run(v_main) end,
    -- handed back, this server asks the provider itself: what stays is what a person compares
    'late', (select coalesce(jsonb_agg(jsonb_build_object('provider', l.provider, 'number', l.number, 'kind', l.kind, 'day', l.arrived_on,
                                                          'by_itself', l.by_itself) order by l.arrived_on desc, l.number), '[]')
               from public.business_late_payments l
              where l.workspace_id = any (public.business_rest_rooms(v_main)) and (v_rest is not distinct from 'moved_away' or not l.by_itself)));
end
$fn$;
revoke execute on function public.business_connections_v1(uuid) from public, anon;
grant execute on function public.business_connections_v1(uuid) to authenticated;
comment on function public.business_connections_v1(uuid) is
  'For the owner, with the second factor: what is connected again after a move, what the first run will do, and which payments arrived late.';

select public.set_deskilo_schema_version(1514);
