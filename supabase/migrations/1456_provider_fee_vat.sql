-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release reads the check of a period as before: the fees stand beside what it knows, and the books it
-- exports follow the new rule because the server posts them)
--
-- The fee of a payment provider follows the VAT of the business.
--
--   * The status of the business on the day of the fee decides whether there is VAT at all. workspaces.vat_regime holds only
--     today's status, so from here on each change is kept with the day it began.
--   * What the business says about a provider decides how the VAT is posted: a service from abroad whose VAT the business owes
--     (as before), VAT on the provider's invoice and contained in the fee, or no VAT. A provider without a choice is posted as
--     a service from abroad and named in the check of the period.
--   * A fee in another currency is still not posted; the check of the period now says so.
--   * A month closed or handed out before this file keeps its posting.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── the days that keep their posting ───────────────────────────────────────────────────────────────────────────────
-- Inside the condition, so that running this again never marks a period or a file made since.
do $do$
begin
  if not exists (select 1 from information_schema.columns c
                  where c.table_schema = 'public' and c.table_name = 'book_periods' and c.column_name = 'fee_vat_always') then
    -- audience: all row readers (how the fees of a closed period were posted is as readable as the period)
    alter table public.book_periods add column fee_vat_always boolean not null default false;
    -- audience: all row readers (the same for the days of a file)
    alter table public.book_exports add column fee_vat_always boolean not null default false;
    -- The stamp of the system columns rests meanwhile: nobody changed these rows.
    alter table public.book_periods disable trigger zz_system_columns_stamp;
    alter table public.book_exports disable trigger zz_system_columns_stamp;
    update public.book_periods set fee_vat_always = true where reopened_at is null;
    update public.book_exports set fee_vat_always = true;
    alter table public.book_periods enable trigger zz_system_columns_stamp;
    alter table public.book_exports enable trigger zz_system_columns_stamp;
  end if;
end;
$do$;
comment on column public.book_periods.fee_vat_always is
  'Closed while the fee of a payment provider was always posted with VAT owed and deducted: its days keep that posting.';
comment on column public.book_exports.fee_vat_always is
  'Handed out while the fee of a payment provider was always posted with VAT owed and deducted: its days keep that posting.';

