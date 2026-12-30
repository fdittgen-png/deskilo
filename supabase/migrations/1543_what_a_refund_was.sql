-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, payment_adjustment_answers; two functions for the app, payment_adjustments_v1 and payment_adjustment_say_v1; a count column on the
--  records of the provider, and triggers that write the row of a payment again with each record and each answer)
-- An app of the last release goes on as before: it reads how many wait under the same name, and marks a payment as looked at. That mark now also
-- says of each record of the payment that it was looked at there.
--
-- What the business does with a refund, a dispute or a fee a payment provider reported.
--   * A record waits while it holds money, or is a fee, and nobody has said what it was.
--   * A person says one of four: a credit note, a refund recorded here, a fee of the provider, or a sentence. Each answer is a row of its own;
--     the newest one counts and the earlier ones stay readable.
--   * The row of the payment is written again with each new or changed record and each answer: apps listen to that table, also the released ones.
--   * Whether the customer owes the money again is asked and kept. Nothing is booked by it.

-- ── 1. how often a record changed between holding money and holding none ──
-- audience: all row readers
alter table public.payment_adjustments add column turns integer not null default 0 check (turns >= 0);
comment on column public.payment_adjustments.turns is
  'How often the provider changed the record between holding money and holding none. An answer belongs to the turn it was given in.';
alter table public.payment_adjustments add constraint payment_adjustments_of_workspace unique (workspace_id, id);

-- Counts one turn more when the provider's new state holds money where the old one did not, or the other way round.
create function public.payment_adjustment_turned()
returns trigger
language plpgsql
set search_path to 'public'
as $fn$
begin
  if public.payment_adjustment_holds(new.state) is distinct from public.payment_adjustment_holds(old.state) then
    new.turns := old.turns + 1;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.payment_adjustment_turned() from public, anon, authenticated;
create trigger payment_adjustment_turned before update of state on public.payment_adjustments
  for each row execute function public.payment_adjustment_turned();

-- ── 2. what a person said ────────────────────────────────────────────────
alter table public.credit_note_refunds add constraint credit_note_refunds_of_workspace unique (workspace_id, id);

create table public.payment_adjustment_answers (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  adjustment_id uuid not null,
  -- the order of the answers of one record: the highest one counts
  position integer not null,
  -- earlier_app: looked at in an earlier app, which did not ask what it was
  what text not null check (what in ('credit_note', 'refund', 'fee', 'words', 'earlier_app')),
  credit_note_id uuid,
  -- the row of a refund goes when its payout is refused: the record then waits again
  refund_id uuid,
  sentence text check (btrim(sentence) <> '' and length(sentence) <= 500),
  -- whether the customer owes the money again; null: not asked (a fee, an earlier app)
  owes text check (owes in ('yes', 'no', 'undecided')),
  -- the turn of the record the answer was given in
  turns integer not null,
  said_by_member_id uuid,
  -- a test business on a chosen date gets that date, by the trigger below
  said_at timestamptz not null default now(),
  constraint payment_adjustment_answers_place_once unique (adjustment_id, position),
  foreign key (workspace_id, adjustment_id) references public.payment_adjustments(workspace_id, id) on delete cascade,
  foreign key (workspace_id, credit_note_id) references public.invoices(workspace_id, id) on delete set null (credit_note_id),
  foreign key (workspace_id, refund_id) references public.credit_note_refunds(workspace_id, id) on delete set null (refund_id),
  foreign key (workspace_id, said_by_member_id) references public.members(workspace_id, id) on delete set null (said_by_member_id),
  constraint payment_adjustment_answers_one_kind check (
    (credit_note_id is null or what = 'credit_note') and (refund_id is null or what = 'refund') and (what <> 'words' or sentence is not null)),
  constraint payment_adjustment_answers_owes_asked check ((owes is null) or what in ('credit_note', 'refund', 'words'))
);
create index payment_adjustment_answers_credit_note on public.payment_adjustment_answers (workspace_id, credit_note_id) where credit_note_id is not null;
create index payment_adjustment_answers_refund on public.payment_adjustment_answers (workspace_id, refund_id) where refund_id is not null;
create index payment_adjustment_answers_said_by on public.payment_adjustment_answers (workspace_id, said_by_member_id);
comment on table public.payment_adjustment_answers is
  'What a person of the business said a refund, a dispute or a fee of a payment provider was, one row for each answer. Read by the finances only: the customer whose payment it is reads the records, never the answers.';

