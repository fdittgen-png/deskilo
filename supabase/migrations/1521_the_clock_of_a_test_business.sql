-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A test business can stand on a date and time that its owner chose. What asks business_now(business) or workspace_today(business)
-- gets that moment; every other business, and everything kept as evidence, has real time. A business that ever had a chosen date
-- stays a test business for good. The daily jobs run for each day the date passes, one day in one call.

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DKG11';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
revoke execute on function pg_temp.patch(text, text[]) from public, anon;

-- ── 1. what is kept ──────────────────────────────────────────────────────────────────────────────────────────────────
create table public.workspace_clocks (
  workspace_id uuid primary key references public.workspaces (id) on delete cascade,
  chosen_at timestamptz,
  stands_at timestamptz,
  moved_at timestamptz not null default clock_timestamp(),
  arrived boolean not null default true,
  runs boolean not null default false,
  set_at timestamptz not null default clock_timestamp(),
  set_by uuid references auth.users (id) on delete set null,
  revision bigint not null default 1 check (revision > 0),
  constraint workspace_clocks_whole check ((chosen_at is null) = (stands_at is null) and (chosen_at is not null or (arrived and not runs)))
);
select public.ensure_system_columns('workspace_clocks');
select public.ensure_table_guards('public.workspace_clocks');
create index workspace_clocks_dated on public.workspace_clocks (workspace_id) where chosen_at is not null;
create index workspace_clocks_set_by on public.workspace_clocks (set_by);
comment on table public.workspace_clocks is 'The chosen date and time of a test business. The row stays when real time comes back: it is the mark that the business stays a test.';
comment on column public.workspace_clocks.chosen_at is 'The moment somebody chose; empty: the business has real time again.';
comment on column public.workspace_clocks.stands_at is 'The moment the business stood on at moved_at: its days are run up to this one, never further.';
comment on column public.workspace_clocks.moved_at is 'The real moment at which stands_at was reached; the clock goes on from here.';
comment on column public.workspace_clocks.arrived is 'False while days between stands_at and chosen_at wait to be run.';
comment on column public.workspace_clocks.runs is 'The clock runs on at normal speed once it has arrived; otherwise it stands still inside its minute.';

create table public.workspace_clock_changes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  revision bigint not null,
  changed_at timestamptz not null default clock_timestamp(),
  changed_by uuid references auth.users (id) on delete set null,
  chosen_before timestamptz,
  chosen_after timestamptz,
  runs boolean not null default false,
  unique (workspace_id, revision)
);
select public.ensure_system_columns('workspace_clock_changes');
select public.ensure_table_guards('public.workspace_clock_changes', array['manageConfiguration']);
create index workspace_clock_changes_by on public.workspace_clock_changes (changed_by);
comment on table public.workspace_clock_changes is 'Who chose which date for a test business, and when in real time. Lines are only added.';

create table public.workspace_clock_days (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  day date not null,
  job text not null,
  place integer not null,
  business_at timestamptz not null,
  started_at timestamptz not null,
  finished_at timestamptz not null,
  outcome text not null check (outcome in ('done', 'failed', 'taken_back')),
  made integer,
  code text,
  message text,
  tries integer not null default 1,
  primary key (workspace_id, day, job)
);
select public.ensure_system_columns('workspace_clock_days');
select public.ensure_table_guards('public.workspace_clock_days', array['manageConfiguration']);
comment on table public.workspace_clock_days is 'The jobs run for each day a chosen date went through: when in real time, for which moment of the business, with what result.';
comment on column public.workspace_clock_days.outcome is 'done; failed: the day stopped here; taken_back: it had run before the one that failed, and its work was undone with the day.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('workspace_clocks', null),
('workspace_clock_changes', 'manageConfiguration'),
('workspace_clock_days', 'manageConfiguration');
-- END EXPORT TABLE ROWS