-- The last day a file holds figures of: the end of its days, or the day it was made when that came first, as with a file of
-- the whole year made in March.
create or replace function public.book_file_last_day(p_file public.book_exports)
returns date language sql stable security definer set search_path = public as $$
  select least(p_file.period_to, (p_file.exported_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date)
    from public.workspaces w where w.id = p_file.workspace_id
$$;
revoke execute on function public.book_file_last_day(public.book_exports) from public, anon, authenticated;

-- The days whose provider fees keep the posting of the time before, closed periods and files together. A period opened
-- again later counts too: its figures were handed out.
create or replace function public.provider_fee_days_kept(p_workspace_id uuid)
returns datemultirange language sql stable security definer set search_path = public as $$
  select coalesce(range_agg(daterange(x.period_from, x.period_to, '[]')), '{}')
    from (select bp.period_from, bp.period_to from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.fee_vat_always
          union all
          select be.period_from, public.book_file_last_day(be) from public.book_exports be
           where be.workspace_id = p_workspace_id and be.fee_vat_always and be.period_from <= public.book_file_last_day(be)) x
$$;
revoke execute on function public.provider_fee_days_kept(uuid) from public, anon, authenticated;

-- ── the VAT status of the business, by the day ─────────────────────────────────────────────────────────────────────
-- A business that never changed its status has no row: what stands in workspaces counts for every day.
create table public.workspace_vat_statuses (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  vat_regime text not null,
  valid_from date not null,
  unique (workspace_id, valid_from)
);
select public.ensure_system_columns('workspace_vat_statuses');
select public.ensure_table_guards('public.workspace_vat_statuses', array['viewFinances', 'manageBilling'], null);
comment on table public.workspace_vat_statuses is
  'The VAT status of a business with the day it began, written when workspaces.vat_regime changes; the first row stands for all days before the first change.';

-- Keeps the new VAT status of a business with the business's own day. The first change also keeps what stood there before,
-- for every earlier day; a second change on the same day replaces the first. A day that is already closed keeps its
-- status: the new one then begins on the day after, and replaces what was to begin later still.
-- The first answer of a business is no change: until then the column holds its default, which nobody said. It counts for
-- every day whose figures were neither closed nor handed out, and with none of those nothing has to be kept.
create or replace function public.workspace_vat_status_kept()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_day date := public.workspace_today(new.id);
  v_known boolean := exists (select 1 from public.workspace_vat_statuses s where s.workspace_id = new.id);
  v_closed_to date;
begin
  select max(bp.period_to) into v_closed_to from public.book_periods bp where bp.workspace_id = new.id and bp.reopened_at is null;
  if not v_known and old.vat_regime = 'not_subject' and old.vat_regime_confirmed_at is null then
    select greatest(v_closed_to, max(public.book_file_last_day(be))) + 1 into v_day
      from public.book_exports be where be.workspace_id = new.id;
    if v_day is null then return null; end if;
  else
    v_day := greatest(v_day, v_closed_to + 1);
  end if;
  delete from public.workspace_vat_statuses s where s.workspace_id = new.id and s.valid_from > v_day;
  if not v_known then
    insert into public.workspace_vat_statuses (workspace_id, vat_regime, valid_from) values (new.id, old.vat_regime, '0001-01-01');
  end if;
  insert into public.workspace_vat_statuses (workspace_id, vat_regime, valid_from) values (new.id, new.vat_regime, v_day)
    on conflict (workspace_id, valid_from) do update set vat_regime = excluded.vat_regime;
  return null;
end;
$$;
revoke execute on function public.workspace_vat_status_kept() from public, anon, authenticated;
create trigger workspaces_vat_status_kept after update of vat_regime on public.workspaces
  for each row when (old.vat_regime is distinct from new.vat_regime) execute function public.workspace_vat_status_kept();

-- Whether the business charged VAT on a day: workspace_charges_vat, asked for one day.
create or replace function public.workspace_charges_vat_on(p_workspace_id uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select s.vat_regime = 'vat_registered' from public.workspace_vat_statuses s
                    where s.workspace_id = p_workspace_id and s.valid_from <= p_day order by s.valid_from desc limit 1),
                  public.workspace_charges_vat(p_workspace_id))
$$;
revoke execute on function public.workspace_charges_vat_on(uuid, date) from public, anon, authenticated;

-- ── what the business says about a provider ────────────────────────────────────────────────────────────────────────
-- Rows are only added: the latest choice for a day is the one that counts, and the earlier ones stay readable.
create table public.provider_fee_kinds (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  provider text not null check (provider in ('paypal', 'stripe', 'mollie', 'wero')),
  kind text not null check (kind in ('reverse_charge', 'vat_on_invoice', 'vat_free')),
  effective_from date not null,
  chosen_at timestamptz not null default clock_timestamp()
);
select public.ensure_system_columns('provider_fee_kinds');
select public.ensure_table_guards('public.provider_fee_kinds', array['viewFinances', 'manageBilling'], null);
create index provider_fee_kinds_by_day on public.provider_fee_kinds (workspace_id, provider, effective_from desc, chosen_at desc);
comment on table public.provider_fee_kinds is
  'How the fee of a payment provider is taxed, as the business said it, from a day on. Written by set_provider_fee_kind_v1 only.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('workspace_vat_statuses', null),
('provider_fee_kinds', null);
-- END EXPORT TABLE ROWS

-- The choice that holds for a provider on a day; null without one.
create or replace function public.provider_fee_kind_on(p_workspace_id uuid, p_provider text, p_day date)
returns text language sql stable security definer set search_path = public as $$
  select k.kind from public.provider_fee_kinds k
   where k.workspace_id = p_workspace_id and k.provider = p_provider and k.effective_from <= p_day
   order by k.effective_from desc, k.chosen_at desc limit 1
$$;
revoke execute on function public.provider_fee_kind_on(uuid, text, date) from public, anon, authenticated;