-- What was marked as looked at until now is said so, without a name: who marked it was not kept. Written before the table has its guards, so that
-- a business at rest keeps its marks too.
insert into public.payment_adjustment_answers (workspace_id, adjustment_id, position, what, turns, said_at)
select a.workspace_id, a.id, 1, 'earlier_app', a.turns, i.reversal_reviewed_at
  from public.payment_adjustments a
  join public.payment_intents i on i.id = a.intent_id
 where i.reversal_reviewed_at is not null and i.status = 'reversed'
   and (a.kind = 'fee' or public.payment_adjustment_holds(a.state)) and a.first_reported_at <= i.reversal_reviewed_at;

create trigger a0_business_time before insert on public.payment_adjustment_answers for each row
  when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('said_at');

select public.ensure_system_columns('payment_adjustment_answers');
select public.ensure_table_guards('public.payment_adjustment_answers', array['viewFinances', 'issueInvoices'], null);

-- Who said it stays on the answer when two records of a person are joined.
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('payment_adjustment_answers', 'said_by_member_id', 'stays', null, 'says who did it, not whose it is');
select public.member_column_guards_set();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('payment_adjustment_answers', 'viewFinances');
-- END EXPORT TABLE ROWS

-- ── 3. what waits ────────────────────────────────────────────────────────
grant execute on function public.payment_adjustment_holds(text) to authenticated;

-- Whether somebody has to say what [p_record] was: it holds money or is a fee that was taken, and its newest answer is missing, was given before
-- the provider turned the record, leaves open whether the customer owes the money again, or names a refund that is gone.
create function public.payment_adjustment_waits(p_record public.payment_adjustments)
returns boolean
language sql
stable
set search_path to 'public'
as $fn$
  select case p_record.kind when 'fee' then p_record.state = 'done' else public.payment_adjustment_holds(p_record.state) end
     and not exists (
       select 1 from public.payment_adjustment_answers s
        where s.adjustment_id = p_record.id
          and s.position = (select max(n.position) from public.payment_adjustment_answers n where n.adjustment_id = p_record.id)
          and s.turns = p_record.turns and s.owes is distinct from 'undecided' and (s.what <> 'refund' or s.refund_id is not null));
$fn$;
revoke execute on function public.payment_adjustment_waits(public.payment_adjustments) from public, anon;
grant execute on function public.payment_adjustment_waits(public.payment_adjustments) to authenticated;
comment on function public.payment_adjustment_waits(public.payment_adjustments) is 'Whether a person has to say what this refund, dispute or fee was.';

-- Sets the mark released apps read on a reversed payment: none while a refund or a dispute of it waits, and the time of now once a person has
-- said of all of them what they were ([p_said]). The provider alone never sets it.
create function public.payment_reversal_mark_follows(p_intent_id uuid, p_said boolean)
returns void
language sql
security definer
set search_path to 'public'
as $fn$
  update public.payment_intents i
     set reversal_reviewed_at = case when not w.waits then public.business_now(i.workspace_id) end
    from (select exists (select 1 from public.payment_adjustments a where a.intent_id = p_intent_id and a.kind <> 'fee'
                            and public.payment_adjustment_waits(a)) as waits) w
   where i.id = p_intent_id and i.status = 'reversed'
     and ((w.waits and i.reversal_reviewed_at is not null) or (p_said and not w.waits and i.reversal_reviewed_at is null));
$fn$;
revoke execute on function public.payment_reversal_mark_follows(uuid, boolean) from public, anon, authenticated;

do $patch$
declare
  v text := pg_get_functiondef('public.payment_follows_adjustments(uuid, text)'::regprocedure);
  v_was text := E'  end if;\n  return v_status;\n';