-- ── 2. what time it is for a business ────────────────────────────────────────────────────────────────────────────────
create function public.workspace_zone(p_workspace_id uuid) returns text
language sql stable security definer set search_path to 'public' as $function$
  select coalesce((select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC')
$function$;
comment on function public.workspace_zone(uuid) is 'The time zone of a business, UTC when it named none.';

create function public.business_clock_key(p_workspace_id uuid) returns bigint
language sql immutable set search_path to 'public' as $function$
  select hashtextextended('deskilo.clock:' || p_workspace_id::text, 0)
$function$;
comment on function public.business_clock_key(uuid) is 'The key of the lock that who reads the chosen date shares and who changes it holds alone.';

create function public.workspace_clock_moment(p_clock public.workspace_clocks, p_real timestamptz) returns timestamptz
language plpgsql stable set search_path to 'public' as $function$
declare
  v_gone interval := greatest(p_real - p_clock.moved_at, make_interval());
  v_zone text;
  v_slow_from timestamptz;
begin
  if p_clock.chosen_at is null then return p_real; end if;
  -- Standing still it goes on a thousand times slower, inside its minute: what is made later is younger, and "the latest" stays one.
  if not (p_clock.runs and p_clock.arrived) then
    return p_clock.stands_at + least(v_gone / 1000, make_interval(secs => 59.999));
  end if;
  v_zone := public.workspace_zone(p_clock.workspace_id);
  v_slow_from := (((p_clock.stands_at at time zone v_zone)::date + 1)::timestamp at time zone v_zone) - make_interval(mins => 1);
  if p_clock.stands_at + v_gone <= v_slow_from then return p_clock.stands_at + v_gone; end if;
  -- Midnight is passed by the run of the new day only; until then the last minute goes on slowly.
  return v_slow_from + least((p_clock.stands_at + v_gone - v_slow_from) / 1000, make_interval(secs => 59.999));
end
$function$;
comment on function public.workspace_clock_moment(public.workspace_clocks, timestamptz) is 'The moment of a business at a real moment, for a clock that stands and for one that runs on; never past the day whose jobs have run.';

create function public.business_clocks_look() returns text
language plpgsql volatile security definer set search_path to 'public' as $function$
declare v_known text;
begin
  select coalesce(string_agg(c.workspace_id::text || '=?', '|'), '-') into v_known from public.workspace_clocks c where c.chosen_at is not null;
  perform set_config('deskilo.clock', v_known, true);
  return v_known;
end
$function$;
comment on function public.business_clocks_look() is 'Which businesses have a chosen date, remembered until the end of the transaction. A memory for speed, never a permission.';

create function public.business_clock_remember(p_workspace_id uuid, p_moment timestamptz) returns timestamptz
language plpgsql volatile security definer set search_path to 'public' as $function$
begin
  perform set_config('deskilo.clock',
    regexp_replace(coalesce(nullif(current_setting('deskilo.clock', true), ''), public.business_clocks_look()),
                   p_workspace_id::text || '=[^|]*', p_workspace_id::text || '=' || coalesce(extract(epoch from p_moment)::text, '')), true);
  return coalesce(p_moment, now());
end
$function$;
comment on function public.business_clock_remember(uuid, timestamptz) is 'Keeps the moment of one business until the end of the transaction, so that everything in it has one time.';

-- VOLATILE on purpose, though it only reads: called by a STABLE function it still sees what was committed while it waited for the lock.
create function public.business_clock_read(p_workspace_id uuid) returns timestamptz
language plpgsql volatile security definer set search_path to 'public' as $function$
declare v_clock public.workspace_clocks;
begin
  perform pg_advisory_xact_lock_shared(public.business_clock_key(p_workspace_id));
  select * into v_clock from public.workspace_clocks c where c.workspace_id = p_workspace_id;
  return public.business_clock_remember(p_workspace_id,
    case when v_clock.chosen_at is not null then public.workspace_clock_moment(v_clock, clock_timestamp()) end);
end
$function$;
comment on function public.business_clock_read(uuid) is 'Reads the moment of a business with a chosen date and holds its clock until the end of the transaction.';

create function public.business_now(p_workspace_id uuid) returns timestamptz
language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_known text := coalesce(current_setting('deskilo.clock', true), '');
  v_at integer;
  v_moment text;
begin
  if v_known = '' then v_known := public.business_clocks_look(); end if;
  if v_known = '-' then return now(); end if;
  v_at := strpos(v_known, p_workspace_id::text || '=');
  if coalesce(v_at, 0) = 0 then return now(); end if;
  v_moment := split_part(substr(v_known, v_at + 37), '|', 1);
  if v_moment = '?' then return public.business_clock_read(p_workspace_id); end if;
  if v_moment = '' then return now(); end if;
  return 'epoch'::timestamptz + make_interval(secs => v_moment::double precision);
end
$function$;
comment on function public.business_now(uuid) is 'What time it is for a business: the moment chosen for a test business, the real one for every other. The same answer until the end of the transaction. In a query over many rows of one business write (select public.business_now(business)).';

select pg_temp.patch('public.workspace_today(uuid)', array[
  [$a$public.business_day(p_workspace_id, now())$a$, $a$public.business_day(p_workspace_id, public.business_now(p_workspace_id))$a$]]);

-- ── 3. who may, and what is refused ──────────────────────────────────────────────────────────────────────────────────
create function public.workspace_clock_may(p_workspace_id uuid) returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select not public.mcp_is_delegated()
     and (public.is_platform_owner()
          or exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.is_owner and m.status = 'active'))
$function$;
comment on function public.workspace_clock_may(uuid) is 'Whether who asks may choose the date of this business: its first owner and the platform owner, no co-owner, no administrator, no assistant.';

create function public.workspace_clock_refusal(p_workspace_id uuid) returns text
language sql stable security definer set search_path to 'public' as $function$
  select case
    when w.environment is distinct from 'dev' then 'real'
    when not public.practises_alone(w.id) then 'was_real'
    when not public.feature_effective(w.id, 'systemDate') then 'switched_off'
    when exists (select 1 from public.counter_tse_connections t where t.workspace_id = w.id and t.environment = 'live') then 'live_tse'
  end from public.workspaces w where w.id = p_workspace_id
$function$;
comment on function public.workspace_clock_refusal(uuid) is 'Why this business can have no chosen date, empty when it can: it is real, it was real once, the function is switched off, or its till signs for real.';

create function public.workspace_clocks_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare v_why text;
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      perform public.refuse('DKT02', '{"reason": "mark_stays"}', 'the mark that this business had a chosen date stays');
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE' then
    if new.workspace_id <> old.workspace_id then
      perform public.refuse('DKT02', '{"reason": "mark_stays"}', 'the mark that this business had a chosen date stays');
    end if;
    if (new.chosen_at, new.stands_at, new.moved_at, new.arrived, new.runs) is not distinct from (old.chosen_at, old.stands_at, old.moved_at, old.arrived, old.runs) then
      new.revision := old.revision;
      return new;
    end if;
    new.revision := old.revision + 1;
  end if;
  -- The row of the business is held: whoever makes it real at the same time waits, and then finds the mark.
  perform 1 from public.workspaces w where w.id = new.workspace_id for no key update;
  v_why := public.workspace_clock_refusal(new.workspace_id);
  if v_why = 'real' then
    perform public.refuse('DKT02', jsonb_build_object('reason', v_why), 'a real business always has real time');
  end if;
  if new.chosen_at is not null and (tg_op = 'INSERT' or (new.chosen_at, new.runs) is distinct from (old.chosen_at, old.runs)) then
    if v_why is not null then
      perform public.refuse('DKT02', jsonb_build_object('reason', v_why), 'this business can have no chosen date: ' || v_why);
    end if;
    if not public.workspace_clock_may(new.workspace_id) then
      perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner choose its date');
    end if;
  end if;
  return new;
end
$function$;
comment on function public.workspace_clocks_guard() is 'Every refusal of a chosen date, at the table itself: a write past the functions meets it too.';
create trigger workspace_clocks_guard before insert or update or delete on public.workspace_clocks
  for each row execute function public.workspace_clocks_guard();

create function public.workspace_clocks_keep_change() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
begin
  if tg_op = 'UPDATE' then
    if (new.chosen_at, new.runs, new.set_at) is not distinct from (old.chosen_at, old.runs, old.set_at) then return null; end if;
    insert into public.workspace_clock_changes (workspace_id, revision, changed_by, chosen_before, chosen_after, runs)
    values (new.workspace_id, new.revision, auth.uid(), old.chosen_at, new.chosen_at, new.runs);
  elsif new.chosen_at is not null then
    insert into public.workspace_clock_changes (workspace_id, revision, changed_by, chosen_after, runs)
    values (new.workspace_id, new.revision, auth.uid(), new.chosen_at, new.runs);
  end if;
  return null;
end
$function$;
comment on function public.workspace_clocks_keep_change() is 'Writes down who chose which date, or real time, and when.';
create trigger workspace_clocks_keep_change after insert or update on public.workspace_clocks
  for each row execute function public.workspace_clocks_keep_change();

create function public.workspace_clock_changes_append_only() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
begin
  -- a business that is deleted takes its lines along; a person who is erased leaves the line without a name
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then return old; end if;
  if tg_op = 'UPDATE' and new.changed_by is null
     and to_jsonb(new) - 'changed_by' - public.system_column_names() = to_jsonb(old) - 'changed_by' - public.system_column_names() then
    return new;
  end if;
  perform public.refuse('DKT02', '{"reason": "history_stays"}', 'the record of chosen dates is only added to');
  return null;
end
$function$;
comment on function public.workspace_clock_changes_append_only() is 'The record of chosen dates is never rewritten.';
create trigger workspace_clock_changes_append_only before update or delete on public.workspace_clock_changes
  for each row execute function public.workspace_clock_changes_append_only();

create function public.workspaces_dated_stays_test() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
begin
  if new.environment is distinct from 'dev' and exists (select 1 from public.workspace_clocks c where c.workspace_id = new.id) then
    perform public.refuse('DKT02', '{"reason": "stays_test"}', 'this business had a chosen date and stays a test business: begin for real in a new one');
  end if;
  return new;
end
$function$;
comment on function public.workspaces_dated_stays_test() is 'A business that ever had a chosen date never becomes a real one, whoever writes it.';
create trigger workspaces_dated_stays_test before update of environment on public.workspaces
  for each row execute function public.workspaces_dated_stays_test();

create function public.workspace_has_chosen_date(p_workspace_id uuid) returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select exists (select 1 from public.workspace_clocks c where c.workspace_id = p_workspace_id and c.chosen_at is not null)
$function$;
comment on function public.workspace_has_chosen_date(uuid) is 'Whether this business has a chosen date at the moment.';

create function public.workspace_was_dated(p_workspace_id uuid) returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select exists (select 1 from public.workspace_clocks c where c.workspace_id = p_workspace_id)
$function$;
comment on function public.workspace_was_dated(uuid) is 'Whether this business has or ever had a chosen date.';

create function public.refuse_outside_with_chosen_date(p_workspace_id uuid, p_what text) returns void
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if public.workspace_has_chosen_date(p_workspace_id) then
    perform public.refuse('DKT05', jsonb_build_object('reason', p_what), 'with a chosen date nothing goes out of this business: go back to real time first');
  end if;
end
$function$;
comment on function public.refuse_outside_with_chosen_date(uuid, text) is 'Stops what would leave the house with a date somebody chose.';

create function public.outside_with_chosen_date_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
begin
  -- Held, so that a date chosen at the same time waits and then finds the live connection.
  if tg_table_name = 'counter_tse_connections' then
    if to_jsonb(new) ->> 'environment' is distinct from 'live' then return new; end if;
    perform 1 from public.workspaces w where w.id = new.workspace_id for no key update;
  end if;
  perform public.refuse_outside_with_chosen_date(new.workspace_id, tg_argv[0]);
  return new;
end
$function$;
comment on function public.outside_with_chosen_date_guard() is 'The same stop at the tables: a live signing unit, a handover to accounting, a return filed with the tax office.';
create trigger outside_with_chosen_date before insert or update on public.counter_tse_connections
  for each row execute function public.outside_with_chosen_date_guard('live_tse');
create trigger outside_with_chosen_date before insert on public.accounting_deliveries
  for each row execute function public.outside_with_chosen_date_guard('accounting');
create trigger outside_with_chosen_date before update on public.vat_declarations
  for each row when (new.submitted_channel = 'hmrc_mtd' and old.submitted_channel is distinct from new.submitted_channel)
  execute function public.outside_with_chosen_date_guard('vat_return');

select pg_temp.patch('public.accounting_credentials_resolved(uuid)', array[
  [$a$  if c.id is null then return null; end if;$a$, $a$  if c.id is null then return null; end if;
  perform public.refuse_outside_with_chosen_date(c.workspace_id, 'accounting');$a$]]);
select pg_temp.patch('public.hmrc_filing_context_v1(uuid, uuid)', array[
  [$a$  perform public.hmrc_actor(d.workspace_id);$a$, $a$  perform public.hmrc_actor(d.workspace_id);
  perform public.refuse_outside_with_chosen_date(d.workspace_id, 'vat_return');$a$]]);
select pg_temp.patch('public.counter_tse_connect_v1(uuid, uuid, text, jsonb)', array[
  [$a$  select m.id into v_me from public.members m$a$, $a$  if p_environment = 'live' then perform public.refuse_outside_with_chosen_date(p_workspace_id, 'live_tse'); end if;
  select m.id into v_me from public.members m$a$]]);

-- ── 4. the jobs of a day ─────────────────────────────────────────────────────────────────────────────────────────────
-- The order is that of real life: by the time the scheduler starts them. The times are read from its own list, so there is one.
-- The jobs by the minute or the hour take their place here too: one line for each moment of the day at which one is due.
create function public.workspace_day_jobs() returns table (job text, place integer, at_utc time)
language sql immutable set search_path to 'public' as $function$
  select j.job, (row_number() over (order by j.at_utc, j.job))::integer, j.at_utc
    from (select s.job, make_time(split_part(s.schedule, ' ', 2)::integer, split_part(s.schedule, ' ', 1)::integer, 0) as at_utc
            from public.scheduled_jobs() s
           where s.job in ('deskilo-payment-reminders', 'deskilo-expense-schedules', 'deskilo-member-terms', 'deskilo-billing-invoices')) j
   order by 2
$function$;
comment on function public.workspace_day_jobs() is 'The jobs of one day of a business in the order and at the time they have in real life.';

create function public.workspace_day_job(p_workspace_id uuid, p_job text) returns integer
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_made integer;
  v_left record;
begin
  case p_job
    when 'deskilo-payment-reminders' then v_made := public.sweep_payment_reminders(p_workspace_id);
    when 'deskilo-expense-schedules' then v_made := public.sweep_expense_schedules(p_workspace_id);
    when 'deskilo-member-terms' then v_made := public.apply_due_member_term_changes(p_workspace_id);
    when 'deskilo-billing-invoices' then v_made := public.billing_business_run(p_workspace_id);
  end case;
  -- The night run writes a failure down and goes on to the next business. Here there is one business, and its day has to stop.
  select r.code, r.kind into v_left from public.billing_refusals r
   where r.workspace_id = p_workspace_id and r.member_id is null
     and r.kind = any (case p_job when 'deskilo-expense-schedules' then array['expense_schedule']
                                  when 'deskilo-billing-invoices' then array['studio_subscription'] end)
   order by r.last_at desc limit 1;
  if v_left.code is not null then
    perform public.refuse('DKT06', jsonb_build_object('reason', v_left.kind, 'code', v_left.code), 'the job stopped: ' || v_left.kind || ' ' || v_left.code);
  end if;
  return v_made;
end
$function$;
comment on function public.workspace_day_job(uuid, text) is 'Runs one job of the day for one business and fails when the job left the business undone.';

create function public.workspace_clock_days_open(p_clock public.workspace_clocks) returns integer
language sql stable security definer set search_path to 'public' as $function$
  select case
    when p_clock.chosen_at is null then 0
    when not p_clock.arrived then greatest((p_clock.chosen_at at time zone z)::date - (p_clock.stands_at at time zone z)::date, 0)
    when p_clock.runs then greatest(((p_clock.stands_at + (clock_timestamp() - p_clock.moved_at)) at time zone z)::date - (p_clock.stands_at at time zone z)::date, 0)
    else 0 end
    from (select public.workspace_zone(p_clock.workspace_id)) t(z)
$function$;
comment on function public.workspace_clock_days_open(public.workspace_clocks) is 'How many days wait to be run before the business stands where its clock should be.';

create function public.workspace_clock_hold(p_workspace_id uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  -- The order every run keeps: the lock of the invoices of the business, then its clock, then rows.
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform pg_advisory_xact_lock(public.business_clock_key(p_workspace_id));
  perform set_config('deskilo.clock', '', true);
end
$function$;
comment on function public.workspace_clock_hold(uuid) is 'Holds the clock of a business alone: who writes with the old date is waited for, who comes later sees the new one.';

create function public.workspace_day_run(p_workspace_id uuid) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare
  c public.workspace_clocks;
  v_zone text := public.workspace_zone(p_workspace_id);
  v_claims text := coalesce(current_setting('request.jwt.claims', true), '');
  v_sub text := coalesce(current_setting('request.jwt.claim.sub', true), '');
  v_day date;
  v_stands timestamptz;
  v_moved timestamptz := clock_timestamp();
  v_arrived boolean := true;
  v_job record;
  v_at timestamptz;
  v_started timestamptz;
  v_made integer;
  v_ran public.workspace_clock_days[] := '{}';
  v_row public.workspace_clock_days;
  v_code text;
  v_message text;
begin
  perform public.workspace_clock_hold(p_workspace_id);
  select * into c from public.workspace_clocks w where w.workspace_id = p_workspace_id for update;
  if c.chosen_at is null or public.workspace_clock_days_open(c) = 0 then return; end if;
  v_day := (c.stands_at at time zone v_zone)::date + 1;
  if c.arrived then
    -- It runs on and passed midnight: the new day begins at its midnight, reached at the real moment that belongs to it.
    v_stands := v_day::timestamp at time zone v_zone;
    v_moved := c.moved_at + (v_stands - c.stands_at);
  elsif v_day = (c.chosen_at at time zone v_zone)::date then
    v_stands := c.chosen_at;
  else
    v_stands := (v_day + (c.chosen_at at time zone v_zone)::time) at time zone v_zone;
    v_arrived := false;
  end if;
  begin
    update public.workspace_clocks w set stands_at = v_stands, moved_at = v_moved, arrived = v_arrived where w.workspace_id = p_workspace_id;
    -- As at night: the jobs run for nobody. Who pressed the button is not the one who issues.
    perform set_config('request.jwt.claims', '', true), set_config('request.jwt.claim.sub', '', true);
    for v_job in
      select j.* from public.workspace_day_jobs() j
       where not exists (select 1 from public.workspace_clock_days d
                          where d.workspace_id = p_workspace_id and d.day = v_day and d.job = j.job and d.outcome = 'done')
       order by j.place
    loop
      -- The moment this job has on that day of the business; nothing is dated after the moment the business then stands on.
      select x.at into v_at from (select ((v_day + n) + v_job.at_utc) at time zone 'UTC' as at from generate_series(-1, 1) n) x
       where (x.at at time zone v_zone)::date = v_day order by x.at limit 1;
      v_at := least(coalesce(v_at, v_stands), v_stands) + v_job.place * make_interval(secs => 0.001);
      perform public.business_clock_remember(p_workspace_id, v_at);
      v_started := clock_timestamp();
      v_row := null;
      v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := v_job.job; v_row.place := v_job.place;
      v_row.business_at := v_at; v_row.started_at := v_started;
      v_made := public.workspace_day_job(p_workspace_id, v_job.job);
      v_row.made := v_made; v_row.outcome := 'done'; v_row.finished_at := clock_timestamp();
      v_ran := v_ran || v_row;
    end loop;
  exception when others then
    -- Another run was met, or the server ends: nothing is said about the day, the next call makes it.
    if public.billing_run_collided(sqlstate) or public.maintenance_run_ends(sqlstate) then raise; end if;
    get stacked diagnostics v_code = returned_sqlstate, v_message = message_text;
    for i in 1 .. cardinality(v_ran) loop v_ran[i].outcome := 'taken_back'; end loop;
    if v_row.job is null then v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := 'day'; v_row.place := 0;
      v_row.business_at := v_stands; v_row.started_at := v_moved; end if;
    v_row.outcome := 'failed'; v_row.made := null; v_row.finished_at := clock_timestamp(); v_row.code := v_code; v_row.message := left(v_message, 300);
    v_ran := v_ran || v_row;
  end;
  perform set_config('request.jwt.claims', v_claims, true), set_config('request.jwt.claim.sub', v_sub, true);
  if v_code is null then delete from public.workspace_clock_days d where d.workspace_id = p_workspace_id and d.day = v_day and d.job = 'day'; end if;
  insert into public.workspace_clock_days as d (workspace_id, day, job, place, business_at, started_at, finished_at, outcome, made, code, message)
  select r.workspace_id, r.day, r.job, r.place, r.business_at, r.started_at, r.finished_at, r.outcome, r.made, r.code, r.message from unnest(v_ran) r
  on conflict (workspace_id, day, job) do update
    set place = excluded.place, business_at = excluded.business_at, started_at = excluded.started_at, finished_at = excluded.finished_at,
        outcome = excluded.outcome, made = excluded.made, code = excluded.code, message = excluded.message, tries = d.tries + 1;
  perform set_config('deskilo.clock', '', true);
end
$function$;
comment on function public.workspace_day_run(uuid) is 'Takes a business with a chosen date one day further, with the jobs of that day, or leaves it on the day before and says which job stopped it.';

create function public.workspace_clock_days_tick() returns integer
language plpgsql security definer set search_path to 'public' as $function$
declare
  v record;
  v_n integer := 0;
begin
  for v in
    select c.workspace_id from public.workspace_clocks c
     where c.chosen_at is not null and c.runs and c.arrived and public.workspace_clock_days_open(c) > 0
       and not public.business_at_rest(c.workspace_id)
       -- a day that stopped waits for somebody to look at it, and is not tried every minute
       and not exists (select 1 from public.workspace_clock_days d
                        where d.workspace_id = c.workspace_id and d.outcome = 'failed'
                          and d.day = (c.stands_at at time zone public.workspace_zone(c.workspace_id))::date + 1)
     order by c.workspace_id
  loop
    begin
      perform public.workspace_day_run(v.workspace_id);
      v_n := v_n + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      raise log 'the day of the business % is left to the next run (%)', v.workspace_id, sqlstate;
    end;
  end loop;
  return v_n;
end
$function$;
comment on function public.workspace_clock_days_tick() is 'Every minute: a clock that runs on and passed midnight gets its new day, one day for each business.';

select pg_temp.patch('public.scheduled_jobs()', array[
  [$a$    ('deskilo-take-on-values',$a$, $a$    ('deskilo-clock-days', '* * * * *', $job$select public.workspace_clock_days_tick()$job$, null, null, false),
    ('deskilo-take-on-values',$a$]]);
do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-clock-days') where exists (select 1 from cron.job where jobname = 'deskilo-clock-days');
  perform cron.schedule('deskilo-clock-days', '* * * * *', $job$select public.workspace_clock_days_tick()$job$);
exception when others then
  raise notice 'pg_cron unavailable: the clocks that run on need the job of the operator';
end
$cron$;

-- ── 5. read, choose, go on, go back ──────────────────────────────────────────────────────────────────────────────────
create function public.workspace_clock_v1(p_workspace_id uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  c public.workspace_clocks;
  v_stuck record;
begin
  if not (public.is_member_of(p_workspace_id) or public.is_platform_owner()) then
    perform public.refuse('DKN01', null, 'only who belongs to this business reads its clock');
  end if;
  select * into c from public.workspace_clocks w where w.workspace_id = p_workspace_id;
  select d.day, d.job, d.code into v_stuck from public.workspace_clock_days d
   where d.workspace_id = p_workspace_id and d.outcome = 'failed' and c.chosen_at is not null
     and d.day = (c.stands_at at time zone public.workspace_zone(p_workspace_id))::date + 1
   order by d.place limit 1;
  return jsonb_build_object(
    'workspace_id', p_workspace_id, 'revision', coalesce(c.revision, 0), 'time_zone', public.workspace_zone(p_workspace_id),
    'chosen_at', c.chosen_at, 'runs', coalesce(c.runs, false), 'now', public.business_now(p_workspace_id), 'real_now', now(),
    'days_left', coalesce(public.workspace_clock_days_open(c), 0),
    'stopped', case when v_stuck.day is not null then jsonb_build_object('day', v_stuck.day, 'job', v_stuck.job, 'code', v_stuck.code) end,
    'stays_test', c.workspace_id is not null, 'may_change', public.workspace_clock_may(p_workspace_id),
    'refusal', public.workspace_clock_refusal(p_workspace_id));
end
$function$;
comment on function public.workspace_clock_v1(uuid) is 'The clock of a business for everybody in it: which moment it has, whether days wait, what stopped, and whether who asks may change it.';

create function public.workspace_clock_days_v1(p_workspace_id uuid, p_limit integer default 200) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if not public.workspace_clock_may(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner read its days');
  end if;
  return jsonb_build_object(
    'days', coalesce((select jsonb_agg(to_jsonb(x) order by x.day desc, x.place) from (
      select d.day, d.job, d.place, d.business_at, d.started_at, d.finished_at, d.outcome, d.made, d.code, d.message, d.tries
        from public.workspace_clock_days d where d.workspace_id = p_workspace_id order by d.day desc, d.place limit greatest(p_limit, 1)) x), '[]'),
    'changes', coalesce((select jsonb_agg(to_jsonb(x) order by x.revision desc) from (
      select h.revision, h.changed_at, h.changed_by, h.chosen_before, h.chosen_after, h.runs
        from public.workspace_clock_changes h where h.workspace_id = p_workspace_id order by h.revision desc limit greatest(p_limit, 1)) x), '[]'));
end
$function$;
comment on function public.workspace_clock_days_v1(uuid, integer) is 'For the owner: which days were run, each job with its result, and who chose which date when.';

create function public.workspace_local_moment(p_workspace_id uuid, p_local timestamp, p_which text) returns timestamptz
language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_zone text := public.workspace_zone(p_workspace_id);
  v_near timestamptz;
  v_all timestamptz[];
begin
  -- documents write a year with four digits
  if p_local is null or not isfinite(p_local) or extract(year from p_local) not between 1000 and 9999 then
    perform public.refuse('DKT04', '{"reason": "no_date"}', 'choose a date and a time');
  end if;
  v_near := p_local at time zone v_zone;
  select array_agg(x order by x) into v_all
    from generate_series(v_near - make_interval(hours => 3), v_near + make_interval(hours => 3), make_interval(mins => 15)) x where x at time zone v_zone = p_local;
  if v_all is null then
    perform public.refuse('DKT04', '{"reason": "missing"}', 'this time does not exist on that day: the clocks go forward');
  end if;
  if cardinality(v_all) > 1 and coalesce(p_which, '') not in ('first', 'second') then
    perform public.refuse('DKT04', jsonb_build_object('reason', 'twice', 'first', v_all[1], 'second', v_all[2]), 'this time exists twice on that day: say which');
  end if;
  return v_all[case when p_which = 'second' then cardinality(v_all) else 1 end];
end
$function$;
comment on function public.workspace_local_moment(uuid, timestamp, text) is 'The moment a local date and time of a business means; a time that the change of the clocks leaves out is refused, one that comes twice needs first or second.';

create function public.workspace_clock_actor(p_workspace_id uuid, p_revision bigint) returns public.workspace_clocks
language plpgsql security definer set search_path to 'public' as $function$
declare c public.workspace_clocks;
begin
  if not public.workspace_clock_may(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner choose its date');
  end if;
  perform public.workspace_clock_hold(p_workspace_id);
  select * into c from public.workspace_clocks w where w.workspace_id = p_workspace_id;
  if p_revision is distinct from coalesce(c.revision, 0) then
    perform public.refuse('DKT03', jsonb_build_object('revision', coalesce(c.revision, 0)), 'the date was changed meanwhile: look at it again');
  end if;
  return c;
end
$function$;
comment on function public.workspace_clock_actor(uuid, bigint) is 'Lets the owner in, holds the clock and refuses a change that was made looking at an older date.';

create function public.billing_look_again_from(p_workspace_id uuid, p_day date) returns void
language sql security definer set search_path to 'public' as $function$
  update public.billing_runs r set looked_through = p_day where r.workspace_id = p_workspace_id and r.looked_through > p_day
$function$;
comment on function public.billing_look_again_from(uuid, date) is 'The date went back: the months after it come due again. Who has an invoice of such a month gets no second one.';

create function public.set_workspace_clock_v1(p_workspace_id uuid, p_local timestamp, p_revision bigint, p_runs boolean default false, p_which text default null) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  c public.workspace_clocks;
  v_why text;
  v_before timestamptz;
  v_chosen timestamptz;
  v_later boolean;
begin
  c := public.workspace_clock_actor(p_workspace_id, p_revision);
  v_why := public.workspace_clock_refusal(p_workspace_id);
  if v_why is not null then
    perform public.refuse('DKT02', jsonb_build_object('reason', v_why), 'this business can have no chosen date: ' || v_why);
  end if;
  v_chosen := date_trunc('minute', public.workspace_local_moment(p_workspace_id, p_local, p_which));
  v_before := date_trunc('minute', public.business_now(p_workspace_id));
  v_later := public.business_day(p_workspace_id, v_chosen) > public.business_day(p_workspace_id, v_before);
  -- To a later day it does not jump: it stays where it is until each day between has been run.
  insert into public.workspace_clocks as w (workspace_id, chosen_at, stands_at, moved_at, arrived, runs, set_at, set_by)
  values (p_workspace_id, v_chosen, case when v_later then v_before else v_chosen end, clock_timestamp(), not v_later, coalesce(p_runs, false), clock_timestamp(), auth.uid())
  on conflict (workspace_id) do update
    set chosen_at = excluded.chosen_at, stands_at = excluded.stands_at, moved_at = excluded.moved_at, arrived = excluded.arrived,
        runs = excluded.runs, set_at = excluded.set_at, set_by = excluded.set_by;
  perform set_config('deskilo.clock', '', true);
  if not v_later then perform public.billing_look_again_from(p_workspace_id, public.business_day(p_workspace_id, v_chosen)); end if;
  return public.workspace_clock_v1(p_workspace_id);
end
$function$;
comment on function public.set_workspace_clock_v1(uuid, timestamp, bigint, boolean, text) is 'Chooses the date and time of a test business. It stands still, or runs on from there. A later day is reached with workspace_day_run_v1, day by day.';

create function public.reset_workspace_clock_v1(p_workspace_id uuid, p_revision bigint) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.workspace_clock_actor(p_workspace_id, p_revision);
  update public.workspace_clocks w
     set chosen_at = null, stands_at = null, moved_at = clock_timestamp(), arrived = true, runs = false, set_at = clock_timestamp(), set_by = auth.uid()
   where w.workspace_id = p_workspace_id and w.chosen_at is not null;
  perform set_config('deskilo.clock', '', true);
  perform public.billing_look_again_from(p_workspace_id, public.workspace_today(p_workspace_id));
  return public.workspace_clock_v1(p_workspace_id);
end
$function$;
comment on function public.reset_workspace_clock_v1(uuid, bigint) is 'Gives a business real time again. What was dated stays as it is, and the business stays a test.';

create function public.workspace_day_run_v1(p_workspace_id uuid) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
begin
  if not public.workspace_clock_may(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner run its days');
  end if;
  perform public.workspace_day_run(p_workspace_id);
  return public.workspace_clock_v1(p_workspace_id);
end
$function$;
comment on function public.workspace_day_run_v1(uuid) is 'Runs the next day of a business with a chosen date: call it until days_left is 0 or stopped says why it cannot go on. After a repair the same call tries the day again.';

-- ── 6. what a date that goes back would break ────────────────────────────────────────────────────────────────────────
create function public.number_sequence_moment(p_workspace_id uuid, p_stored text, p_current text) returns timestamptz
language sql stable security definer set search_path to 'public' as $function$
  select case
    when public.workspace_was_dated(p_workspace_id) and length(p_stored) = length(p_current) and p_stored > p_current
      then rpad(p_stored, 10, '-01-01')::timestamp at time zone public.workspace_zone(p_workspace_id)
    else public.business_now(p_workspace_id) end
$function$;
comment on function public.number_sequence_moment(uuid, text, text) is 'The moment whose year a number carries: after a date went back, that of the period whose count goes on, so that no number comes twice.';

select pg_temp.patch('public.next_document_number(uuid, text)', array[
  [$a$             public.number_sequence_effective_reset(v_seq.date_part, v_seq.reset));$a$,
   $a$             public.number_sequence_effective_reset(v_seq.date_part, v_seq.reset), public.business_now(p_workspace_id));$a$],
  [$a$  return public.number_sequence_format(p_workspace_id, v_seq, v_value);$a$,
   $a$  return public.number_sequence_format(p_workspace_id, v_seq, v_value, public.number_sequence_moment(p_workspace_id, v_seq.period_key, v_key));$a$]]);
select pg_temp.patch('public.preview_document_number(uuid, text)', array[
  [$a$             public.number_sequence_effective_reset(v_seq.date_part, v_seq.reset));$a$,
   $a$             public.number_sequence_effective_reset(v_seq.date_part, v_seq.reset), public.business_now(p_workspace_id));$a$],
  [$a$then 1 else v_seq.next_value end);$a$,
   $a$then 1 else v_seq.next_value end,
    public.number_sequence_moment(p_workspace_id, v_seq.period_key, v_key));$a$]]);

-- Today may be booked into a closed period; a chosen today may not, nor the today of a business that had one.
select pg_temp.patch('public.book_period_dated_guard()', array[
  [$a$     and v_day <> public.book_local_day(new.workspace_id, now())$a$,
   $a$     and (v_day <> public.book_local_day(new.workspace_id, now()) or public.workspace_was_dated(new.workspace_id))$a$]]);

-- The reminders count the days of the business, from the last one sent.
select pg_temp.patch('public.sweep_payment_reminders(uuid)', array[
  [$a$    if v_owner is null then continue; end if;$a$, $a$    if v_owner is null then continue; end if;
    -- asked before an invoice is held: the clock first, then rows
    perform public.business_now(v_ws.id);$a$],
  [$a$public.invoice_dunning_state_core(v_inv.id, now())$a$, $a$public.invoice_dunning_state_core(v_inv.id, public.business_now(v_ws.id))$a$],
  [$a$(workspace_id, invoice_id, by_name, automatic, level)$a$, $a$(workspace_id, invoice_id, by_name, automatic, level, sent_at)$a$],
  [$a$values (v_ws.id, v_inv.id, '', true, v_level)$a$, $a$values (v_ws.id, v_inv.id, '', true, v_level, public.business_now(v_ws.id))$a$]]);

-- ── 7. a form that was opened with another date ──────────────────────────────────────────────────────────────────────
create function public.clock_header_check(p_header text) returns void
language plpgsql volatile security definer set search_path to 'public' as $function$
declare
  v_workspace uuid;
  v_revision bigint := 0;
begin
  if auth.uid() is null then return; end if;
  if p_header ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}:[0-9]{1,18}$' then
    v_workspace := split_part(p_header, ':', 1)::uuid;
    -- shared until the end of the call: the date cannot change between this look and the writing
    perform pg_advisory_xact_lock_shared(public.business_clock_key(v_workspace));
    select c.revision into v_revision from public.workspace_clocks c where c.workspace_id = v_workspace;
    if split_part(p_header, ':', 2)::bigint = coalesce(v_revision, 0) then return; end if;
  end if;
  raise sqlstate 'PGRST' using
    message = json_build_object('code', 'DKT03', 'message', 'the date of this business was changed meanwhile: look at it again',
                                'details', json_build_object('revision', coalesce(v_revision, 0))::text)::text,
    detail = json_build_object('status', 409, 'headers', json_build_object())::text;
end
$function$;
comment on function public.clock_header_check(text) is 'Refuses a call made with an older date of a business in view. It chooses nothing and lets nobody in.';

select pg_temp.patch('public.mcp_pre_request()', array[
  [$a$  if not public.mcp_is_delegated() then$a$, $a$  -- An app that shows a chosen date says which one. A read goes through, and so does the call that asks for the date itself.
  v_clock := nullif(current_setting('request.headers', true), '')::json ->> 'x-deskilo-clock';
  if v_clock is not null and v_method not in ('GET', 'HEAD') and v_path <> '/rpc/workspace_clock_v1' and auth.uid() is not null then
    perform public.clock_header_check(v_clock);
  end if;
  if not public.mcp_is_delegated() then$a$],
  [$a$  v_method text := $a$, $a$  v_clock text;
  v_method text := $a$]]);

-- ── 8. who may call ──────────────────────────────────────────────────────────────────────────────────────────────────
revoke execute on function public.workspace_zone(uuid) from public, anon, authenticated;
revoke execute on function public.business_clock_key(uuid) from public, anon, authenticated;
revoke execute on function public.workspace_clock_moment(public.workspace_clocks, timestamptz) from public, anon, authenticated;
revoke execute on function public.business_clocks_look() from public, anon, authenticated;
revoke execute on function public.business_clock_remember(uuid, timestamptz) from public, anon, authenticated;
revoke execute on function public.business_clock_read(uuid) from public, anon, authenticated;
revoke execute on function public.workspace_clock_may(uuid) from public, anon, authenticated;
revoke execute on function public.workspace_clock_refusal(uuid) from public, anon, authenticated;
revoke execute on function public.workspace_clocks_guard() from public, anon, authenticated;
revoke execute on function public.workspace_clocks_keep_change() from public, anon, authenticated;
revoke execute on function public.workspace_clock_changes_append_only() from public, anon, authenticated;
revoke execute on function public.workspaces_dated_stays_test() from public, anon, authenticated;
revoke execute on function public.workspace_has_chosen_date(uuid) from public, anon, authenticated;
revoke execute on function public.workspace_was_dated(uuid) from public, anon, authenticated;
revoke execute on function public.refuse_outside_with_chosen_date(uuid, text) from public, anon, authenticated;
revoke execute on function public.outside_with_chosen_date_guard() from public, anon, authenticated;
revoke execute on function public.workspace_day_jobs() from public, anon, authenticated;
revoke execute on function public.workspace_day_job(uuid, text) from public, anon, authenticated;
revoke execute on function public.workspace_clock_days_open(public.workspace_clocks) from public, anon, authenticated;
revoke execute on function public.workspace_clock_hold(uuid) from public, anon, authenticated;
revoke execute on function public.workspace_day_run(uuid) from public, anon, authenticated;
revoke execute on function public.workspace_clock_days_tick() from public, anon, authenticated;
revoke execute on function public.workspace_local_moment(uuid, timestamp, text) from public, anon, authenticated;
revoke execute on function public.workspace_clock_actor(uuid, bigint) from public, anon, authenticated;
revoke execute on function public.billing_look_again_from(uuid, date) from public, anon, authenticated;
revoke execute on function public.number_sequence_moment(uuid, text, text) from public, anon, authenticated;
-- Asked by the functions of the app, which know who may see what; nobody asks it about a business that is not theirs.
revoke execute on function public.business_now(uuid) from public, anon, authenticated;
revoke execute on function public.clock_header_check(text) from public, anon;
grant execute on function public.clock_header_check(text) to authenticated;
revoke execute on function public.workspace_clock_v1(uuid) from public, anon;
grant execute on function public.workspace_clock_v1(uuid) to authenticated;
revoke execute on function public.workspace_clock_days_v1(uuid, integer) from public, anon;
grant execute on function public.workspace_clock_days_v1(uuid, integer) to authenticated;
revoke execute on function public.set_workspace_clock_v1(uuid, timestamp, bigint, boolean, text) from public, anon;
grant execute on function public.set_workspace_clock_v1(uuid, timestamp, bigint, boolean, text) to authenticated;
revoke execute on function public.reset_workspace_clock_v1(uuid, bigint) from public, anon;
grant execute on function public.reset_workspace_clock_v1(uuid, bigint) to authenticated;
revoke execute on function public.workspace_day_run_v1(uuid) from public, anon;
grant execute on function public.workspace_day_run_v1(uuid) to authenticated;

alter publication supabase_realtime add table public.workspace_clocks;

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries, also_needs) values
('systemDate', null, false, false, null, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries, also_needs = excluded.also_needs;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.systemDate', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","process":"operations"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin template ready_salon names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_salon', 'Hair salon', 'For a small salon: two chairs, five appointments from a haircut to colour, open from Tuesday to Saturday.', 30, 'builtin', 1, '{salon}', '{salon}', '{business_kinds,booking_rules,closure_days,features,activities,services,class_rooms}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"salon","booking_rules":{"granularity":"half_day","open_weekdays":[2,3,4,5,6],"work_start_minutes":540,"half_boundary_minutes":780,"work_end_minutes":1110,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":true,"sessionFreelanceFees":false,"sessionNotices":true,"sessionPasses":true,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"session_rooms":[{"row_key":"r30000000000000000000000000000001","name":"Chair 1","capacity":1},{"row_key":"r30000000000000000000000000000002","name":"Chair 2","capacity":1}],"service_categories":[{"row_key":"r30000000000000000000000000000003","code":"cut","built_in":false,"label":"Cut and styling","sort_order":10,"rooms":["r30000000000000000000000000000001","r30000000000000000000000000000002"]},{"row_key":"r30000000000000000000000000000004","code":"colour","built_in":false,"label":"Colour","sort_order":20,"rooms":["r30000000000000000000000000000001","r30000000000000000000000000000002"]}],"services":[{"row_key":"r30000000000000000000000000000005","name":"Haircut","sort_order":10,"activity":"r30000000000000000000000000000003","duration_minutes":45,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000006","name":"Wash, cut and blow-dry","sort_order":20,"activity":"r30000000000000000000000000000003","duration_minutes":60,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000007","name":"Wash and blow-dry","sort_order":30,"activity":"r30000000000000000000000000000003","duration_minutes":30,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000008","name":"Children's haircut","sort_order":40,"activity":"r30000000000000000000000000000003","duration_minutes":30,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000009","name":"Hair colour","sort_order":50,"activity":"r30000000000000000000000000000004","duration_minutes":90,"offered_as":"appointment","usual_capacity":1}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Hair salon":{"de":"Friseursalon","fr":"Salon de coiffure","es":"Peluquería","it":"Salone di parrucchiere"},"For a small salon: two chairs, five appointments from a haircut to colour, open from Tuesday to Saturday.":{"de":"Für einen kleinen Salon: zwei Plätze, fünf Termine vom Haarschnitt bis zur Farbe, geöffnet von Dienstag bis Samstag.","fr":"Pour un petit salon : deux fauteuils, cinq rendez-vous de la coupe à la couleur, ouvert du mardi au samedi.","es":"Para una peluquería pequeña: dos sillones, cinco citas, del corte al color, abierta de martes a sábado.","it":"Per un piccolo salone: due poltrone, cinque appuntamenti dal taglio al colore, aperto dal martedì al sabato."},"Chair 1":{"de":"Platz 1","fr":"Fauteuil 1","es":"Sillón 1","it":"Poltrona 1"},"Chair 2":{"de":"Platz 2","fr":"Fauteuil 2","es":"Sillón 2","it":"Poltrona 2"},"Cut and styling":{"de":"Schnitt und Styling","fr":"Coupe et coiffage","es":"Corte y peinado","it":"Taglio e piega"},"Colour":{"de":"Farbe","fr":"Couleur","es":"Color","it":"Colore"},"Haircut":{"de":"Haarschnitt","fr":"Coupe","es":"Corte de pelo","it":"Taglio"},"Wash, cut and blow-dry":{"de":"Waschen, Schneiden, Föhnen","fr":"Shampoing, coupe et brushing","es":"Lavar, cortar y secar","it":"Shampoo, taglio e piega"},"Wash and blow-dry":{"de":"Waschen und Föhnen","fr":"Shampoing et brushing","es":"Lavar y secar","it":"Shampoo e piega"},"Children's haircut":{"de":"Kinderhaarschnitt","fr":"Coupe enfant","es":"Corte infantil","it":"Taglio bambini"},"Hair colour":{"de":"Haarfarbe","fr":"Coloration","es":"Coloración","it":"Tinta"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_shop names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_shop', 'Small shop', 'For a small shop: three groups of goods, five articles to begin with, a box of twelve for buying in, open from Monday to Saturday.', 40, 'builtin', 1, '{shop}', '{shop}', '{business_kinds,booking_rules,closure_days,features,activities,services,item_groups,units}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"shop","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5,6],"work_start_minutes":600,"half_boundary_minutes":840,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":true,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":true,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":true,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":true,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":true,"stockLabels":false,"stockLots":true,"stockManagement":true,"stockReceiving":true,"stockRecipes":false,"stockReorder":true,"stockReturns":false,"stockScanning":true,"stockTagReads":false,"stockTags":false,"stockTakeOut":true,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":true,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"workspace_units":[{"row_key":"r50000000000000000000000000000001","code":"box_12","label":"Box of 12","dimension":"count","factor_num":12,"factor_den":1,"sort_order":500}],"service_categories":[{"row_key":"r50000000000000000000000000000002","code":"goods","built_in":false,"label":"Goods","sort_order":10,"rooms":[]}],"item_groups":[{"row_key":"r50000000000000000000000000000003","name":"Stationery"},{"row_key":"r50000000000000000000000000000004","name":"Gifts"},{"row_key":"r50000000000000000000000000000005","name":"Packaging"}],"services":[{"row_key":"r50000000000000000000000000000006","name":"Notebook","sort_order":10,"group":"r50000000000000000000000000000003","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000007","name":"Ballpoint pen","sort_order":20,"group":"r50000000000000000000000000000003","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000008","name":"Greeting card","sort_order":30,"group":"r50000000000000000000000000000003","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000009","name":"Candle","sort_order":40,"group":"r50000000000000000000000000000004","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000010","name":"Gift bag","sort_order":50,"group":"r50000000000000000000000000000005","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"}],"item_units":[{"row_key":"r50000000000000000000000000000011","item":"r50000000000000000000000000000007","base":"piece","unit":"box_12","factor_num":12,"factor_den":1,"default_purchase":true,"default_sale":false},{"row_key":"r50000000000000000000000000000012","item":"r50000000000000000000000000000009","base":"piece","unit":"box_12","factor_num":12,"factor_den":1,"default_purchase":true,"default_sale":false}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Small shop":{"de":"Kleiner Laden","fr":"Petite boutique","es":"Tienda pequeña","it":"Piccolo negozio"},"For a small shop: three groups of goods, five articles to begin with, a box of twelve for buying in, open from Monday to Saturday.":{"de":"Für einen kleinen Laden: drei Warengruppen, fünf Artikel für den Anfang, ein Zwölferkarton für den Einkauf, geöffnet von Montag bis Samstag.","fr":"Pour une petite boutique : trois familles d'articles, cinq articles pour commencer, un carton de douze pour les achats, ouvert du lundi au samedi.","es":"Para una tienda pequeña: tres grupos de artículos, cinco artículos para empezar, una caja de doce para las compras, abierta de lunes a sábado.","it":"Per un piccolo negozio: tre gruppi di articoli, cinque articoli per iniziare, una scatola da dodici per gli acquisti, aperto dal lunedì al sabato."},"Box of 12":{"de":"Karton mit 12 Stück","fr":"Carton de 12","es":"Caja de 12","it":"Scatola da 12"},"Goods":{"de":"Waren","fr":"Articles","es":"Artículos","it":"Articoli"},"Stationery":{"de":"Schreibwaren","fr":"Papeterie","es":"Papelería","it":"Cartoleria"},"Gifts":{"de":"Geschenke","fr":"Cadeaux","es":"Regalos","it":"Regali"},"Packaging":{"de":"Verpackung","fr":"Emballage","es":"Envoltorios","it":"Confezioni"},"Notebook":{"de":"Notizbuch","fr":"Carnet","es":"Cuaderno","it":"Quaderno"},"Ballpoint pen":{"de":"Kugelschreiber","fr":"Stylo à bille","es":"Bolígrafo","it":"Penna a sfera"},"Greeting card":{"de":"Grußkarte","fr":"Carte de vœux","es":"Tarjeta de felicitación","it":"Biglietto d'auguri"},"Candle":{"de":"Kerze","fr":"Bougie","es":"Vela","it":"Candela"},"Gift bag":{"de":"Geschenktüte","fr":"Sac cadeau","es":"Bolsa de regalo","it":"Sacchetto regalo"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_practice names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_practice', 'Practice with appointments', 'For a small practice: one treatment room, a first and a follow-up appointment, a longer one, one by video, and a series of six treatments.', 20, 'builtin', 1, '{practice}', '{practice}', '{business_kinds,booking_rules,closure_days,features,activities,services,class_rooms,passes}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"practice","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":480,"half_boundary_minutes":780,"work_end_minutes":1080,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":true,"sessionFreelanceFees":false,"sessionNotices":true,"sessionPasses":true,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"session_rooms":[{"row_key":"r20000000000000000000000000000001","name":"Treatment room","capacity":1}],"service_categories":[{"row_key":"r20000000000000000000000000000002","code":"treatment","built_in":false,"label":"Treatment","sort_order":10,"rooms":["r20000000000000000000000000000001"]},{"row_key":"r20000000000000000000000000000003","code":"advice","built_in":false,"label":"Advice","sort_order":20,"rooms":["r20000000000000000000000000000001"]}],"services":[{"row_key":"r20000000000000000000000000000004","name":"First appointment","sort_order":10,"activity":"r20000000000000000000000000000002","duration_minutes":60,"offered_as":"appointment","usual_capacity":1},{"row_key":"r20000000000000000000000000000005","name":"Follow-up appointment","sort_order":20,"activity":"r20000000000000000000000000000002","duration_minutes":30,"offered_as":"appointment","usual_capacity":1},{"row_key":"r20000000000000000000000000000006","name":"Long appointment","sort_order":30,"activity":"r20000000000000000000000000000002","duration_minutes":90,"offered_as":"appointment","usual_capacity":1},{"row_key":"r20000000000000000000000000000007","name":"Video appointment","sort_order":40,"activity":"r20000000000000000000000000000003","duration_minutes":30,"offered_as":"appointment","usual_capacity":1,"delivery":"online"}],"session_entitlement_products":[{"row_key":"r20000000000000000000000000000008","name":"Series of 6 treatments","kind":"session_pass","sessions":6,"validity_days":365,"activities":["r20000000000000000000000000000002"]}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Practice with appointments":{"de":"Praxis mit Terminen","fr":"Cabinet sur rendez-vous","es":"Consulta con cita previa","it":"Studio su appuntamento"},"For a small practice: one treatment room, a first and a follow-up appointment, a longer one, one by video, and a series of six treatments.":{"de":"Für eine kleine Praxis: ein Behandlungsraum, Ersttermin und Folgetermin, ein längerer Termin, einer per Video und eine Serie von sechs Behandlungen.","fr":"Pour un petit cabinet : une salle de soins, un premier rendez-vous et un suivi, un rendez-vous plus long, un en vidéo et une série de six soins.","es":"Para una consulta pequeña: una sala de tratamiento, primera cita y cita de seguimiento, una cita más larga, una por vídeo y una serie de seis tratamientos.","it":"Per un piccolo studio: una sala trattamenti, il primo appuntamento e quello di controllo, uno più lungo, uno in video e un ciclo di sei trattamenti."},"Treatment room":{"de":"Behandlungsraum","fr":"Salle de soins","es":"Sala de tratamiento","it":"Sala trattamenti"},"Treatment":{"de":"Behandlung","fr":"Soins","es":"Tratamiento","it":"Trattamento"},"Advice":{"de":"Beratung","fr":"Conseil","es":"Asesoramiento","it":"Consulenza"},"First appointment":{"de":"Ersttermin","fr":"Premier rendez-vous","es":"Primera cita","it":"Primo appuntamento"},"Follow-up appointment":{"de":"Folgetermin","fr":"Rendez-vous de suivi","es":"Cita de seguimiento","it":"Appuntamento di controllo"},"Long appointment":{"de":"Langer Termin","fr":"Rendez-vous long","es":"Cita larga","it":"Appuntamento lungo"},"Video appointment":{"de":"Videotermin","fr":"Rendez-vous en vidéo","es":"Cita por vídeo","it":"Appuntamento in video"},"Series of 6 treatments":{"de":"Serie von 6 Behandlungen","fr":"Série de 6 soins","es":"Serie de 6 tratamientos","it":"Ciclo di 6 trattamenti"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_freelancer names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_freelancer', 'Freelancer', 'For one person who works for clients: a first meeting, hours, days, a workshop and work at a fixed price, with quotes and invoices.', 60, 'builtin', 1, '{freelancer}', '{freelancer}', '{business_kinds,booking_rules,closure_days,features,activities,services}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"freelancer","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":540,"half_boundary_minutes":780,"work_end_minutes":1080,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":true,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":true,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"service_categories":[{"row_key":"r10000000000000000000000000000001","code":"advice","built_in":false,"label":"Advice","sort_order":10,"rooms":[]},{"row_key":"r10000000000000000000000000000002","code":"projects","built_in":false,"label":"Projects","sort_order":20,"rooms":[]}],"services":[{"row_key":"r10000000000000000000000000000003","name":"First meeting","sort_order":10,"activity":"r10000000000000000000000000000001","duration_minutes":60},{"row_key":"r10000000000000000000000000000004","name":"Hour of work","sort_order":20,"activity":"r10000000000000000000000000000002","duration_minutes":60},{"row_key":"r10000000000000000000000000000005","name":"Day of work","sort_order":30,"activity":"r10000000000000000000000000000002","duration_minutes":480},{"row_key":"r10000000000000000000000000000006","name":"Workshop","sort_order":40,"activity":"r10000000000000000000000000000001","duration_minutes":240},{"row_key":"r10000000000000000000000000000007","name":"Work at a fixed price","sort_order":50,"activity":"r10000000000000000000000000000002"}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Freelancer":{"de":"Freiberuflich tätig","fr":"Indépendant","es":"Profesional autónomo","it":"Libero professionista"},"For one person who works for clients: a first meeting, hours, days, a workshop and work at a fixed price, with quotes and invoices.":{"de":"Für eine Person, die für Kunden arbeitet: Erstgespräch, Stunden, Tage, ein Workshop und Arbeit zum Festpreis, mit Angeboten und Rechnungen.","fr":"Pour une personne qui travaille pour des clients : premier entretien, heures, journées, atelier et travail au forfait, avec devis et factures.","es":"Para una persona que trabaja para clientes: primera reunión, horas, jornadas, un taller y trabajo a precio cerrado, con presupuestos y facturas.","it":"Per una persona che lavora per i clienti: primo incontro, ore, giornate, un workshop e lavoro a prezzo fisso, con preventivi e fatture."},"Advice":{"de":"Beratung","fr":"Conseil","es":"Asesoramiento","it":"Consulenza"},"Projects":{"de":"Projekte","fr":"Projets","es":"Proyectos","it":"Progetti"},"First meeting":{"de":"Erstgespräch","fr":"Premier entretien","es":"Primera reunión","it":"Primo incontro"},"Hour of work":{"de":"Arbeitsstunde","fr":"Heure de travail","es":"Hora de trabajo","it":"Ora di lavoro"},"Day of work":{"de":"Arbeitstag","fr":"Journée de travail","es":"Jornada de trabajo","it":"Giornata di lavoro"},"Workshop":{"de":"Workshop","fr":"Atelier","es":"Taller","it":"Workshop"},"Work at a fixed price":{"de":"Arbeit zum Festpreis","fr":"Travail au forfait","es":"Trabajo a precio cerrado","it":"Lavoro a prezzo fisso"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the builtin template ready_service names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_service', 'Service business', 'For a small business that works at its customers'': a first visit, a call-out, hours of work and regular maintenance, with quotes and invoices.', 50, 'builtin', 1, '{service}', '{service}', '{business_kinds,booking_rules,closure_days,features,activities,services}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"service","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":480,"half_boundary_minutes":720,"work_end_minutes":1020,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":true,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":true,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"service_categories":[{"row_key":"r40000000000000000000000000000001","code":"work","built_in":false,"label":"Work on site","sort_order":10,"rooms":[]},{"row_key":"r40000000000000000000000000000002","code":"care","built_in":false,"label":"Maintenance","sort_order":20,"rooms":[]}],"services":[{"row_key":"r40000000000000000000000000000003","name":"First visit","sort_order":10,"activity":"r40000000000000000000000000000001","duration_minutes":45},{"row_key":"r40000000000000000000000000000004","name":"Call-out","sort_order":20,"activity":"r40000000000000000000000000000001"},{"row_key":"r40000000000000000000000000000005","name":"Hour of work","sort_order":30,"activity":"r40000000000000000000000000000001","duration_minutes":60},{"row_key":"r40000000000000000000000000000006","name":"Regular maintenance","sort_order":40,"activity":"r40000000000000000000000000000002","duration_minutes":120}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Service business":{"de":"Dienstleistungsbetrieb","fr":"Entreprise de services","es":"Empresa de servicios","it":"Impresa di servizi"},"For a small business that works at its customers': a first visit, a call-out, hours of work and regular maintenance, with quotes and invoices.":{"de":"Für einen kleinen Betrieb, der bei seinen Kunden arbeitet: Erstbesuch, Anfahrt, Arbeitsstunden und regelmäßige Wartung, mit Angeboten und Rechnungen.","fr":"Pour une petite entreprise qui travaille chez ses clients : première visite, déplacement, heures de travail et entretien régulier, avec devis et factures.","es":"Para una pequeña empresa que trabaja en casa de sus clientes: primera visita, desplazamiento, horas de trabajo y mantenimiento regular, con presupuestos y facturas.","it":"Per una piccola impresa che lavora dai suoi clienti: prima visita, uscita, ore di lavoro e manutenzione regolare, con preventivi e fatture."},"Work on site":{"de":"Arbeiten vor Ort","fr":"Travaux sur place","es":"Trabajos a domicilio","it":"Lavori sul posto"},"Maintenance":{"de":"Wartung","fr":"Entretien","es":"Mantenimiento","it":"Manutenzione"},"First visit":{"de":"Erstbesuch","fr":"Première visite","es":"Primera visita","it":"Prima visita"},"Call-out":{"de":"Anfahrt","fr":"Déplacement","es":"Desplazamiento","it":"Uscita"},"Hour of work":{"de":"Arbeitsstunde","fr":"Heure de travail","es":"Hora de trabajo","it":"Ora di lavoro"},"Regular maintenance":{"de":"Regelmäßige Wartung","fr":"Entretien régulier","es":"Mantenimiento regular","it":"Manutenzione regolare"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_studio names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_studio', 'Yoga and movement studio', 'For a small studio: one room, yoga and Pilates classes, a beginners'' course, private lessons, a trial class and a pass for ten classes.', 10, 'builtin', 1, '{studio}', '{studio}', '{business_kinds,booking_rules,closure_days,features,activities,services,class_rooms,passes}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"studio","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5,6],"work_start_minutes":480,"half_boundary_minutes":780,"work_end_minutes":1260,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":true,"sessionFreelanceFees":false,"sessionNotices":true,"sessionPasses":true,"sessionRequests":true,"sessionRoomHire":false,"sessionRoomReservations":true,"sessions":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"session_rooms":[{"row_key":"r60000000000000000000000000000001","name":"Practice room","capacity":12}],"service_categories":[{"row_key":"r60000000000000000000000000000002","code":"yoga","built_in":false,"label":"Yoga","sort_order":10,"rooms":["r60000000000000000000000000000001"]},{"row_key":"r60000000000000000000000000000003","code":"pilates","built_in":false,"label":"Pilates","sort_order":20,"rooms":["r60000000000000000000000000000001"]}],"services":[{"row_key":"r60000000000000000000000000000004","name":"Yoga class","sort_order":10,"activity":"r60000000000000000000000000000002","duration_minutes":60,"offered_as":"class","usual_capacity":12},{"row_key":"r60000000000000000000000000000005","name":"Gentle yoga","sort_order":20,"activity":"r60000000000000000000000000000002","duration_minutes":75,"offered_as":"class","usual_capacity":12},{"row_key":"r60000000000000000000000000000006","name":"Pilates class","sort_order":30,"activity":"r60000000000000000000000000000003","duration_minutes":55,"offered_as":"class","usual_capacity":10},{"row_key":"r60000000000000000000000000000007","name":"Yoga course for beginners","sort_order":40,"activity":"r60000000000000000000000000000002","duration_minutes":75,"offered_as":"course","usual_capacity":10},{"row_key":"r60000000000000000000000000000008","name":"Private lesson","sort_order":50,"activity":"r60000000000000000000000000000002","duration_minutes":60,"offered_as":"appointment","usual_capacity":1}],"session_entitlement_products":[{"row_key":"r60000000000000000000000000000009","name":"Trial class","kind":"trial","sessions":1,"validity_days":30,"activities":["r60000000000000000000000000000002","r60000000000000000000000000000003"]},{"row_key":"r60000000000000000000000000000010","name":"Pass for 10 classes","kind":"session_pass","sessions":10,"validity_days":180,"activities":["r60000000000000000000000000000002","r60000000000000000000000000000003"]}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Yoga and movement studio":{"de":"Yoga- und Bewegungsstudio","fr":"Studio de yoga et de mouvement","es":"Estudio de yoga y movimiento","it":"Studio di yoga e movimento"},"For a small studio: one room, yoga and Pilates classes, a beginners' course, private lessons, a trial class and a pass for ten classes.":{"de":"Für ein kleines Studio: ein Raum, Yoga- und Pilatesstunden, ein Anfängerkurs, Einzelstunden, eine Probestunde und eine Zehnerkarte.","fr":"Pour un petit studio : une salle, des cours de yoga et de Pilates, un stage pour débuter, des cours particuliers, un cours d'essai et une carte de dix cours.","es":"Para un estudio pequeño: una sala, clases de yoga y pilates, un curso para principiantes, clases particulares, una clase de prueba y un bono de diez clases.","it":"Per un piccolo studio: una sala, lezioni di yoga e pilates, un corso per principianti, lezioni individuali, una lezione di prova e un carnet da dieci lezioni."},"Practice room":{"de":"Übungsraum","fr":"Salle de cours","es":"Sala de clases","it":"Sala lezioni"},"Yoga":{"de":"Yoga","fr":"Yoga","es":"Yoga","it":"Yoga"},"Pilates":{"de":"Pilates","fr":"Pilates","es":"Pilates","it":"Pilates"},"Yoga class":{"de":"Yogastunde","fr":"Cours de yoga","es":"Clase de yoga","it":"Lezione di yoga"},"Gentle yoga":{"de":"Sanftes Yoga","fr":"Yoga doux","es":"Yoga suave","it":"Yoga dolce"},"Pilates class":{"de":"Pilatesstunde","fr":"Cours de Pilates","es":"Clase de pilates","it":"Lezione di pilates"},"Yoga course for beginners":{"de":"Yogakurs für Anfänger","fr":"Stage de yoga pour débutants","es":"Curso de yoga para principiantes","it":"Corso di yoga per principianti"},"Private lesson":{"de":"Einzelstunde","fr":"Cours particulier","es":"Clase particular","it":"Lezione individuale"},"Trial class":{"de":"Probestunde","fr":"Cours d'essai","es":"Clase de prueba","it":"Lezione di prova"},"Pass for 10 classes":{"de":"Zehnerkarte","fr":"Carte de 10 cours","es":"Bono de 10 clases","it":"Carnet da 10 lezioni"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the level operations/advanced lists systemDate (dart run tool/build_setup_steps.dart)
-- restates 1492
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","meetingRooms","parking","externalRooms","spaceRental"],"ends":["guestParticipation"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces","systemDate"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery","stockRecipes"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges","customerItemCodes","interWorkspaceOrders","businessesOnOtherServers"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule","projectTime","projectMilestones"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1521);