-- Sets how the fee of a provider is taxed from a day on, for whoever may map the accounts of the books. The day lies after
-- every closed period, because a choice holds for all days that follow it. The same request answers the same.
create or replace function public.set_provider_fee_kind_v1(p_workspace_id uuid, p_provider text, p_kind text, p_effective_from date,
                                                           p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_digest text := encode(sha256(convert_to(jsonb_build_array(p_provider, p_kind, p_effective_from)::text, 'UTF8')), 'hex');
  v_done jsonb;
  v_closed_to date;
begin
  -- the fees stand in the books of the default site; without one every site answers for them
  perform public.book_write_gate(p_workspace_id, coalesce((public.default_site(p_workspace_id)).id,
    (select s.id from public.sites s where s.workspace_id = p_workspace_id order by s.id limit 1)));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'provider_fee_kind', v_digest);
  if v_done is not null then return v_done; end if;
  if p_provider is null or p_provider not in ('paypal', 'stripe', 'mollie', 'wero') then
    raise exception 'unknown payment provider' using errcode = 'DKN02', detail = 'provider';
  end if;
  if p_kind is null or p_kind not in ('reverse_charge', 'vat_on_invoice', 'vat_free') then
    raise exception 'unknown kind of fee' using errcode = 'DKN02', detail = 'kind';
  end if;
  if p_effective_from is null then
    raise exception 'a choice holds from a day' using errcode = 'DKN02', detail = 'effective_from';
  end if;
  -- the lock of closing a period: none is closed between this look and the choice
  perform pg_advisory_xact_lock(hashtext('book-periods:' || p_workspace_id));
  select max(bp.period_to) into v_closed_to from public.book_periods bp
   where bp.workspace_id = p_workspace_id and bp.reopened_at is null;
  if p_effective_from <= v_closed_to then
    raise exception 'the books are closed up to %: the choice holds from a later day', v_closed_to
      using errcode = 'DKB08', detail = jsonb_build_object('day', v_closed_to, 'what', 'fee_kind')::text;
  end if;
  insert into public.provider_fee_kinds (workspace_id, provider, kind, effective_from)
  values (p_workspace_id, p_provider, p_kind, p_effective_from);
  return public.request_finish(p_workspace_id, p_request_id, 'provider_fee_kind', v_digest,
    jsonb_build_object('provider', p_provider, 'kind', p_kind, 'effective_from', p_effective_from));
end;
$$;
revoke execute on function public.set_provider_fee_kind_v1(uuid, text, text, date, uuid) from public, anon;
grant execute on function public.set_provider_fee_kind_v1(uuid, text, text, date, uuid) to authenticated;

-- What the accounting setup shows about the fees: the providers the business is connected to, was charged by or chose for,
-- each with its choices, the latest day first, and the first day a new choice can hold from without touching a month that
-- was closed or handed out. With neither, that is the day of the first fee, so that the choice holds for all of them.
create or replace function public.provider_fee_kinds_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_kept_to date;
  v_first date;
begin
  if not public.accounting_reader(p_workspace_id) then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  -- a file made since the fees follow this rule counts once its days are over: one of a whole year is no reason to wait for the next
  select max(x.period_to) into v_kept_to
    from (select bp.period_to from public.book_periods bp
           where bp.workspace_id = p_workspace_id and (bp.reopened_at is null or bp.fee_vat_always)
          union all
          select public.book_file_last_day(be) from public.book_exports be
           where be.workspace_id = p_workspace_id and (be.fee_vat_always or be.period_to < v_today)) x;
  select min(f.day) into v_first from public.provider_fees(p_workspace_id, null, null) f;
  return jsonb_build_object(
    'first_open_day', coalesce(v_kept_to + 1, v_first, v_today),
    'providers', coalesce((
      select jsonb_agg(jsonb_build_object('provider', p.provider, 'choices', coalesce((
               select jsonb_agg(jsonb_build_object('kind', k.kind, 'effective_from', k.effective_from) order by k.effective_from desc)
                 from (select distinct on (c.effective_from) c.kind, c.effective_from from public.provider_fee_kinds c
                        where c.workspace_id = p_workspace_id and c.provider = p.provider
                        order by c.effective_from, c.chosen_at desc) k), '[]'::jsonb)) order by p.provider)
        from (select c.provider from public.payment_credentials c where c.workspace_id = p_workspace_id
              union select f.provider from public.provider_fees(p_workspace_id, null, null) f
              union select k.provider from public.provider_fee_kinds k where k.workspace_id = p_workspace_id) p), '[]'::jsonb));