begin
  if (length(v) - length(replace(v, v_was, ''))) <> length(v_was) then
    raise exception 'payment_follows_adjustments: its end is not there exactly once' using errcode = 'DK409';
  end if;
  execute replace(v, v_was, E'  end if;\n  -- a further refund or dispute waits for a person: released apps list the payment again\n'
    '  perform public.payment_reversal_mark_follows(p_intent_id, false);\n  return v_status;\n');
end
$patch$;

-- The report without a number goes when the numbered record that is the same money is known. What a person said of it goes over to that record,
-- before what was said of the numbered one itself.
do $patch$
declare
  v text := pg_get_functiondef('public.payment_adjustment_put_v1(uuid, text, text, text, bigint, text, timestamptz, text, boolean)'::regprocedure);
  v_was text := $a$      delete from public.payment_adjustments where id = v_unnumbered;$a$;
begin
  if (length(v) - length(replace(v, v_was, ''))) <> length(v_was) then
    raise exception 'payment_adjustment_put_v1: an anchor is not there exactly once' using errcode = 'DK409';
  end if;
  execute replace(v, v_was, $a$      -- what a person said of it belongs to the numbered record from now on
      update public.payment_adjustment_answers s
         set adjustment_id = v_old.id,
             position = s.position - (select max(n.position) from public.payment_adjustment_answers n where n.adjustment_id = v_unnumbered)
                          + coalesce((select least(min(o.position), 1) from public.payment_adjustment_answers o where o.adjustment_id = v_old.id), 1) - 1,
             turns = case when s.turns = (select u.turns from public.payment_adjustments u where u.id = v_unnumbered)
                          then v_old.turns + (public.payment_adjustment_holds(v_state) <> public.payment_adjustment_holds(v_old.state))::integer
                          else -1 end
       where s.adjustment_id = v_unnumbered;
$a$ || v_was);
end
$patch$;

-- ── 4. the read of the page and of the list ──────────────────────────────
-- The credit notes and the paid refunds of the customer of the payment [p_intent_id], newest first, at most 100 each: what an answer can name.
-- Null for whoever does not see the finances, and for an assistant.
create function public.payment_adjustment_choices_v1(p_intent_id uuid)
returns jsonb
language sql
stable security definer
set search_path to 'public'
as $fn$
  select jsonb_build_object(
      'credit_notes', (
        select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'number', n.number, 'day', n.issued_at, 'cents', n.total_cents,
                 'currency', n.currency) order by n.issued_at desc, n.id), '[]'::jsonb)
          from (select * from public.invoices c where c.workspace_id = p.workspace_id and c.credit_of_invoice_id is not null
                   and c.voided_at is null and public.member_pays_for(p.member_id, c.member_id)
                 order by c.issued_at desc, c.id limit 100) n),
      'refunds', (
        select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'number', n.number, 'day', n.paid_at, 'cents', n.amount_cents,
                 'currency', n.currency) order by n.paid_at desc, n.id), '[]'::jsonb)
          from (select f.id, c.number, f.paid_at, f.amount_cents, c.currency from public.credit_note_refunds f
                  join public.invoices c on c.id = f.invoice_id
                 where f.workspace_id = p.workspace_id and f.status = 'confirmed' and public.member_pays_for(p.member_id, f.member_id)
                 order by f.paid_at desc, f.id limit 100) n))
    from public.payment_intents p
   where p.id = p_intent_id and not public.mcp_is_delegated()
     and p.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'issueInvoices']));
$fn$;
revoke execute on function public.payment_adjustment_choices_v1(uuid) from public, anon;
grant execute on function public.payment_adjustment_choices_v1(uuid) to authenticated;
comment on function public.payment_adjustment_choices_v1(uuid) is 'The credit notes and paid refunds of a payment''s customer that an answer can name.';

