-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table with its writers, three more figures and their readers beside the old ones; no function an app of the last
-- release calls answers differently)
--
-- What the classes earned: three amounts beside each other that are never added to one another.
--   sessions.sales_invoiced   what was invoiced for classes, less what was credited, on the day of each document
--   sessions.sales_received   the money matched with those invoices or with one that gathers them, and what was sold at the
--                             counter, on its own day
--   sessions.value            what the classes held were worth: for every place the share of the sale that paid for it
-- None of them is recognised revenue: that stands in the book, where one is kept. Nothing here writes a ledger or charges.
--
-- The worth of a use is what is left of its sale, divided by the sessions left before it, rounded down, times its units;
-- the use that takes the last session takes all that is left. Amounts are as charged, VAT included, in the sale's currency.
-- What is left of a sale is its line, less the credits of it, less its rows. So the rows and what is left always make the
-- line less its credits, and one rule covers a use given back and a refund in part.
--
-- What is allocated, and by what:
--   pass         a pass with a number of sessions, sold by invoice or at the counter: at each use
--   place        one place on an invoice of its own: whole, to its class
--   course       the invoice of an enrolment: over the places the person has in the course, in the order of time
--   appointment  the deposit and the rest: whole, to the appointment
-- A membership or a pass without a number of sessions has no share per visit and gets no row: its sale stands as "not
-- allocated". What nobody can work out (a holding taken over from the coworking side, a document that cannot be read) is a
-- row of 0 marked open, and the figure says it is partial.
--
-- The share follows the person: a use given back and taken again for another date is a counter-row and a new use, and a
-- deposit carried to another time is two rows "moved". What was invoiced stays with the class it was sold for. An evening of
-- a course the business calls off gives its share back to the course. A credit note voided puts back what it took.
--
-- No command puts two places on one invoice: each of the three that write one (session_place_settle_v1 for a place and for a
-- course, the deposit of an appointment and its rest) writes a document of one line for one of them. Should a second place
-- ever name an invoice already shared, it is a row of 0 marked open.
--
-- The writers are triggers on what the commands write, not lines inside the commands: a use is given back by three of them
-- and an invoice credited by many, and a new one cannot forget it. Each catches its own failure, so that working out an
-- amount never refuses a booking, a check-in or a credit note.
--
-- Refusals: 42501 without viewAnalytics and viewFinances and for an assistant's token; DKN01 while the business has no
-- classes and for a teacher's figure without viewPersonalData; DKO14 for a period, a cut or a filter that does not exist.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the rows ────────────────────────────────────────────────────────────────────────────────────────────
-- audience: nobody reads it but the figures on classes and the statement of a teacher's fee
create table public.session_sale_allocations (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  -- the order they were written in: "newest first" of a refund
  ord bigint generated always as identity,
  source text not null check (source in ('pass', 'place', 'course', 'appointment')),
  entitlement_id uuid,
  invoice_id uuid,
  use_id uuid,
  booking_id uuid not null,
  session_id uuid not null,
  service_id uuid not null,
  kind text not null check (kind in ('use', 'given_back', 'refund', 'moved')),
  amount_minor bigint not null,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  -- the day of the class; a counter-row of a class that is over has the day it was written
  day date not null,
  -- sale: a share of a sale; granted: given freely; earlier: worked out afterwards for a use from before these rows;
  -- open: nobody can say
  basis text not null check (basis in ('sale', 'granted', 'earlier', 'open')),
  version int not null default 1,
  written_at timestamptz not null default now(),
  check ((source = 'pass') = (entitlement_id is not null)),
  check ((source = 'pass') = (use_id is not null)),
  check (source = 'pass' or invoice_id is not null),
  -- a refund is above 0 where a credit note was voided; moved is one row below 0 for the old time and one above for the new
  check (case kind when 'use' then amount_minor >= 0 when 'given_back' then amount_minor <= 0 else true end),
  unique (workspace_id, id),
  foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id) on delete cascade,
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id) on delete cascade,
  foreign key (workspace_id, use_id) references public.session_entitlement_uses (workspace_id, id) on delete cascade,
  foreign key (workspace_id, booking_id) references public.session_bookings (workspace_id, id) on delete cascade,
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id) on delete cascade,
  foreign key (workspace_id, service_id) references public.services (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_sale_allocations');
create index session_sale_allocations_pass on public.session_sale_allocations (workspace_id, entitlement_id) where entitlement_id is not null;
create index session_sale_allocations_invoice on public.session_sale_allocations (workspace_id, invoice_id) where invoice_id is not null;
create index session_sale_allocations_session on public.session_sale_allocations (workspace_id, session_id);
create index session_sale_allocations_use on public.session_sale_allocations (workspace_id, use_id) where use_id is not null;
create index session_sale_allocations_booking on public.session_sale_allocations (workspace_id, booking_id);
create index session_sale_allocations_service on public.session_sale_allocations (workspace_id, service_id);
create unique index session_sale_allocations_one_use on public.session_sale_allocations (workspace_id, use_id) where kind = 'use' and use_id is not null;
create unique index session_sale_allocations_one_place on public.session_sale_allocations (workspace_id, invoice_id, booking_id)
  where kind = 'use' and use_id is null;
create index session_sale_allocations_later on public.session_sale_allocations (workspace_id, written_at) where kind <> 'use';
-- a credit note asks for the passes of its invoice, whatever their state
create index session_entitlements_source_invoice on public.session_entitlements (workspace_id, source_invoice_id) where source_invoice_id is not null;
select public.ensure_table_guards('public.session_sale_allocations', null, null);
revoke all on table public.session_sale_allocations from public, anon, authenticated;

-- A row is never changed. It goes only with what it belongs to: the sample data or a person removed whole.
create or replace function public.session_sale_allocations_append_only()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 then
    return old;
  end if;
  raise exception 'what a class was worth is corrected by a counter-row, never changed' using errcode = 'DKO08', detail = '{"reason": "not_allowed"}';
end $fn$;
comment on function public.session_sale_allocations_append_only() is 'Keeps the shares of the sales append-only.';
revoke execute on function public.session_sale_allocations_append_only() from public, anon, authenticated;
create trigger session_sale_allocations_append_only before update or delete on public.session_sale_allocations
  for each row execute function public.session_sale_allocations_append_only();

-- An amount as a document writes it; what is no amount is nothing, and never breaks a figure over all the others.
create or replace function public.session_sale_minor(p_text text)
returns bigint language sql immutable set search_path = public as $$
  select case when p_text ~ '^-?[0-9]{1,15}$' then p_text::bigint end
$$;
comment on function public.session_sale_minor(text) is 'An amount written in a document, or nothing when it is none.';
revoke execute on function public.session_sale_minor(text) from public, anon, authenticated;

-- ── a sale, its credits, its rows and what is left ──────────────────────────────────────────────────────
-- One sale: a pass sold (its line of the invoice, or its piece of the line at the counter), or an invoice for places.
-- p_until reads the credits as they stood then; only the uses from before these rows are worked out that way.
create or replace function public.session_sale_state(p_workspace_id uuid, p_entitlement_id uuid, p_invoice_id uuid, p_until timestamptz default 'infinity')
returns table (line_minor bigint, credited_minor bigint, allocated_minor bigint, left_minor bigint, currency text)
language sql stable security definer set search_path = public as $$
  with sale as (
    select e.source_line_id::text as line_id, e.source_invoice_id as invoice_id, e.source_kind, e.source_line_id, e.source_unit, e.state
      from public.session_entitlements e where e.workspace_id = p_workspace_id and e.id = p_entitlement_id
    union all
    select null, p_invoice_id, 'invoice', null, null, null where p_entitlement_id is null
  ), line as (
    select s.line_id, i.id as invoice_id, i.total_cents::bigint as total, i.currency, i.voided_at,
           case when s.line_id is null then i.total_cents::bigint
                else (select public.session_sale_minor(l #>> '{commercial,amounts,gross_minor}') from jsonb_array_elements(i.lines) l
                       where l #>> '{commercial,line_id}' = s.line_id limit 1) end as gross
      from sale s join public.invoices i on i.workspace_id = p_workspace_id and i.id = s.invoice_id
  ), credits as (
    -- a credit note names the lines it credits; one that names none is of the whole invoice
    select coalesce(sum(case when l.line_id is not null and jsonb_path_exists(c.lines, '$[*].commercial.credits_line_id')
        then (select coalesce(-sum(public.session_sale_minor(cl #>> '{commercial,amounts,gross_minor}')), 0) from jsonb_array_elements(c.lines) cl
               where cl #>> '{commercial,credits_line_id}' = l.line_id)
        else round(-c.total_cents::numeric * l.gross / nullif(l.total, 0)) end), 0)::bigint as minor
      from line l join public.invoices c on c.workspace_id = p_workspace_id and c.credit_of_invoice_id = l.invoice_id
       and c.voided_at is null and c.issued_at <= p_until
  ), sold as (
    select l.gross, case when l.voided_at <= p_until then l.gross else c.minor end as credited, l.currency from line l cross join credits c
    union all
    -- pieces of one line at the counter: the last piece takes the rest of the division
    select p.piece, case when s.state = 'revoked' and p_until = 'infinity' then p.piece else 0 end, r.currency
      from sale s join public.counter_receipt_lines cl on cl.workspace_id = p_workspace_id and cl.id = s.source_line_id
      join public.counter_receipts r on r.workspace_id = cl.workspace_id and r.id = cl.receipt_id
      cross join lateral (select floor(cl.gross_minor * s.source_unit / cl.quantity)::bigint
                                 - floor(cl.gross_minor * (s.source_unit - 1) / cl.quantity)::bigint as piece) p
     where s.source_kind = 'counter'
    union all
    select 0, 0, w.currency_code from sale s join public.workspaces w on w.id = p_workspace_id where s.source_kind = 'grant'
  ), used as (
    select coalesce(sum(a.amount_minor), 0)::bigint as minor from public.session_sale_allocations a
     where a.workspace_id = p_workspace_id
       and case when p_entitlement_id is not null then a.entitlement_id = p_entitlement_id
                else a.entitlement_id is null and a.invoice_id = p_invoice_id end
  )
  select s.gross, s.credited, u.minor, s.gross - s.credited - u.minor, upper(s.currency) from sold s cross join used u
$$;
comment on function public.session_sale_state(uuid, uuid, uuid, timestamptz) is
  'One sale for classes: its line, what was credited, what the classes took of it and what is left.';
revoke execute on function public.session_sale_state(uuid, uuid, uuid, timestamptz) from public, anon, authenticated;

-- ── the writers ─────────────────────────────────────────────────────────────────────────────────────────
-- One row, with the class, its service and its day as they stand now. A counter-row never falls into a past period: it has
-- the day it was written, p_at.
create or replace function public.session_sale_row(p_workspace_id uuid, p_source text, p_entitlement_id uuid, p_invoice_id uuid, p_use_id uuid,
                                                   p_booking_id uuid, p_kind text, p_amount bigint, p_currency text, p_basis text,
                                                   p_at timestamptz default now())
returns void language sql security definer set search_path = public as $$
  insert into public.session_sale_allocations (workspace_id, source, entitlement_id, invoice_id, use_id, booking_id, session_id, service_id,
                                               kind, amount_minor, currency, day, basis, written_at)
  select p_workspace_id, p_source, p_entitlement_id, p_invoice_id, p_use_id, b.id, s.id, s.service_id, p_kind, p_amount,
         coalesce(p_currency, upper(w.currency_code)),
         case when p_kind = 'use' then d.held else greatest(d.held, d.today) end, p_basis, p_at
    from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    join public.workspaces w on w.id = b.workspace_id
    cross join lateral (select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as held,
                               (p_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as today) d
   where b.workspace_id = p_workspace_id and b.id = p_booking_id
  on conflict do nothing
$$;
comment on function public.session_sale_row(uuid, text, uuid, uuid, uuid, uuid, text, bigint, text, text, timestamptz) is
  'Writes one share of a sale for one place in a class.';
revoke execute on function public.session_sale_row(uuid, text, uuid, uuid, uuid, uuid, text, bigint, text, text, timestamptz) from public, anon, authenticated;

-- The share of one use of a pass. p_before is the number of sessions left before it; the caller holds the pass's lock.
create or replace function public.session_sale_use(p_use_id uuid, p_before int, p_basis text, p_until timestamptz default 'infinity')
returns void language plpgsql security definer set search_path = public as $$
declare
  u public.session_entitlement_uses;
  e public.session_entitlements;
  v_left bigint;
  v_currency text;
begin
  select * into strict u from public.session_entitlement_uses x where x.id = p_use_id;
  select * into strict e from public.session_entitlements x where x.id = u.entitlement_id;
  begin
    if p_before is null and e.source_kind not in ('grant', 'migrated') then
      return;
    end if;
    select s.left_minor, s.currency into v_left, v_currency from public.session_sale_state(u.workspace_id, e.id, null, p_until) s;
    perform public.session_sale_row(u.workspace_id, 'pass', e.id, e.source_invoice_id, u.id, u.booking_id, 'use',
      case when e.source_kind = 'grant' or v_left is null then 0
           when p_before <= u.units then greatest(v_left, 0)
           else greatest(v_left, 0) / p_before * u.units end,
      v_currency, case when v_left is null then 'open' when e.source_kind = 'grant' then 'granted' else p_basis end);
  exception when raise_exception or integrity_constraint_violation or data_exception then
    -- an amount nobody can work out never refuses the booking: the use stands open, and the figure says so
    perform public.session_sale_row(u.workspace_id, 'pass', e.id, null, u.id, u.booking_id, 'use', 0, null, 'open');
  end;
end
$$;
comment on function public.session_sale_use(uuid, int, text, timestamptz) is 'Writes what one use of a pass takes of its sale.';
revoke execute on function public.session_sale_use(uuid, int, text, timestamptz) from public, anon, authenticated;

-- What was credited beyond the unused part is taken back from the uses, the newest first.
create or replace function public.session_sale_take_back(p_workspace_id uuid, p_entitlement_id uuid, p_invoice_id uuid, p_until timestamptz default 'infinity')
returns void language plpgsql security definer set search_path = public as $$
declare
  v_over bigint;
  a record;
begin
  select -s.left_minor into v_over from public.session_sale_state(p_workspace_id, p_entitlement_id, p_invoice_id, p_until) s;
  if coalesce(v_over, 0) <= 0 then
    return;
  end if;
  for a in
    select x.source, x.use_id, x.booking_id, x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth
      from public.session_sale_allocations x
     where x.workspace_id = p_workspace_id
       and case when p_entitlement_id is not null then x.entitlement_id = p_entitlement_id
                else x.entitlement_id is null and x.invoice_id = p_invoice_id end
     group by x.source, x.use_id, x.booking_id, x.invoice_id, x.currency having sum(x.amount_minor) > 0
     order by max(x.ord) filter (where x.kind in ('use', 'moved')) desc
  loop
    exit when v_over <= 0;
    perform public.session_sale_row(p_workspace_id, a.source, p_entitlement_id, a.invoice_id, a.use_id, a.booking_id, 'refund',
                                    -least(a.worth, v_over), a.currency, a.basis, least(p_until, now()));
    v_over := v_over - least(a.worth, v_over);
  end loop;
end
$$;
comment on function public.session_sale_take_back(uuid, uuid, uuid, timestamptz) is 'Takes back from the newest uses what was credited beyond the unused part of a sale.';
revoke execute on function public.session_sale_take_back(uuid, uuid, uuid, timestamptz) from public, anon, authenticated;

-- A credit note that is voided puts back what credits took from the uses, the last taken first, as far as the sale has it.
create or replace function public.session_sale_put_back(p_workspace_id uuid, p_entitlement_id uuid, p_invoice_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_left bigint;
  a record;
begin
  select s.left_minor into v_left from public.session_sale_state(p_workspace_id, p_entitlement_id, p_invoice_id) s;
  for a in
    select x.source, x.use_id, x.booking_id, x.invoice_id, x.currency, max(x.basis) as basis,
           -sum(x.amount_minor) filter (where x.kind = 'refund')::bigint as taken
      from public.session_sale_allocations x
     where x.workspace_id = p_workspace_id
       and case when p_entitlement_id is not null then x.entitlement_id = p_entitlement_id
                else x.entitlement_id is null and x.invoice_id = p_invoice_id end
     group by x.source, x.use_id, x.booking_id, x.invoice_id, x.currency
    having sum(x.amount_minor) filter (where x.kind = 'refund') < 0 and not bool_or(x.kind = 'given_back')
     order by max(x.ord) filter (where x.kind = 'refund') desc
  loop
    exit when coalesce(v_left, 0) <= 0;
    perform public.session_sale_row(p_workspace_id, a.source, p_entitlement_id, a.invoice_id, a.use_id, a.booking_id, 'refund',
                                    least(a.taken, v_left), a.currency, a.basis);
    v_left := v_left - least(a.taken, v_left);
  end loop;
end
$$;
comment on function public.session_sale_put_back(uuid, uuid, uuid) is 'Puts back what a credit note took from the uses, once it is voided.';
revoke execute on function public.session_sale_put_back(uuid, uuid, uuid) from public, anon, authenticated;

-- An invoice for places: what is left of it over the places it is for, in the order of time. One place takes it whole.
-- A place that has its row is passed over; one that names an invoice already shared stands open.
create or replace function public.session_sale_places(p_workspace_id uuid, p_source text, p_invoice_id uuid, p_bookings uuid[], p_basis text,
                                                      p_until timestamptz default 'infinity')
returns void language plpgsql security definer set search_path = public as $$
declare
  v_before int := cardinality(p_bookings);
  v_there uuid[];
  v_booking uuid;
  v_left bigint;
  v_currency text;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_sale:' || p_invoice_id::text, 0));
  select array_agg(distinct a.booking_id) into v_there from public.session_sale_allocations a
   where a.workspace_id = p_workspace_id and a.invoice_id = p_invoice_id and a.entitlement_id is null;
  foreach v_booking in array p_bookings loop
    if v_there is null or v_booking <> all (v_there) then
      begin
        select s.left_minor, s.currency into v_left, v_currency from public.session_sale_state(p_workspace_id, null, p_invoice_id, p_until) s;
        perform public.session_sale_row(p_workspace_id, p_source, null, p_invoice_id, null, v_booking, 'use',
                                        case when v_left is null or v_there is not null then 0 else greatest(v_left, 0) / v_before end, v_currency,
                                        case when v_left is null or v_there is not null then 'open' else p_basis end);
      exception when raise_exception or integrity_constraint_violation or data_exception then
        perform public.session_sale_row(p_workspace_id, p_source, null, p_invoice_id, null, v_booking, 'use', 0, null, 'open');
      end;
    end if;
    v_before := v_before - 1;
  end loop;
end
$$;
comment on function public.session_sale_places(uuid, text, uuid, uuid[], text, timestamptz) is 'Writes what each place on an invoice takes of it.';
revoke execute on function public.session_sale_places(uuid, text, uuid, uuid[], text, timestamptz) from public, anon, authenticated;

-- The places an enrolment's invoice is for, in the order of time. An enrolment that has ended and kept its price is invoiced
-- for the places it had.
create or replace function public.session_enrolment_places(p_enrolment_id uuid)
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(b.id order by s.starts_at, b.id), '{}') from public.session_enrolments e
    join public.session_bookings b on b.enrolment_id = e.id and b.workspace_id = e.workspace_id
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where e.id = p_enrolment_id and (b.state <> 'cancelled' or e.state = 'cancelled') and b.paid_kind is null
$$;
comment on function public.session_enrolment_places(uuid) is 'The places the invoice of a course is for.';
revoke execute on function public.session_enrolment_places(uuid) from public, anon, authenticated;

-- ── what calls them ─────────────────────────────────────────────────────────────────────────────────────
-- A use of a pass, taken or given back, whichever command wrote it.
create or replace function public.session_sale_on_use()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_left int;
  a record;
begin
  -- the pass's lock, held by the command already: two uses never share a rest
  select e.sessions_left into v_left from public.session_entitlements e where e.id = new.entitlement_id for update;
  if tg_op = 'INSERT' then
    perform public.session_sale_use(new.id, v_left + new.units, 'sale');
    return null;
  end if;
  for a in select x.entitlement_id, x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth
             from public.session_sale_allocations x where x.workspace_id = new.workspace_id and x.use_id = new.id
            group by x.entitlement_id, x.invoice_id, x.currency loop
    begin
      perform public.session_sale_row(new.workspace_id, 'pass', a.entitlement_id, a.invoice_id, new.id, new.booking_id, 'given_back',
                                      -greatest(a.worth, 0), a.currency, a.basis);
    exception when raise_exception or integrity_constraint_violation or data_exception then
      -- the use is given back all the same; its row stands open, and the figure says so
      perform public.session_sale_row(new.workspace_id, 'pass', a.entitlement_id, a.invoice_id, new.id, new.booking_id, 'given_back', 0, a.currency, 'open');
    end;
  end loop;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the share of a use was not written: %', sqlerrm;
  return null;
end
$$;
comment on function public.session_sale_on_use() is 'Writes the share of a use of a pass, and takes it back with the use.';
revoke execute on function public.session_sale_on_use() from public, anon, authenticated;
create trigger session_sale_on_use_taken after insert on public.session_entitlement_uses
  for each row when (new.booking_id is not null and new.state = 'used') execute function public.session_sale_on_use();
create trigger session_sale_on_use_given_back after update of state on public.session_entitlement_uses
  for each row when (new.booking_id is not null and old.state = 'used' and new.state = 'given_back') execute function public.session_sale_on_use();

-- An invoice for a place, for a course or for an appointment, as soon as it stands with what it pays.
create or replace function public.session_sale_on_invoiced()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'session_bookings' then
    perform public.session_sale_places(new.workspace_id,
      case when (select s.origin from public.sessions s where s.id = new.session_id) = 'appointment' then 'appointment' else 'place' end,
      new.paid_ref, array[new.id], 'sale');
  elsif tg_table_name = 'session_enrolments' then
    perform public.session_sale_places(new.workspace_id, 'course', new.paid_ref, public.session_enrolment_places(new.id), 'sale');
  else
    perform public.session_sale_places(new.workspace_id, 'appointment', i.id, array[new.booking_id], 'sale')
       from unnest(array[new.invoice_id, new.remainder_invoice_id]) i(id) where i.id is not null;
  end if;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the worth of a place was not written: %', sqlerrm;
  return null;
end
$$;
comment on function public.session_sale_on_invoiced() is 'Shares an invoice for places among the classes it is for.';
revoke execute on function public.session_sale_on_invoiced() from public, anon, authenticated;
create trigger session_sale_on_place_invoiced after insert or update of paid_ref, paid_kind on public.session_bookings
  for each row when (new.paid_kind = 'invoice' and new.paid_ref is not null) execute function public.session_sale_on_invoiced();
create trigger session_sale_on_course_invoiced after insert or update of paid_ref, paid_kind on public.session_enrolments
  for each row when (new.paid_kind = 'invoice' and new.paid_ref is not null) execute function public.session_sale_on_invoiced();
create trigger session_sale_on_deposit after insert or update of remainder_invoice_id on public.session_deposits
  for each row execute function public.session_sale_on_invoiced();

-- A deposit carried to another time takes its share with it: what the old time still has goes to the new one.
create or replace function public.session_sale_on_deposit_moved()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  a record;
begin
  for a in select x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth from public.session_sale_allocations x
            where x.workspace_id = new.workspace_id and x.booking_id = old.booking_id and x.entitlement_id is null
              and x.invoice_id in (new.invoice_id, new.remainder_invoice_id)
            group by x.invoice_id, x.currency loop
    perform public.session_sale_row(new.workspace_id, 'appointment', null, a.invoice_id, null, old.booking_id, 'moved', -a.worth, a.currency, a.basis);
    perform public.session_sale_row(new.workspace_id, 'appointment', null, a.invoice_id, null, new.booking_id, 'moved', a.worth, a.currency, a.basis);
  end loop;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the worth of a deposit was not moved: %', sqlerrm;
  return null;
end
$$;
comment on function public.session_sale_on_deposit_moved() is 'Carries the share of a deposit to the time its appointment is moved to.';
revoke execute on function public.session_sale_on_deposit_moved() from public, anon, authenticated;
create trigger session_sale_on_deposit_moved after update of booking_id on public.session_deposits
  for each row when (old.booking_id is distinct from new.booking_id) execute function public.session_sale_on_deposit_moved();

-- What a called-off class of a course had goes back to the course: a credit comes out of that first.
create or replace function public.session_sale_called_off(p_session_id uuid, p_at timestamptz default now())
returns void language plpgsql security definer set search_path = public as $$
declare
  a record;
begin
  for a in select x.workspace_id, x.booking_id, x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth
             from public.session_sale_allocations x join public.sessions s on s.workspace_id = x.workspace_id and s.id = x.session_id
            where s.id = p_session_id and x.source = 'course'
            group by x.workspace_id, x.booking_id, x.invoice_id, x.currency having sum(x.amount_minor) > 0 order by x.booking_id loop
    perform public.session_sale_row(a.workspace_id, 'course', null, a.invoice_id, null, a.booking_id, 'given_back', -a.worth, a.currency, a.basis, p_at);
  end loop;
end
$$;
comment on function public.session_sale_called_off(uuid, timestamptz) is 'Gives the share of a called-off class back to the course it is of.';
revoke execute on function public.session_sale_called_off(uuid, timestamptz) from public, anon, authenticated;
create or replace function public.session_sale_on_called_off()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.session_sale_called_off(new.id);
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the share of a class called off was not given back: %', sqlerrm;
  return null;
end
$$;
comment on function public.session_sale_on_called_off() is 'Gives the share of a class back to its course when the business calls it off.';
revoke execute on function public.session_sale_on_called_off() from public, anon, authenticated;
create trigger session_sale_on_called_off after update of state on public.sessions
  for each row when (new.course_series_id is not null and new.state = 'cancelled' and old.state <> 'cancelled') execute function public.session_sale_on_called_off();

-- What a credit of an invoice, or the end of one, changes for the classes it paid for.
create or replace function public.session_sale_credited(p_workspace_id uuid, p_invoice_id uuid, p_put_back boolean default false, p_until timestamptz default 'infinity')
returns void language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  for v_id in select e.id from public.session_entitlements e
               where e.workspace_id = p_workspace_id and e.source_invoice_id = p_invoice_id order by e.id for update loop
    if p_put_back then
      perform public.session_sale_put_back(p_workspace_id, v_id, null);
    else
      perform public.session_sale_take_back(p_workspace_id, v_id, null, p_until);
    end if;
  end loop;
  perform pg_advisory_xact_lock(hashtextextended('session_sale:' || p_invoice_id::text, 0));
  if exists (select 1 from public.session_sale_allocations a
              where a.workspace_id = p_workspace_id and a.invoice_id = p_invoice_id and a.entitlement_id is null) then
    if p_put_back then
      perform public.session_sale_put_back(p_workspace_id, null, p_invoice_id);
    else
      perform public.session_sale_take_back(p_workspace_id, null, p_invoice_id, p_until);
    end if;
  end if;
end
$$;
comment on function public.session_sale_credited(uuid, uuid, boolean, timestamptz) is 'Carries what was credited on an invoice to the classes it paid for.';
revoke execute on function public.session_sale_credited(uuid, uuid, boolean, timestamptz) from public, anon, authenticated;

-- A credit note, an invoice or a credit note voided, a pass taken back at the counter.
create or replace function public.session_sale_on_credit()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'session_entitlements' then
    perform public.session_sale_take_back(new.workspace_id, new.id, null);
  else
    perform public.session_sale_credited(new.workspace_id, coalesce(new.credit_of_invoice_id, new.id),
                                         tg_op = 'UPDATE' and new.credit_of_invoice_id is not null);
  end if;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  -- what is left of the sale stays below nothing, and the figure says it is partial
  raise warning 'a credit was not taken from the classes it paid: %', sqlerrm;
  return null;
end
$$;
comment on function public.session_sale_on_credit() is 'Carries a credit to the classes the credited sale paid for.';
revoke execute on function public.session_sale_on_credit() from public, anon, authenticated;
create trigger session_sale_on_credit_note after insert on public.invoices
  for each row when (new.credit_of_invoice_id is not null) execute function public.session_sale_on_credit();
create trigger session_sale_on_void after update of voided_at on public.invoices
  for each row when (old.voided_at is null and new.voided_at is not null) execute function public.session_sale_on_credit();
create trigger session_sale_on_counter_back after update of state on public.session_entitlements
  for each row when (new.source_kind = 'counter' and old.state <> 'revoked' and new.state = 'revoked') execute function public.session_sale_on_credit();

-- ── the uses there were before these rows ───────────────────────────────────────────────────────────────
-- In the order of time, by the same functions, each use and each credit as the sale stood at its moment. What has its row
-- already is passed over, so a second run writes nothing.
create or replace function public.session_sales_earlier()
returns void language plpgsql security definer set search_path = public as $$
declare
  r record;
begin
  -- the invoices for places, each with the places it was written for
  perform public.session_sale_places(p.workspace_id, p.source, i.id, p.places, 'earlier', i.issued_at)
     from (select b.workspace_id, case when s.origin = 'appointment' then 'appointment' else 'place' end as source, b.paid_ref as invoice_id, array[b.id] as places
             from public.session_bookings b join public.sessions s on s.id = b.session_id where b.paid_kind = 'invoice'
           union all
           select e.workspace_id, 'course', e.paid_ref, public.session_enrolment_places(e.id) from public.session_enrolments e where e.paid_kind = 'invoice'
           union all
           select d.workspace_id, 'appointment', x.id, array[d.booking_id]
             from public.session_deposits d cross join unnest(array[d.invoice_id, d.remainder_invoice_id]) x(id)) p
     join public.invoices i on i.workspace_id = p.workspace_id and i.id = p.invoice_id
    where not exists (select 1 from public.session_sale_allocations a where a.workspace_id = p.workspace_id and a.invoice_id = i.id and a.entitlement_id is null);
  perform public.session_sale_called_off(s.id, s.starts_at)
     from public.sessions s where s.state = 'cancelled' and s.course_series_id is not null;
  for r in
    select * from (
      select u.created_datetime as at, 1 as step, u.id, u.workspace_id, null::uuid as invoice_id,
             (e.sessions_left + sum(u.units) over (partition by u.entitlement_id order by u.created_datetime desc, u.id desc))::int as before
        from public.session_entitlement_uses u join public.session_entitlements e on e.id = u.entitlement_id
       where u.booking_id is not null and u.state = 'used'
      union all
      select case when i.credit_of_invoice_id is null then i.voided_at else i.issued_at end, 2, i.id, i.workspace_id, coalesce(i.credit_of_invoice_id, i.id), null
        from public.invoices i
       where case when i.credit_of_invoice_id is null then i.voided_at is not null else i.voided_at is null end
         and (exists (select 1 from public.session_entitlements e where e.workspace_id = i.workspace_id and e.source_invoice_id = coalesce(i.credit_of_invoice_id, i.id))
              or exists (select 1 from public.session_sale_allocations a where a.workspace_id = i.workspace_id and a.invoice_id = coalesce(i.credit_of_invoice_id, i.id)))) x
     order by x.at, x.step, x.id
  loop
    if r.step = 2 then
      perform public.session_sale_credited(r.workspace_id, r.invoice_id, false, r.at);
    elsif not exists (select 1 from public.session_sale_allocations a where a.workspace_id = r.workspace_id and a.use_id = r.id) then
      perform public.session_sale_use(r.id, r.before, 'earlier', r.at);
    end if;
  end loop;
  -- the passes taken back at the counter: no document says when
  perform public.session_sale_take_back(e.workspace_id, e.id, null) from public.session_entitlements e where e.source_kind = 'counter' and e.state = 'revoked';
end
$$;
comment on function public.session_sales_earlier() is 'Works out the shares of the uses there were before the shares were kept.';
revoke execute on function public.session_sales_earlier() from public, anon, authenticated;
select public.session_sales_earlier();

-- ── what is not known yet ───────────────────────────────────────────────────────────────────────────────
-- Why what a class was worth is not complete; empty: it is, a worth of 0 included. to_pay: a place still to be paid;
-- not_invoiced: the rest of an appointment without its invoice; membership: a visit of a membership, which has no share;
-- unreadable: an amount nobody can say.
create or replace function public.session_worth_open(p_session_id uuid)
returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct r.reason order by r.reason), '{}')
    from public.sessions s join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
    left join public.session_deposits d on d.booking_id = b.id
    cross join lateral (
      select 'to_pay' as reason
       where b.state = 'held' or d.state = 'held' or public.session_place_open_minor(b.id) is not null
          or (s.origin = 'appointment' and s.offered_price_minor > 0 and d.id is null and b.state in ('booked', 'attended') and b.paid_kind is null)
          or exists (select 1 from public.session_enrolments e where e.id = b.enrolment_id and public.session_enrolment_open_minor(e.id) is not null)
      union all
      select 'not_invoiced' where d.state = 'paid' and d.outcome is null and s.offered_price_minor > d.amount_minor
      union all
      select 'membership' from public.session_entitlement_uses u join public.session_entitlements e on e.id = u.entitlement_id
       where u.booking_id = b.id and u.state = 'used' and e.product ->> 'sessions' is null
      union all
      select 'unreadable' from public.session_sale_allocations a where a.workspace_id = b.workspace_id and a.booking_id = b.id and a.basis = 'open') r
   where s.id = p_session_id
$$;
comment on function public.session_worth_open(uuid) is 'Why what a class was worth is not complete, or nothing when it is.';
revoke execute on function public.session_worth_open(uuid) from public, anon, authenticated;

-- ── the classes under one filter ────────────────────────────────────────────────────────────────────────
-- A teacher is named when they have customers enough in the whole period and under the filter that is asked, a service, a
-- room, a day or an hour. The others stand together. A filter by teacher is applied after that.
-- restates 1367
create or replace function public.session_kpi_scope(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_filter_by text, p_filter_value text)
returns table (session_id uuid, service_id uuid, room_id uuid, starts_at timestamptz, ends_at timestamptz, weekday int, hour int,
               teachers uuid[], teacher_keys text[], offered int, taken int, came int, not_come int, attendance_open int,
               late_not_refilled int, waiting int)
language sql stable security definer set search_path = public as $$
  with f as materialized (
    select x.*, p_filter_by is null or p_filter_by = 'practitioner'
             or p_filter_value is not distinct from case p_filter_by when 'service' then x.service_id::text
                                                                     when 'room' then coalesce(x.room_id::text, 'none')
                                                                     when 'weekday' then x.weekday::text
                                                                     when 'hour' then x.hour::text end as asked
      from public.session_kpi_facts(p_workspace_id, p_from, p_to) x
  ), rule as (
    select (public.kpi_registry() #>> '{sessions.fill_rate,min_cohort}')::int as smallest
  ), customers as (
    -- one ranking for two groups of classes: all of the period, and those under the filter
    select g.asked, t.id as teacher, p.id as person
      from (values (false), (true)) g(asked) join f on f.asked or not g.asked
      cross join unnest(f.teachers) t(id) left join lateral unnest(f.people) p(id) on true
  ), ranked as (
    select c.asked, c.teacher, count(distinct c.person) as people,
           row_number() over (partition by c.asked order by count(distinct c.person), c.teacher) as n
      from customers c group by c.asked, c.teacher
  ), few as (
    select r.asked, count(*) filter (where r.people < rule.smallest) as n, count(*) as teachers from rule cross join ranked r group by r.asked
  ), together as (
    -- how many of the smallest stand as "others": none, or at least two with enough customers between them, or everybody
    select few.asked, case when few.n = 0 then 0 else coalesce((
             select min(r.n) from ranked r where r.asked = few.asked and r.n >= few.n
                and (select count(distinct c.person) from customers c join ranked q on q.asked = c.asked and q.teacher = c.teacher
                      where c.asked = few.asked and q.n <= r.n) >= rule.smallest),
             few.teachers) end as n
      from few cross join rule
  ), others as (
    -- a teacher is named only where both groups allow it
    select distinct r.teacher from ranked r join together t on t.asked = r.asked where r.n <= t.n
  ), named as (
    select f.*, coalesce((select array_agg(distinct case when o.teacher is null then t.id::text else 'others' end)
                            from unnest(f.teachers) t(id) left join others o on o.teacher = t.id), array['none']) as teacher_keys
      from f where f.asked
  )
  select n.session_id, n.service_id, n.room_id, n.starts_at, n.ends_at, n.weekday, n.hour, n.teachers, n.teacher_keys,
         n.offered, n.taken, n.came, n.not_come, n.attendance_open, n.late_not_refilled, n.waiting
    from named n
   where p_filter_by is distinct from 'practitioner' or p_filter_value = any (n.teacher_keys)
$$;
comment on function public.session_kpi_scope(uuid, timestamptz, timestamptz, text, text) is
  'The classes held in the period under one filter; teachers with too few customers among them stand together as "others".';
revoke execute on function public.session_kpi_scope(uuid, timestamptz, timestamptz, text, text) from public, anon, authenticated;

-- A year of classes counts its bookings once, not once for each class.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.session_kpi_facts(uuid, timestamptz, timestamptz)'::regprocedure),
    $o$    cross join lateral (
      select count(*) filter (where b.part = 'standing')::int as standing,$o$,
    $n$    join (
      select x.id as session_id, count(*) filter (where b.part = 'standing')::int as standing,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$        from booked b where b.session_id = h.id) c$o$,
    $n$        from held x left join booked b on b.session_id = x.id group by x.id) c on c.session_id = h.id$n$);
  if v_def is null then raise exception 'session_kpi_facts is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- kpi_sessions asks whether everybody stands among the others of the answer it has made, under the filter it was given.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.kpi_sessions(uuid, timestamptz, timestamptz, text, text, text)'::regprocedure),
    $o$if public.session_kpi_withheld(p_workspace_id, p_from, p_to, 'practitioner', 'others') then$o$,
    $n$if not exists (select 1 from jsonb_array_elements(v_parts) p where p ->> 'key' <> 'none') then$n$);
  if v_def is null then raise exception 'kpi_sessions is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── one row per amount ──────────────────────────────────────────────────────────────────────────────────
-- Every figure and every list reads this and nothing else. It starts from what has its day in the period (a document, a
-- payment, money paid back, a class) and asks each for its sale, never the other way round: the sales of the years before
-- are not read. session_ids are the classes the sale was made for, where it names them; a pass and a membership name none.
-- open: the amount could not be worked out. sale: the pass, the invoice for places or the line at the counter; own: the
-- document that sold it, not one that credits it.
create or replace function public.session_sale_facts(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table (measure text, ref uuid, at timestamptz, kind text, amount_minor bigint, currency text, session_ids uuid[], number text, open boolean, sale uuid, own boolean)
language sql stable security definer set search_path = public as $$
  with documents as materialized (
    -- each with the invoice of its sale and the document it is a part of; a part of a document is money
    select 'invoiced' as measure, i.id as ref, i.id as document, coalesce(i.credit_of_invoice_id, i.id) as invoice_id, i.issued_at as at, null::numeric as part
      from public.invoices i
     where i.workspace_id = p_workspace_id and i.issued_at >= p_from and i.issued_at < p_to and i.voided_at is null
    union all
    select 'received', mp.id, mp.invoice_id, mp.invoice_id, mp.matched_at, mp.amount_cents
      from public.invoice_match_payments mp
      join public.invoices i on i.workspace_id = mp.workspace_id and i.id = mp.invoice_id and i.credit_of_invoice_id is null
     where mp.workspace_id = p_workspace_id and mp.matched_at >= p_from and mp.matched_at < p_to
    union all
    -- a payment of an invoice that gathers others belongs to those, each by its amount
    select 'received', mp.id, g.id, coalesce(g.credit_of_invoice_id, g.id), mp.matched_at, mp.amount_cents::numeric * g.total_cents / s.total_cents
      from public.invoice_match_payments mp
      join public.invoices s on s.workspace_id = mp.workspace_id and s.id = mp.invoice_id and s.kind = 'settlement' and s.total_cents <> 0
      join public.invoices g on g.workspace_id = s.workspace_id and g.settled_by_invoice_id = s.id
     where mp.workspace_id = p_workspace_id and mp.matched_at >= p_from and mp.matched_at < p_to
    union all
    -- money paid back on a credit note; what is kept for the next invoice was not paid back
    select 'received', r.id, c.id, c.credit_of_invoice_id, r.paid_at, -r.amount_cents
      from public.credit_note_refunds r
      join public.invoices c on c.workspace_id = r.workspace_id and c.id = r.invoice_id and c.credit_of_invoice_id is not null and c.voided_at is null
     where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.way is distinct from 'credit' and r.paid_at >= p_from and r.paid_at < p_to
  ), sold as materialized (
    -- the sales these are of: a pass by its line, an invoice for places whole
    select e.source_invoice_id as invoice_id, e.id as sale, e.source_line_id::text as line_id,
           case when e.product ->> 'sessions' is null then 'membership' else 'pass' end as kind,
           -- a pass for one session, bought for one place, is a sale of that class
           case when pp.session_id is not null then array[pp.session_id] end as session_ids
      from public.session_entitlements e
      left join public.session_place_purchases pp on pp.entitlement_id = e.id and e.product ->> 'sessions' = '1'
     where e.workspace_id = p_workspace_id and e.source_kind = 'sale' and e.source_invoice_id in (select d.invoice_id from documents d)
    union all
    -- the class it was sold for, wherever the place was moved to afterwards
    select a.invoice_id, a.invoice_id, null, min(a.source), array_agg(distinct a.session_id)
      from public.session_sale_allocations a
     where a.workspace_id = p_workspace_id and a.entitlement_id is null and a.kind = 'use' and a.invoice_id in (select d.invoice_id from documents d)
     group by a.invoice_id
  ), lined as materialized (
    select s.*, i.total_cents::numeric as total, upper(i.currency) as currency,
           case when s.line_id is null then i.total_cents::bigint
                else (select public.session_sale_minor(l #>> '{commercial,amounts,gross_minor}') from jsonb_array_elements(i.lines) l
                       where l #>> '{commercial,line_id}' = s.line_id limit 1) end as line_minor
      from sold s join public.invoices i on i.workspace_id = p_workspace_id and i.id = s.invoice_id and i.voided_at is null
  ), written as (
    select d.measure, d.ref, d.at, l.kind, l.currency, l.session_ids, x.number, l.sale, d.part, x.id = l.invoice_id as own, x.total_cents::numeric as total,
           case when x.id = l.invoice_id then l.line_minor
                when l.line_id is not null and jsonb_path_exists(x.lines, '$[*].commercial.credits_line_id')
                  then (select coalesce(sum(public.session_sale_minor(c #>> '{commercial,amounts,gross_minor}')), 0)::bigint from jsonb_array_elements(x.lines) c
                         where c #>> '{commercial,credits_line_id}' = l.line_id)
                else round(x.total_cents::numeric * l.line_minor / nullif(l.total, 0))::bigint end as minor
      from documents d join lined l on l.invoice_id = d.invoice_id join public.invoices x on x.workspace_id = p_workspace_id and x.id = d.document
  )
  select w.measure, w.ref, w.at, w.kind, case when w.part is null then w.minor else round(w.part * w.minor / nullif(w.total, 0))::bigint end,
         w.currency, w.session_ids, w.number, w.part is null and w.own and w.minor is null, w.sale, w.own
    from written w
  union all
  -- the counter's sale and its corrections, line by line; it is paid where it is sold
  select m.measure, l.id, r.finalized_at, h.kind, case when r.kind = 'correction' then -l.gross_minor else l.gross_minor end, upper(r.currency),
         null, r.number, false, coalesce(l.corrects_line_id, l.id), r.kind <> 'correction'
    from public.counter_receipts r
    join public.counter_receipt_lines l on l.workspace_id = r.workspace_id and l.receipt_id = r.id
    join lateral (select case when e.product ->> 'sessions' is null then 'membership' else 'pass' end as kind from public.session_entitlements e
                   where e.workspace_id = r.workspace_id and e.source_kind = 'counter' and e.source_line_id = coalesce(l.corrects_line_id, l.id) limit 1) h on true
    cross join unnest(array['invoiced', 'received']) m(measure)
   where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= p_from and r.finalized_at < p_to
  union all
  -- the worth counts on the day of the class, a counter-row never before it was written
  select 'value', v.id, v.at, v.source, v.amount_minor, v.currency, array[v.session_id], null, v.basis = 'open', null, null
    from (select a.*, s.starts_at as at, s.state, s.ends_at from public.sessions s
            join public.session_sale_allocations a on a.workspace_id = s.workspace_id and a.session_id = s.id
           where s.workspace_id = p_workspace_id and s.starts_at >= p_from and s.starts_at < p_to and (a.kind = 'use' or a.written_at <= s.starts_at)
          union all
          select a.*, a.written_at, s.state, s.ends_at from public.session_sale_allocations a
            join public.sessions s on s.workspace_id = a.workspace_id and s.id = a.session_id
           where a.workspace_id = p_workspace_id and a.kind <> 'use' and a.written_at >= p_from and a.written_at < p_to and s.starts_at < a.written_at) v
   where v.state = 'completed' or (v.state = 'scheduled' and v.ends_at <= now())
$$;
comment on function public.session_sale_facts(uuid, timestamptz, timestamptz) is
  'What was invoiced and received for classes and what those held were worth in a period, one row per document, payment and share.';
revoke execute on function public.session_sale_facts(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- What the classes over by p_to took of one sale. What is left of a past period is then the same whenever it is read.
create or replace function public.session_sale_used(p_workspace_id uuid, p_sale uuid, p_to timestamptz)
returns bigint language sql stable security definer set search_path = public as $$
  select coalesce(sum(a.amount_minor), 0)::bigint
    from (select x.session_id, x.kind, x.written_at, x.amount_minor from public.session_sale_allocations x
           where x.workspace_id = p_workspace_id and x.entitlement_id = p_sale
          union all
          select x.session_id, x.kind, x.written_at, x.amount_minor from public.session_sale_allocations x
           where x.workspace_id = p_workspace_id and x.invoice_id = p_sale and x.entitlement_id is null
          union all
          select x.session_id, x.kind, x.written_at, x.amount_minor from public.session_entitlements e
            join public.session_sale_allocations x on x.workspace_id = e.workspace_id and x.entitlement_id = e.id
           where e.workspace_id = p_workspace_id and e.source_kind = 'counter' and e.source_line_id = p_sale) a
    join public.sessions s on s.workspace_id = p_workspace_id and s.id = a.session_id
   where s.ends_at <= now() and case when a.kind = 'use' then s.starts_at else greatest(s.starts_at, a.written_at) end < p_to
$$;
comment on function public.session_sale_used(uuid, uuid, timestamptz) is 'What the classes over by a moment took of one sale.';
revoke execute on function public.session_sale_used(uuid, uuid, timestamptz) from public, anon, authenticated;

-- What a class stands under, by its service, its room, its day of the week or its hour.
create or replace function public.session_class_key(p_by text, p_service_id uuid, p_room_id uuid, p_local_start timestamp)
returns text language sql immutable set search_path = public as $$
  select case p_by when 'service' then p_service_id::text
                   when 'room' then coalesce(p_room_id::text, 'none')
                   when 'weekday' then extract(isodow from p_local_start)::int::text
                   when 'hour' then extract(hour from p_local_start)::int::text end
$$;
comment on function public.session_class_key(text, uuid, uuid, timestamp) is 'The key of a class under a cut or a filter that is not the teacher.';
revoke execute on function public.session_class_key(text, uuid, uuid, timestamp) from public, anon, authenticated;

-- The amounts under one filter, with the key each stands under in one cut. An amount for several classes has a key only
-- where they all share it. Teachers are named as session_kpi_scope names them under the same filter; every other one is
-- "others". A filter by teacher is applied to these names.
create or replace function public.session_sale_scope(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_by text,
                                                     p_filter_by text default null, p_filter_value text default null)
returns table (measure text, ref uuid, at timestamptz, kind text, amount_minor bigint, currency text, session_ids uuid[], number text, open boolean, sale uuid, own boolean, keys text[])
language sql stable security definer set search_path = public as $$
  with named as materialized (
    select distinct k.key
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, nullif(p_filter_by, 'practitioner'),
                                    case when p_filter_by <> 'practitioner' then p_filter_value end) s
     cross join unnest(s.teacher_keys) k(key) where 'practitioner' in (p_by, p_filter_by)
  ), facts as materialized (
    select x.*, row_number() over () as n from public.session_sale_facts(p_workspace_id, p_from, p_to) x
  ), classes as materialized (
    select s.id, t.keys as teachers, public.session_class_key(p_by, s.service_id, s.room_id, l.at) as cut_key,
           public.session_class_key(p_filter_by, s.service_id, s.room_id, l.at) as filter_key
      from public.sessions s join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC') as at) l
      cross join lateral (select coalesce(array_agg(distinct coalesce(n.key, 'others')), array['none']) as keys
                            from public.session_given_by(s.id) g left join named n on n.key = g.practitioner_id::text
                           where 'practitioner' in (p_by, p_filter_by)) t
     where (p_by is not null or p_filter_by is not null)
       and s.workspace_id = p_workspace_id and s.id in (select unnest(f.session_ids) from facts f)
  ), keys as (
    select f.n, case when count(distinct c.teachers) = 1 then min(c.teachers) end as teachers,
           case when count(distinct c.cut_key) = 1 then min(c.cut_key) end as cut_key,
           case when count(distinct c.filter_key) = 1 then min(c.filter_key) end as filter_key
      from facts f cross join unnest(f.session_ids) i(id) join classes c on c.id = i.id group by f.n
  ), keyed as (
    select f.*, coalesce(k.teachers, array['not_allocated']) as teachers, coalesce(k.cut_key, 'not_allocated') as cut_key,
           coalesce(k.filter_key, 'not_allocated') as filter_key
      from facts f left join keys k on k.n = f.n
  )
  select k.measure, k.ref, k.at, k.kind, k.amount_minor, k.currency, k.session_ids, k.number, k.open, k.sale, k.own,
         case when p_by = 'practitioner' then k.teachers when p_by is not null then array[k.cut_key] end
    from keyed k
   where p_filter_by is null
      or case when p_filter_by = 'practitioner' then p_filter_value = any (k.teachers) else p_filter_value = k.filter_key end
$$;
comment on function public.session_sale_scope(uuid, timestamptz, timestamptz, text, text, text) is
  'The amounts of the classes under one filter, with what each stands under: a service, a room, a day, an hour, a teacher, or not allocated.';
revoke execute on function public.session_sale_scope(uuid, timestamptz, timestamptz, text, text, text) from public, anon, authenticated;

-- ── who may ask ─────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.require_session_sales(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_cut text, p_filter_by text, p_filter_value text)
returns void language plpgsql stable security definer set search_path = public as $$
declare
  c_dimensions constant text[] := array['service', 'room', 'weekday', 'hour', 'practitioner'];
  v_month constant text := to_char(now(), 'YYYY-MM');
  v_days constant int := (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int;
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.' || k, v_month, v_month)
     from unnest(array['sales_invoiced', 'sales_received', 'value']) k;
  perform public.require_class_figure(p_workspace_id, 'sessions.value');
  if 'practitioner' in (coalesce(p_cut, ''), coalesce(p_filter_by, ''))
     and public.has_permission(p_workspace_id, 'viewPersonalData') is not true then
    perform public.refuse('DKN01', null, 'the figures of a teacher ask for the right to the people');
  end if;
  if p_from is null or p_to is null or p_to <= p_from
     or p_cut <> all (c_dimensions) or p_filter_by <> all (c_dimensions) or (p_filter_by is null) <> (p_filter_value is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'the amounts of the classes ask for a period, a cut and a filter that exist');
  end if;
  if p_to - p_from > make_interval(days => v_days) then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'span', 'max', v_days), 'the period is too long');
  end if;
end
$$;
comment on function public.require_session_sales(uuid, timestamptz, timestamptz, text, text, text) is
  'Refuses a question on the amounts of the classes: the reader''s rights, the functions of the business, the period, the cut and the filter.';
revoke execute on function public.require_session_sales(uuid, timestamptz, timestamptz, text, text, text) from public, anon, authenticated;

-- Whether the teachers may be told apart under the filter that is asked: those put together as "others" need as many
-- customers as the registry says, and so does a teacher or the others when the filter names them.
create or replace function public.session_sale_withheld(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_filter_by text, p_filter_value text)
returns boolean language sql stable security definer set search_path = public as $$
  with others as (
    select s.session_ids
      from public.session_sale_scope(p_workspace_id, p_from, p_to, 'practitioner', nullif(p_filter_by, 'practitioner'),
                                     case when p_filter_by <> 'practitioner' then p_filter_value end) s
     where 'others' = any (s.keys)
  )
  select (exists (select 1 from others) and (
            select count(distinct b.member_id) from public.session_bookings b
             where b.workspace_id = p_workspace_id and b.session_id in (select unnest(o.session_ids) from others o)
               and b.state in ('booked', 'attended', 'no_show')) < (public.kpi_registry() #>> '{sessions.value,min_cohort}')::int)
      or (p_filter_by is not distinct from 'practitioner'
          and public.session_kpi_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value))
$$;
comment on function public.session_sale_withheld(uuid, timestamptz, timestamptz, text, text) is
  'Whether the amounts of single teachers are withheld under a filter because a group is too small.';
revoke execute on function public.session_sale_withheld(uuid, timestamptz, timestamptz, text, text) from public, anon, authenticated;

-- ── the figures ─────────────────────────────────────────────────────────────────────────────────────────
-- One answer per currency. received: less what was paid back. not_used: what the classes over by the end of the period have
-- left of the sales invoiced in it, a pass, a course or a place alike; not_allocated: invoiced for
-- memberships and passes without a number of sessions, which no class can carry.
create or replace function public.kpi_session_sales(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_cut text default null,
                                                    p_filter_by text default null, p_filter_value text default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_answer jsonb;
  v_currencies jsonb;
  v_open bigint;
  v_overlap boolean;
  v_reasons text[] := '{}';
begin
  perform public.require_session_sales(p_workspace_id, p_from, p_to, p_cut, p_filter_by, p_filter_value);
  v_answer := jsonb_build_object(
    'kpi', 'sessions.sales', 'version', 1, 'from', p_from, 'to', p_to,
    'timezone', (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = p_workspace_id),
    'cut', p_cut, 'filter_by', p_filter_by, 'filter_value', p_filter_value, 'computed_at', now());
  if 'practitioner' in (coalesce(p_cut, ''), coalesce(p_filter_by, ''))
     and public.session_sale_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) then
    return v_answer || '{"currencies": [], "parts_overlap": false, "quality": ["unavailable"], "reasons": ["group_too_small"]}'::jsonb;
  end if;
  with f as materialized (
    select s.*, s.keys as cut_keys from public.session_sale_scope(p_workspace_id, p_from, p_to, p_cut, p_filter_by, p_filter_value) s
  ), parts as (
    select f.currency, k.key,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'invoiced'), 0) as invoiced,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'received'), 0) as received,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'value'), 0) as value
      from f cross join unnest(f.cut_keys) k(key) group by f.currency, k.key
  ), named as (
    select p.*, case p_cut
             when 'service' then (select v.name from public.services v where v.workspace_id = p_workspace_id and v.id::text = p.key)
             when 'room' then (select r.name from public.session_rooms r where r.workspace_id = p_workspace_id and r.id::text = p.key)
             when 'practitioner' then (select t.display_name from public.session_practitioners t where t.workspace_id = p_workspace_id and t.id::text = p.key)
           end as name from parts p
  ), rest as (
    -- the sales whose own document falls into the period: less their credits in it, less what the classes over by its end took
    select x.currency, sum(greatest(x.left_minor, 0)) as left_minor, bool_or(x.left_minor < 0) as short
      from (select f.currency, sum(f.amount_minor) - public.session_sale_used(p_workspace_id, f.sale, p_to) as left_minor
              from f where f.measure = 'invoiced' and f.kind <> 'membership' group by f.currency, f.sale having bool_or(f.own)) x
     group by x.currency
  ), whole as (
    select f.currency, coalesce(sum(f.amount_minor) filter (where f.measure = 'invoiced'), 0) as invoiced,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'received'), 0) as received,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'value'), 0) as value,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'invoiced' and f.kind = 'membership'), 0) as membership
      from f group by f.currency
  )
  select coalesce(jsonb_agg(jsonb_build_object('currency', w.currency, 'invoiced_minor', w.invoiced, 'received_minor', w.received,
             'value_minor', w.value, 'not_used_minor', coalesce(r.left_minor, 0), 'not_allocated_minor', w.membership,
             'parts', (select coalesce(jsonb_agg(jsonb_build_object('key', n.key, 'name', coalesce(n.name, ''), 'invoiced_minor', n.invoiced,
                                                  'received_minor', n.received, 'value_minor', n.value)
                                        order by n.key = 'not_allocated', case when n.key ~ '^[0-9]{1,2}$' then n.key::int end, n.name nulls last, n.key), '[]'::jsonb)
                         from named n where n.currency = w.currency)) order by w.currency), '[]'::jsonb),
         (select count(*) from f where f.open) + count(*) filter (where r.short),
         p_cut is not distinct from 'practitioner' and exists (select 1 from f where cardinality(f.cut_keys) > 1)
    into v_currencies, v_open, v_overlap
    from whole w left join rest r on r.currency = w.currency;
  if v_open > 0 then
    v_reasons := v_reasons || 'worth_open'::text;
  end if;
  if p_to > now() then
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  return v_answer || jsonb_build_object('currencies', v_currencies, 'parts_overlap', v_overlap,
    'quality', case when v_currencies = '[]'::jsonb then '["not_applicable"]'::jsonb when cardinality(v_reasons) > 0 then '["partial"]'::jsonb else '[]'::jsonb end,
    'reasons', case when v_currencies = '[]'::jsonb then '["nothing_sold"]'::jsonb else to_jsonb(v_reasons) end);