end;
$$;

-- ── the fees themselves ────────────────────────────────────────────────────────────────────────────────────────────
-- Every fee a provider kept, with the day its payment was booked, from p_from to p_to (an empty side has no end). A payment
-- given back keeps its fee: the provider does. What the books post and what the check names are read here, so that neither
-- knows a fee the other does not.
create or replace function public.provider_fees(p_workspace_id uuid, p_from date, p_to date)
returns table (id uuid, provider text, order_id text, currency text, fee_cents bigint, fee_currency text, day date)
language sql stable security definer set search_path = public as $$
  select * from (
    select pi.id, pi.provider, pi.order_id, upper(pi.currency), pi.provider_fee_cents, upper(pi.provider_fee_currency),
           coalesce(le.occurred_on, (le.created_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day
      from public.payment_intents pi
      join public.ledger_entries le on le.id = pi.ledger_entry_id
      join public.workspaces w on w.id = pi.workspace_id
     where pi.workspace_id = p_workspace_id and pi.status in ('captured', 'reversed') and pi.provider_fee_cents > 0) f
   where (p_from is null or f.day >= p_from) and (p_to is null or f.day <= p_to)
$$;
revoke execute on function public.provider_fees(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.provider_fee_kinds_v1(uuid) from public, anon;
grant execute on function public.provider_fee_kinds_v1(uuid) to authenticated;

-- restates 0698: the fees come from provider_fees, and their VAT lines from the status and the choice of the day
-- The entries of the providers' money through their clearing accounts: one per fee and one per payout. A fee is posted by
-- the VAT status of the business on its day and by what the business said about the provider.
create or replace function public.provider_settlement_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_country text, p_tz text, p_currency text)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_out jsonb := '[]'::jsonb;
  f record;
  po record;
  v_lines jsonb;
  v_grp text;
  v_pct numeric;
  v_vat bigint;
  v_kind text;
  v_kept datemultirange := public.provider_fee_days_kept(p_workspace_id);
begin
  for f in
    select * from public.provider_fees(p_workspace_id, p_from, p_to) x where x.fee_currency = upper(p_currency) order by x.day, x.order_id
  loop
    v_kind := case when f.day <@ v_kept then 'reverse_charge'
                   when not public.workspace_charges_vat_on(p_workspace_id, f.day) then 'vat_free'
                   else coalesce(public.provider_fee_kind_on(p_workspace_id, f.provider, f.day), 'reverse_charge') end;
    -- The standard rate group of the space's country on the day.
    select r.value ->> 'group', (r.value ->> 'percent')::numeric into v_grp, v_pct
      from public.tax_reference r
     where r.domain = 'rate' and r.country = upper(btrim(p_country))
       and r.value ->> 'category' = 'S'
       and r.valid_from <= f.day and (r.valid_to is null or r.valid_to > f.day)
     order by (r.value ->> 'percent')::numeric desc
     limit 1;
    -- On an invoice with VAT the amount the provider keeps contains it; a service from abroad comes without, and the VAT
    -- owed on it is worked out on top.
    v_vat := case when v_kind = 'vat_free' or coalesce(v_grp, '') = '' or coalesce(v_pct, 0) <= 0 then 0
                  when v_kind = 'vat_on_invoice' then round(f.fee_cents * v_pct / (100 + v_pct))
                  else round(f.fee_cents * v_pct / 100) end;
    v_lines := public.posting_line(p_issuer_site_id, 'fees', f.provider, f.day,
                                   f.fee_cents - case when v_kind = 'vat_on_invoice' then v_vat else 0 end, true)
      || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, f.day, v_vat, true);
    if v_kind = 'reverse_charge' then
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, f.day, v_vat, false);
    end if;
    v_lines := v_lines || public.posting_line(p_issuer_site_id, 'clearing', f.provider, f.day, f.fee_cents, false);
    v_out := v_out || public.posting_entry('purchases', 'expense', f.day, f.id, f.order_id, f.currency, v_lines);
  end loop;
  for po in
    select p.id, p.provider, p.payout_id, p.currency, p.amount_cents, p.arrival_date
      from public.provider_payouts p
     where p.workspace_id = p_workspace_id and p.status = 'paid' and p.amount_cents > 0
       and p.arrival_date between p_from and p_to
       and upper(p.currency) = upper(p_currency)
     order by p.arrival_date, p.payout_id
  loop
    v_out := v_out || public.posting_entry('bank', 'receipt', po.arrival_date, po.id, po.payout_id, po.currency,
      public.posting_line(p_issuer_site_id, 'bank', null, po.arrival_date, po.amount_cents, true)
      || public.posting_line(p_issuer_site_id, 'clearing', po.provider, po.arrival_date, po.amount_cents, false));
  end loop;
  return v_out;