-- The payments of [p_workspace_id] with what their provider reported, newest first: the one payment [p_intent_id], or those with a record that
-- waits, or with [p_all] the last 200 that have any. Read with the rights of whoever asks. Who sees the finances also reads what was said, by
-- whom, and for one payment the credit notes and refunds of its customer that can be named. The customer reads the records of the own payments.
create function public.payment_adjustments_v1(p_workspace_id uuid, p_intent_id uuid default null, p_all boolean default false)
returns jsonb
language sql
stable
set search_path to 'public'
as $fn$
  with who as (
    select p_workspace_id in (select public.workspaces_permitting(array['viewFinances', 'issueInvoices'])) as finances
  ), picked as (
    select i.*, w.finances, r.records, r.day, r.waiting
      from public.payment_intents i
      cross join who w
      cross join lateral (
        select jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'amount_cents', a.amount_cents, 'currency', a.currency, 'state', a.state,
                 'day', a.occurred_at, 'reported_at', a.first_reported_at, 'holds', a.kind <> 'fee' and public.payment_adjustment_holds(a.state),
                 'waits', w.finances and public.payment_adjustment_waits(a),
                 'answers', case when w.finances then (
                   select coalesce(jsonb_agg(jsonb_build_object('what', s.what, 'owes', s.owes, 'sentence', s.sentence, 'said_at', s.said_at,
                            'said_by', s.said_by_member_id, 'before_turn', s.turns <> a.turns, 'credit_note_id', s.credit_note_id,
                            'credit_note_number', c.number, 'refund_id', s.refund_id, 'refund_cents', f.amount_cents,
                            'refund_paid_at', f.paid_at) order by s.position desc), '[]'::jsonb)
                     from public.payment_adjustment_answers s
                     left join public.invoices c on c.id = s.credit_note_id
                     left join public.credit_note_refunds f on f.id = s.refund_id
                    where s.adjustment_id = a.id) else '[]'::jsonb end)
                 order by coalesce(a.occurred_at, a.first_reported_at), a.first_reported_at, a.id) as records,
               max(a.last_reported_at) as day,
               count(*) filter (where w.finances and public.payment_adjustment_waits(a)) as waiting
          from public.payment_adjustments a where a.intent_id = i.id and a.workspace_id = i.workspace_id) r
     where i.workspace_id = p_workspace_id
       and case when p_intent_id is not null then i.id = p_intent_id else r.records is not null and (p_all or r.waiting > 0) end
     order by r.day desc nulls last, i.id
     limit case when p_all then 200 end
  )
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'provider', p.provider, 'reference', p.reference,
           -- a customer joined into another record is found, and gets a new invoice, under the one that stays
           'member_id', coalesce((
             with recursive k as (select m.id, m.joined_into from public.members m where m.id = p.member_id
                                  union select n.id, n.joined_into from k join public.members n on n.id = k.joined_into)
             select k.id from k where k.joined_into is null), p.member_id),
           'amount_cents', p.amount_cents, 'currency', coalesce(nullif(p.currency, ''), w.currency_code), 'status', p.status,
           'created_at', p.created_at, 'finances', p.finances, 'records', coalesce(p.records, '[]'::jsonb),
           'choices', case when p.finances and p_intent_id is not null then public.payment_adjustment_choices_v1(p.id) end)
           order by p.day desc nulls last, p.id), '[]'::jsonb)
    from picked p join public.workspaces w on w.id = p.workspace_id;
$fn$;
revoke execute on function public.payment_adjustments_v1(uuid, uuid, boolean) from public, anon;
grant execute on function public.payment_adjustments_v1(uuid, uuid, boolean) to authenticated;
comment on function public.payment_adjustments_v1(uuid, uuid, boolean) is
  'The payments of a business with the refunds, disputes and fees their provider reported, and what the business said each one was.';