end
$$;
comment on function public.kpi_session_sales(uuid, timestamptz, timestamptz, text, text, text) is
  'What was invoiced and received for classes in an exact period and what those held were worth, whole or by service, room, day of the week, hour or teacher.';
revoke execute on function public.kpi_session_sales(uuid, timestamptz, timestamptz, text, text, text) from public, anon;
grant execute on function public.kpi_session_sales(uuid, timestamptz, timestamptz, text, text, text) to authenticated;

-- ── the rows behind an amount ───────────────────────────────────────────────────────────────────────────
-- Page by page, and no customer in them. What the classes were worth is read class by class by whoever may read the people,
-- and withheld where the teachers are;
-- a class of a teacher who stands among the others has its service, its day and its amount (day_only), after the named
-- classes of its day. Documents and payments have their number for whoever reads the finances, and the class for whoever
-- may read the people.
create or replace function public.kpi_session_sale_rows_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_measure text,
                                                           p_filter_by text default null, p_filter_value text default null,
                                                           p_after int default 0, p_limit int default 100)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_limit int := least(greatest(coalesce(p_limit, 100), 1), 200);
  v_after int := greatest(coalesce(p_after, 0), 0);
  v_people boolean;
  v_zone text := (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = p_workspace_id);
begin
  perform public.require_session_sales(p_workspace_id, p_from, p_to, null, p_filter_by, p_filter_value);
  if coalesce(p_measure, '') not in ('invoiced', 'received', 'value') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'the rows are of what was invoiced, received or worth');
  end if;
  v_people := coalesce(public.has_permission(p_workspace_id, 'viewPersonalData'), false);
  if p_measure = 'value' and not v_people then
    perform public.refuse('DKN01', null, 'what each class was worth asks for the right to the people');
  end if;
  if (p_measure = 'value' or p_filter_by is not distinct from 'practitioner')
     and public.session_sale_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) then
    return '{"rows": [], "next": null, "withheld": true}'::jsonb;
  end if;
  return (
    with page as (
      select s.*, o.among, d.shown, row_number() over (order by d.sorted, o.among, d.shown, s.ref, s.kind, s.sale) as n
        from public.session_sale_scope(p_workspace_id, p_from, p_to, case when v_people then 'practitioner' end, p_filter_by, p_filter_value) s
        cross join lateral (select 'others' = any (coalesce(s.keys, '{}')) as among) o
        cross join lateral (select date_trunc('day', s.at at time zone v_zone) at time zone v_zone as day) l
        cross join lateral (select case when p_measure = 'value' then l.day else s.at end as sorted,
                                   case when p_measure = 'value' and o.among then l.day else s.at end as shown) d
       where s.measure = p_measure
       order by d.sorted, o.among, d.shown, s.ref, s.kind, s.sale offset v_after limit v_limit + 1
    )
    select jsonb_build_object('withheld', false, 'next', case when count(*) > v_limit then v_after + v_limit end,
      'rows', coalesce(jsonb_agg(jsonb_build_object('at', p.shown, 'kind', p.kind, 'amount_minor', p.amount_minor, 'currency', p.currency,
                'number', p.number, 'open', p.open, 'day_only', p_measure = 'value' and p.among, 'session_id', case when v_people and not p.among then x.id end, 'service', coalesce(v.name, '')) order by p.n)
                filter (where p.n <= v_after + v_limit), '[]'::jsonb))
      from page p
      left join public.sessions x on x.workspace_id = p_workspace_id and cardinality(p.session_ids) = 1 and x.id = p.session_ids[1]
      left join public.services v on v.workspace_id = p_workspace_id and v.id = x.service_id);
