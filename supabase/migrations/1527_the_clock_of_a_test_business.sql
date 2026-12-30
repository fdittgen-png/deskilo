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
  id uuid primary key default gen_random_uuid(),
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
  counts boolean not null default true
);
select public.ensure_system_columns('workspace_clock_days');
select public.ensure_table_guards('public.workspace_clock_days', array['manageConfiguration']);
create unique index workspace_clock_days_one on public.workspace_clock_days (workspace_id, day, job) where counts;
create index workspace_clock_days_all on public.workspace_clock_days (workspace_id, day);
comment on table public.workspace_clock_days is 'The jobs run for each day a chosen date went through: when in real time, for which moment of the business, with what result.';
comment on column public.workspace_clock_days.outcome is 'done; failed: the day stopped here; taken_back: it had run before the one that failed, and its work was undone with the day.';
comment on column public.workspace_clock_days.counts is 'The run that holds for this day. False: it was tried again later, or the date went back before this day; the line stays as the record.';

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
  v_midnight timestamptz;
  v_slow_from timestamptz;
begin
  if p_clock.chosen_at is null then return p_real; end if;
  -- Standing still it goes on a thousand times slower, inside its minute: what is made later is younger, and "the latest" stays one.
  if not (p_clock.runs and p_clock.arrived) then
    return p_clock.stands_at + greatest(least(v_gone / 1000, date_trunc('minute', p_clock.stands_at) + make_interval(secs => 59.999) - p_clock.stands_at), make_interval());
  end if;
  v_zone := public.workspace_zone(p_clock.workspace_id);
  v_midnight := ((p_clock.stands_at at time zone v_zone)::date + 1)::timestamp at time zone v_zone;
  v_slow_from := greatest(v_midnight - make_interval(mins => 1), p_clock.stands_at);
  if p_clock.stands_at + v_gone <= v_slow_from then return p_clock.stands_at + v_gone; end if;
  -- Midnight is passed by the run of the new day only; until then the last minute goes on slowly.
  return greatest(least(v_slow_from + (p_clock.stands_at + v_gone - v_slow_from) / 1000, v_midnight - make_interval(secs => 0.001)), v_slow_from);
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
language plpgsql volatile security definer set search_path to 'public' as $function$
begin
  -- Shared until the end of the call: a date chosen at the same time waits until this has gone out, or is found here.
  perform pg_advisory_xact_lock_shared(public.business_clock_key(p_workspace_id));
  if public.workspace_has_chosen_date(p_workspace_id) then
    perform public.refuse('DKT05', jsonb_build_object('reason', p_what), 'with a chosen date nothing goes out of this business: go back to real time first');
  end if;
end
$function$;
comment on function public.refuse_outside_with_chosen_date(uuid, text) is 'Stops what would leave the house with a date somebody chose.';

create function public.outside_with_chosen_date_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
begin
  if tg_table_name = 'counter_tse_connections' and to_jsonb(new) ->> 'environment' is distinct from 'live' then return new; end if;
  -- A return whose handover was let through before is still written down as filed.
  if tg_table_name = 'vat_declarations' then
    if exists (select 1 from public.hmrc_submissions s where s.declaration_id = new.id) then return new; end if;
  end if;
  perform public.refuse_outside_with_chosen_date(new.workspace_id, tg_argv[0]);
  return new;
end
$function$;
comment on function public.outside_with_chosen_date_guard() is 'The same stop at the tables: a live signing unit, a handover over a connection to accounting, a return filed with the tax office. A file on the desk of the owner is no handover.';
create trigger outside_with_chosen_date before insert or update on public.counter_tse_connections
  for each row execute function public.outside_with_chosen_date_guard('live_tse');
create trigger outside_with_chosen_date before insert on public.accounting_deliveries
  for each row when (new.connection_id is not null) execute function public.outside_with_chosen_date_guard('accounting');