-- ── 5. a person says what it was ─────────────────────────────────────────
-- Says of the record [p_adjustment_id] what it was: [p_what] credit_note with [p_credit_note_id], refund with [p_refund_id], fee, or words with
-- [p_sentence]. [p_owes] answers whether the customer owes the money again (yes, no, undecided); a fee is not asked. [p_seen_state] is the state
-- the person saw: one the provider changed meanwhile is not answered. The same answer again adds nothing. Nothing is booked.
create function public.payment_adjustment_say_v1(p_adjustment_id uuid, p_what text, p_seen_state text, p_credit_note_id uuid default null,
  p_refund_id uuid default null, p_sentence text default null, p_owes text default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_record public.payment_adjustments;
  v_intent public.payment_intents;
  v_last public.payment_adjustment_answers;
  v_sentence text := nullif(btrim(p_sentence), '');
  v_asks boolean;
begin
  select * into v_record from public.payment_adjustments where id = p_adjustment_id;
  if v_record.id is null
     or not (v_record.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'issueInvoices']))) then
    raise exception 'not allowed to answer for the payments of this workspace' using errcode = 'DKN01';
  end if;
  -- the provider's reports take the same lock: the record cannot turn while it is answered
  select * into v_intent from public.payment_intents where id = v_record.intent_id for update;
  select * into v_record from public.payment_adjustments where id = p_adjustment_id;
  if v_record.state is distinct from p_seen_state then
    raise exception 'the provider changed this record meanwhile' using errcode = 'DKW02';
  end if;
  v_asks := case v_record.kind when 'fee' then v_record.state = 'done' else public.payment_adjustment_holds(v_record.state) end;
  if not v_asks then
    raise exception 'this record holds no money: nothing is to be said of it' using errcode = 'DK409';
  end if;
  if p_what is null or p_what not in ('credit_note', 'refund', 'fee', 'words')
     or (p_what = 'credit_note') <> (p_credit_note_id is not null) or (p_what = 'refund') <> (p_refund_id is not null)
     or (p_what = 'words' and v_sentence is null) or length(v_sentence) > 500 then
    raise exception 'an answer names a credit note, a refund, a fee or a sentence' using errcode = 'DK409';
  end if;
  if p_what = 'credit_note' and not exists (
       select 1 from public.invoices c where c.id = p_credit_note_id and c.workspace_id = v_record.workspace_id
          and c.credit_of_invoice_id is not null and c.voided_at is null and public.member_pays_for(v_intent.member_id, c.member_id)) then
    raise exception 'this is not a credit note of the customer' using errcode = 'DK409', detail = 'document_gone';
  end if;
  if p_what = 'refund' and not exists (
       select 1 from public.credit_note_refunds f where f.id = p_refund_id and f.workspace_id = v_record.workspace_id
          and f.status = 'confirmed' and public.member_pays_for(v_intent.member_id, f.member_id)) then
    raise exception 'this is not a recorded refund of the customer' using errcode = 'DK409', detail = 'document_gone';
  end if;
  -- asked wherever it is not a fee, and only there
  if (p_what = 'fee' or v_record.kind = 'fee') <> (p_owes is null) or p_owes not in ('yes', 'no', 'undecided') then
    raise exception 'whether the customer owes the money again is to be said' using errcode = 'DK409';
  end if;
  select * into v_last from public.payment_adjustment_answers where adjustment_id = v_record.id order by position desc limit 1;
  if v_last.id is null
     or (v_last.what, v_last.credit_note_id, v_last.refund_id, v_last.sentence, v_last.owes, v_last.turns)
        is distinct from (p_what, p_credit_note_id, p_refund_id, v_sentence, p_owes, v_record.turns) then
    insert into public.payment_adjustment_answers
      (workspace_id, adjustment_id, position, what, credit_note_id, refund_id, sentence, owes, turns, said_by_member_id)
    values (v_record.workspace_id, v_record.id, greatest(coalesce(v_last.position, 0), 0) + 1, p_what, p_credit_note_id, p_refund_id, v_sentence, p_owes,
            v_record.turns, (select m.id from public.members m
                              where m.workspace_id = v_record.workspace_id and m.user_id = auth.uid() and m.status = 'active'));
  end if;
  perform public.payment_reversal_mark_follows(v_intent.id, true);
  return public.payment_adjustments_v1(v_record.workspace_id, v_intent.id) -> 0;
end;
$fn$;
revoke execute on function public.payment_adjustment_say_v1(uuid, text, text, uuid, uuid, text, text) from public, anon;
grant execute on function public.payment_adjustment_say_v1(uuid, text, text, uuid, uuid, text, text) to authenticated;
comment on function public.payment_adjustment_say_v1(uuid, text, text, uuid, uuid, text, text) is
  'Says what a refund, a dispute or a fee of a payment provider was, and whether the customer owes the money again. Books nothing.';