end
$$;
comment on function public.kpi_session_sale_rows_v1(uuid, timestamptz, timestamptz, text, text, text, int, int) is
  'The documents, payments and shares behind the amounts of kpi_session_sales, page by page.';
revoke execute on function public.kpi_session_sale_rows_v1(uuid, timestamptz, timestamptz, text, text, text, int, int) from public, anon;
grant execute on function public.kpi_session_sale_rows_v1(uuid, timestamptz, timestamptz, text, text, text, int, int) to authenticated;

-- ── the registry, and through the batch ─────────────────────────────────────────────────────────────────
-- restates 1367: three more figures
create or replace function public.kpi_registry()
returns jsonb language sql immutable set search_path = public as $$
  select '{"capacity.seat_utilisation":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"reservation_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"finance.invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.collected":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.ap_outstanding":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.member_reimbursements_due":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.pending_reviews":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.recorded_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_reported_paid","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.operating_costs":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.acquisitions":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.recorded_contribution":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.book_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"book_value_period","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.contribution_after_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.unbilled_commitments":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"occurrence_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.cost_allocation":{"version":2,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.forecast_outflows":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"people.active_memberships_current":{"version":2,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sales.overdue_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"operations.pending_actions_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sessions.places_booked_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"sessions.passes_ending":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","manageServices"]},"sessions.fill_rate":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.attendance":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.no_shows":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.late_cancellations":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.waiting_length":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.sales_invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"],"min_cohort":5},"sessions.sales_received":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"],"min_cohort":5},"sessions.value":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"financial","permissions":["viewAnalytics","viewFinances"],"min_cohort":5},"customers.payment_behaviour":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.dunning_load":{"version":1,"unit":"count","aggregation":"sum","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.credit_and_writeoff":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.concentration":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.category_spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.payment_punctuality":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"payable_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.billing_lag":{"version":1,"unit":"days","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.delivery":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_kind":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_service":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.room_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.unit_prices":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.product_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.vendor_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_inflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_unallocated":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.counter_today":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_quotes":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.open_payables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sessions.appointments_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"stock.below_minimum":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewStock"]}}'::jsonb;
$$;
revoke execute on function public.kpi_registry() from public, anon;
grant execute on function public.kpi_registry() to authenticated;

do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.bi_query_batch_v1(uuid, jsonb)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$"sessions.waiting_length": "kpi_sessions"$o$, $n$"sessions.waiting_length": "kpi_sessions",
    "sessions.sales_invoiced": "kpi_session_sales",
    "sessions.sales_received": "kpi_session_sales",
    "sessions.value": "kpi_session_sales"$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$e ->> 'function' = 'kpi_sessions'$o$, $n$e ->> 'function' in ('kpi_sessions', 'kpi_session_sales')$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$        when 'kpi_sessions' then$o$, $n$        when 'kpi_session_sales' then
          v_res := public.kpi_session_sales(
            p_workspace_id, (r ->> 'from')::timestamptz, (r ->> 'to')::timestamptz, nullif(r ->> 'cut', ''),
            nullif(r ->> 'filter_by', ''), nullif(r ->> 'filter_value', ''));
        when 'kpi_sessions' then$n$);
  if v_def is null then raise exception 'bi_query_batch_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1370);