end;
$function$;
revoke execute on function public.provider_settlement_postings(uuid, uuid, date, date, text, text, text) from public, anon, authenticated;

-- ── the check of a period ──────────────────────────────────────────────────────────────────────────────────────────
-- Adds what a person has to know about the fees of the days to the provider's part of the check, beside its state, as the
-- receipts of a closed period stand beside the state of the entries: an app that does not know them reads the rest as
-- before. Only the issuer whose books hold the fees is asked about them. Three things are named: a fee in another currency,
-- which is not posted; a provider without a choice; and, for the days on which the business charged no VAT, the fees on
-- which another country's service may leave VAT owed. The last one is a question for an accountant, not a finding.
create or replace function public.period_check_fees(p_section jsonb, p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_kept datemultirange := public.provider_fee_days_kept(p_workspace_id);
  v_fees jsonb;
begin
  if not public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id) then return p_section; end if;
  with fees as materialized (
    select f.*, f.fee_currency = upper(w.currency_code) as posted, f.day <@ v_kept as kept,
           public.provider_fee_kind_on(p_workspace_id, f.provider, f.day) as kind,
           public.workspace_charges_vat_on(p_workspace_id, f.day) as charges_vat
      from public.provider_fees(p_workspace_id, p_from, p_to) f join public.workspaces w on w.id = p_workspace_id
  ), named (rank, reason, provider, currency, cents, documents) as (
    select 1, 'fee_other_currency', f.provider, f.fee_currency, sum(f.fee_cents), count(*) from fees f where not f.posted group by 3, 4
    union all
    select 2, 'fee_kind_missing', f.provider, f.fee_currency, sum(f.fee_cents), count(*) from fees f
     where f.posted and not f.kept and f.kind is null group by 3, 4
    union all
    select 3, 'fee_vat_to_check', null, f.fee_currency, sum(f.fee_cents), count(*) from fees f
     where not f.charges_vat and coalesce(f.kind, 'reverse_charge') = 'reverse_charge' group by 4
  )
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('reason', n.reason, 'provider', n.provider, 'currency', n.currency,
                                                        'amount_cents', n.cents, 'documents', n.documents))
                   order by n.rank, n.provider, n.currency)
    into v_fees from named n;
  return p_section || case when v_fees is null then '{}'::jsonb else jsonb_build_object('fees', v_fees) end;
end;
$$;
revoke execute on function public.period_check_fees(jsonb, uuid, uuid, date, date) from public, anon, authenticated;

do $patch$
declare
  v text;
begin
  v := pg_temp.anchor_replace(pg_get_functiondef('public.period_check_v1(uuid,uuid,date,date)'::regprocedure),
    $o$when 'provider' then public.period_check_provider(p_workspace_id, v_a, v_b)$o$,
    $n$when 'provider' then public.period_check_fees(public.period_check_provider(p_workspace_id, v_a, v_b),
                                                      p_workspace_id, p_issuer_site_id, p_from, p_to)$n$);
  if v is null then raise exception 'period_check_v1: the anchor of the provider part is not there exactly once' using errcode = 'DK409'; end if;
  execute v;
end
$patch$;

select public.set_deskilo_schema_version(1456);