-- The mark of an earlier app: the payment was looked at. It now also says so of each of its records that waits; what the record was is not said.
do $patch$
declare
  v text := pg_get_functiondef('public.review_payment_reversal_v1(uuid)'::regprocedure);
  -- as the last step before this one left it: the mark carries the date of the business
  v_was text := E'  update public.payment_intents\n     set reversal_reviewed_at = coalesce(reversal_reviewed_at, public.business_now(v_intent.workspace_id))';
begin
  if (length(v) - length(replace(v, v_was, ''))) <> length(v_was) then
    raise exception 'review_payment_reversal_v1: its mark is not there exactly once' using errcode = 'DK409';
  end if;
  execute replace(v, v_was, $a$  -- the provider's reports take the same lock
  perform 1 from public.payment_intents where id = p_intent_id for update;
  insert into public.payment_adjustment_answers (workspace_id, adjustment_id, position, what, turns, said_by_member_id)
  select a.workspace_id, a.id, greatest(coalesce((select max(n.position) from public.payment_adjustment_answers n where n.adjustment_id = a.id), 0), 0) + 1,
         'earlier_app', a.turns, (select m.id from public.members m where m.workspace_id = a.workspace_id and m.user_id = auth.uid() and m.status = 'active')
    from public.payment_adjustments a
   where a.intent_id = p_intent_id and public.payment_adjustment_waits(a);
$a$ || v_was);
end
$patch$;

-- ── 6. every open page follows ───────────────────────────────────────────
-- An app hears of a change of the payment's row. A second refund, the end of a dispute, a fee or an answer may leave that row as it is, so it is
-- written again, unchanged. The records and the answers are not published themselves: an app that asks an older server for a table it does not
-- publish loses its whole channel, and the row of the payment carries nothing of an answer to the customer, who hears of it too.
create function public.payment_heard_with_records()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $fn$
begin
  if tg_table_name = 'payment_adjustments' then
    update public.payment_intents set reversed_at = reversed_at where id = new.intent_id;
  else
    update public.payment_intents i set reversed_at = i.reversed_at from public.payment_adjustments a where a.id = new.adjustment_id and i.id = a.intent_id;
  end if;
  return null;
end;
$fn$;
revoke execute on function public.payment_heard_with_records() from public, anon, authenticated;
comment on function public.payment_heard_with_records() is
  'Writes the row of the payment again, unchanged, when a record of its provider or an answer about one is new or changed: apps listen to that row.';
create trigger payment_adjustments_heard after insert on public.payment_adjustments
  for each row execute function public.payment_heard_with_records();
-- a provider reports the same thing more than once: only what a page shows is a change
create trigger payment_adjustments_change_heard after update on public.payment_adjustments
  for each row when ((old.state, old.amount_cents, old.currency, old.occurred_at) is distinct from (new.state, new.amount_cents, new.currency, new.occurred_at))
  execute function public.payment_heard_with_records();
create trigger payment_adjustment_answers_heard after insert or update on public.payment_adjustment_answers
  for each row execute function public.payment_heard_with_records();

-- ── 7. What needs you ────────────────────────────────────────────────────
-- Under the same name as before, now each record that waits, once, and the oldest day of them.
do $patch$
declare
  v text := pg_get_functiondef('public.workspace_waiting_v1(uuid, text[])'::regprocedure);
  v_was text := $a$          select jsonb_build_object('count', count(*), 'since', min(i.reversed_at))
            into v_said from public.payment_intents i
           where i.workspace_id = p_workspace_id and i.status = 'reversed' and i.reversal_reviewed_at is null;$a$;
begin
  if (length(v) - length(replace(v, v_was, ''))) <> length(v_was) then
    raise exception 'workspace_waiting_v1: the reversals are not there exactly once' using errcode = 'DK409';
  end if;
  execute replace(v, v_was, $a$          select jsonb_build_object('count', count(*), 'since', min(coalesce(a.occurred_at, a.first_reported_at)))
            into v_said from public.payment_adjustments a
           where a.workspace_id = p_workspace_id and public.payment_adjustment_waits(a);$a$);
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1543);