create trigger outside_with_chosen_date before update on public.vat_declarations
  for each row when (new.submitted_channel = 'hmrc_mtd' and old.submitted_channel is distinct from new.submitted_channel)
  execute function public.outside_with_chosen_date_guard('vat_return');

-- A connection to an accounting service has no mark of being one for tests, so each is refused, before the entry is prepared.
-- What was sent before is still written down with its answer.
select pg_temp.patch('public.record_accounting_delivery(uuid, text, uuid, date, text, date, date, text, text, jsonb, text, integer)', array[
  [$a$  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;$a$,
   $a$  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  if p_status = 'generated' then perform public.refuse_outside_with_chosen_date(c.workspace_id, 'accounting'); end if;$a$]]);

-- The claim of a return is its way out. Which office the server of this app reaches, the real one or its sandbox, only
-- accounting-connect knows: it asks for the sandbox by name. The name everybody used before means the real one.
do $core$
begin
  execute replace(pg_get_functiondef('public.claim_hmrc_submission_v2(uuid, text, integer, text, text)'::regprocedure), 'claim_hmrc_submission_v2', 'claim_hmrc_submission_core');
end
$core$;
revoke execute on function public.claim_hmrc_submission_core(uuid, text, integer, text, text) from public, anon, authenticated, service_role;
comment on function public.claim_hmrc_submission_core(uuid, text, integer, text, text) is 'One submission of a return at a time, whichever office it goes to. Only the two functions that ask first call it.';
-- restates 0652: its body moved whole into claim_hmrc_submission_core above; this one asks first and then calls it
create or replace function public.claim_hmrc_submission_v2(p_declaration_id uuid, p_holder text, p_seconds integer, p_boxes_sha256 text, p_recovery_marker text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.refuse_outside_with_chosen_date((select d.workspace_id from public.vat_declarations d where d.id = p_declaration_id), 'vat_return');
  return public.claim_hmrc_submission_core(p_declaration_id, p_holder, p_seconds, p_boxes_sha256, p_recovery_marker);
end
$function$;
revoke execute on function public.claim_hmrc_submission_v2(uuid, text, integer, text, text) from public, anon, authenticated;
create function public.claim_hmrc_sandbox_submission_v1(p_declaration_id uuid, p_holder text, p_seconds integer, p_boxes_sha256 text, p_recovery_marker text)
 returns jsonb language sql security definer set search_path to 'public' as $function$
  select public.claim_hmrc_submission_core(p_declaration_id, p_holder, p_seconds, p_boxes_sha256, p_recovery_marker)
$function$;
comment on function public.claim_hmrc_sandbox_submission_v1(uuid, text, integer, text, text) is 'The claim of a return that goes to the sandbox of the tax office: open to a business with a chosen date too. For accounting-connect only.';
revoke execute on function public.claim_hmrc_sandbox_submission_v1(uuid, text, integer, text, text) from public, anon, authenticated;
grant execute on function public.claim_hmrc_sandbox_submission_v1(uuid, text, integer, text, text) to service_role;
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
  v_tries jsonb;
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
                          where d.workspace_id = p_workspace_id and d.day = v_day and d.job = j.job and d.outcome = 'done' and d.counts)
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
  -- Each run is a line of its own: the one before it stays as the record and no longer counts.
  select coalesce(jsonb_object_agg(d.job, d.tries), '{}') into v_tries from public.workspace_clock_days d where d.workspace_id = p_workspace_id and d.day = v_day and d.counts;
  update public.workspace_clock_days d set counts = false
   where d.workspace_id = p_workspace_id and d.day = v_day and d.counts and (d.job = 'day' or d.job in (select r.job from unnest(v_ran) r));
  insert into public.workspace_clock_days (workspace_id, day, job, place, business_at, started_at, finished_at, outcome, made, code, message, tries)
  select r.workspace_id, r.day, r.job, r.place, r.business_at, r.started_at, r.finished_at, r.outcome, r.made, r.code, r.message,
         1 + coalesce((v_tries ->> r.job)::integer, 0) from unnest(v_ran) r;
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
                        where d.workspace_id = c.workspace_id and d.outcome = 'failed' and d.counts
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
   where d.workspace_id = p_workspace_id and d.outcome = 'failed' and d.counts and c.chosen_at is not null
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
    'days', coalesce((select jsonb_agg(to_jsonb(x) order by x.day desc, x.counts desc, x.started_at desc, x.place) from (
      select d.day, d.job, d.place, d.business_at, d.started_at, d.finished_at, d.outcome, d.made, d.code, d.message, d.tries, d.counts
        from public.workspace_clock_days d where d.workspace_id = p_workspace_id order by d.day desc, d.counts desc, d.started_at desc, d.place limit greatest(p_limit, 1)) x), '[]'),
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

create function public.workspace_days_again_from(p_workspace_id uuid, p_day date) returns void
language sql security definer set search_path to 'public' as $function$
  update public.billing_runs r set looked_through = p_day where r.workspace_id = p_workspace_id and r.looked_through > p_day;
  update public.workspace_clock_days d set counts = false where d.workspace_id = p_workspace_id and d.day > p_day and d.counts;
$function$;
comment on function public.workspace_days_again_from(uuid, date) is 'The date went back: the days after it count as not run and the months after it come due again. Each job makes only what is missing, by its own key: who has the invoice of a month gets no second one.';

create function public.set_workspace_clock_v1(p_workspace_id uuid, p_local timestamp, p_revision bigint, p_runs boolean default false, p_which text default null) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  c public.workspace_clocks;
  v_why text;
  v_now timestamptz;
  v_chosen timestamptz;
  v_later boolean;
begin
  c := public.workspace_clock_actor(p_workspace_id, p_revision);
  v_why := public.workspace_clock_refusal(p_workspace_id);
  if v_why is not null then
    perform public.refuse('DKT02', jsonb_build_object('reason', v_why), 'this business can have no chosen date: ' || v_why);
  end if;
  v_chosen := date_trunc('minute', public.workspace_local_moment(p_workspace_id, p_local, p_which));
  v_now := public.business_now(p_workspace_id);
  v_later := public.business_day(p_workspace_id, v_chosen) > public.business_day(p_workspace_id, v_now);
  -- To a later day it does not jump: it stays where it is until each day between has been run. There, and in the minute it
  -- already stands in, its seconds go on: a row made now is never older than the last one.
  insert into public.workspace_clocks as w (workspace_id, chosen_at, stands_at, moved_at, arrived, runs, set_at, set_by)
  values (p_workspace_id, v_chosen, case when v_later or v_chosen = date_trunc('minute', v_now) then v_now else v_chosen end, clock_timestamp(), not v_later, coalesce(p_runs, false), clock_timestamp(), auth.uid())
  on conflict (workspace_id) do update
    set chosen_at = excluded.chosen_at, stands_at = excluded.stands_at, moved_at = excluded.moved_at, arrived = excluded.arrived,
        runs = excluded.runs, set_at = excluded.set_at, set_by = excluded.set_by;
  perform set_config('deskilo.clock', '', true);
  if not v_later then perform public.workspace_days_again_from(p_workspace_id, public.business_day(p_workspace_id, v_chosen)); end if;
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
  perform public.workspace_days_again_from(p_workspace_id, public.workspace_today(p_workspace_id));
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
  [$a$        v_level := (v_state ->> 'level_due')::int;$a$, $a$        v_level := (v_state ->> 'level_due')::int;
        -- one reminder for each stage, also when a date that went back passes the same days again
        continue when exists (select 1 from public.invoice_reminders r where r.invoice_id = v_inv.id and r.level >= v_level);$a$],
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
revoke execute on function public.workspace_days_again_from(uuid, date) from public, anon, authenticated;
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

select public.set_deskilo_schema_version(1527);
