-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release calls the same functions with the same arguments and gets the same answers)
--
-- Three more jobs get round to every record, also when more of those at the front cannot be done than a run takes.
--
-- Signing the till journal: an entry that could not be signed goes behind those that wait. Each signature is made over the entry's own
-- hash and names its key, a period closes only once all its entries are signed, and an archive lists them by their position in the
-- chain: which entry was signed first is asked nowhere. The journal gets no column; when an entry was tried stands beside it.
-- Closing transactions at the security device: a sweep says of those it lists when their closing was tried, and the next one lists
-- those that wait first. How many wait is counted as before.
-- The notices about passes that end: each is written on its own. One that cannot be written is named in the record of the job.

-- Puts pieces into a function as it stands: [p_pairs] is a list of anchor and new text; an anchor that is not there exactly once stops the file.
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

-- ── 1. the entries of the till journal that could not be signed ─────────────────────────────────────────────────────
-- No key to the journal: a table others refer to refuses to be emptied before its own guard is asked. An entry goes only with its
-- business, and so does its line here.
create table public.counter_journal_tries (
  entry_id uuid primary key,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  tried_at timestamptz not null
);
select public.ensure_system_columns('counter_journal_tries');
select public.ensure_table_guards('public.counter_journal_tries', array['viewFinances']);
comment on table public.counter_journal_tries is
  'The entries of the till journal a run could not sign, and when it last tried. An entry leaves this list when it is signed. It says whose turn is next and is no part of the journal.';

create function public.counter_journal_tried_v1(p_entry_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspace uuid;
begin
  -- the lock makes a run that signs the entry at this moment go first or wait, so that no signed entry keeps a mark
  select e.workspace_id into v_workspace from public.counter_journal_entries e
   where e.id = p_entry_id and e.signature = '' and not public.business_at_rest(e.workspace_id) for share;
  if v_workspace is null then return; end if;
  insert into public.counter_journal_tries as t (entry_id, workspace_id, tried_at)
  values (p_entry_id, v_workspace, now()) -- real time: when a run tried
  on conflict (entry_id) do update set tried_at = excluded.tried_at;
end;
$function$;
revoke execute on function public.counter_journal_tried_v1(uuid) from public, anon, authenticated;
grant execute on function public.counter_journal_tried_v1(uuid) to service_role;
comment on function public.counter_journal_tried_v1(uuid) is
  'Notes that an entry of the till journal could not be signed just now, so that its next turn comes after those that wait. Does nothing for a signed entry or a business at rest. Called by counter-journal-sign alone.';

-- restates 1072
-- (as 1498 left it: a business at rest is passed by)
create or replace function public.counter_journal_unsigned_v1(p_limit integer DEFAULT 100, p_skip uuid[] DEFAULT '{}'::uuid[])
 RETURNS TABLE(entry_id uuid, workspace_id uuid, hash text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id, e.workspace_id, e.hash from public.counter_journal_entries e
    left join public.counter_journal_tries t on t.entry_id = e.id
   where e.signature = '' and not public.business_at_rest(e.workspace_id) and not (e.workspace_id = any (coalesce(p_skip, '{}')))
   order by coalesce(t.tried_at, e.created_datetime), e.position limit greatest(1, least(coalesce(p_limit, 100), 1000))
$function$;
revoke execute on function public.counter_journal_unsigned_v1(integer, uuid[]) from public, anon, authenticated;
grant execute on function public.counter_journal_unsigned_v1(integer, uuid[]) to service_role;
comment on function public.counter_journal_unsigned_v1(integer, uuid[]) is
  'The entries of the till journal that wait for a signature, without the businesses in p_skip and those at rest: the oldest first, one that could not be signed after those that have waited since before it was tried.';

-- restates 1187
create or replace function public.counter_journal_sign_v1(p_entry_id uuid, p_signature text, p_key_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key uuid;
begin
  if p_signature !~ '^[A-Za-z0-9+/]{86}==$' then
    perform public.refuse('DKL17', '{"reason": "signature_format"}'::jsonb, 'a signature is base64 of r and s (64 bytes)');
  end if;
  select k.id into v_key from public.counter_journal_keys k join public.counter_journal_entries e on e.workspace_id = k.workspace_id
   where e.id = p_entry_id and k.retired_at is null;
  if v_key is null then
    perform public.refuse('DKL17', '{"reason": "no_key"}'::jsonb, 'no signing key for this business');
  end if;
  -- a signature made with a key replaced meanwhile is not recorded under the new one: the next run signs it again
  if p_key_id is not null and p_key_id <> v_key then
    perform public.refuse('DKL17', '{"reason": "key_replaced"}'::jsonb, 'this signature was made with a key replaced since');
  end if;
  update public.counter_journal_entries
     set signature = p_signature, signature_algo = 1, key_id = v_key, signed_at = now() -- real time: when it was signed
   where id = p_entry_id and signature = '';
  -- signed now or by another run: it waits no longer
  delete from public.counter_journal_tries where entry_id = p_entry_id;
end;
$function$;
revoke execute on function public.counter_journal_sign_v1(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.counter_journal_sign_v1(uuid, text, uuid) to service_role;
comment on function public.counter_journal_sign_v1(uuid, text, uuid) is
  'Writes the signature of an entry of the till journal, once, and takes the entry off the list of those that could not be signed.';

-- ── 2. the transactions to close at the security device ─────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.counter_tse_transactions add column close_tried_at timestamptz;
comment on column public.counter_tse_transactions.close_tried_at is
  'When a sweep last handed the transaction over to be closed at the security device; null when none did. It says whose turn is next and nothing about the transaction.';
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that counter_tse_transactions has a new column
alter function public.system_columns_stamp() cost 100;

-- restates 1188
create or replace function public.counter_tse_sweep_v1(p_workspace_id uuid, p_limit integer DEFAULT 20)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_limit int := least(greatest(coalesce(p_limit, 20), 1), 100);
  v_pending jsonb := '[]'::jsonb;
  v_waiting int;
begin
  -- who closes a session sweeps after it; a business with no TSE connected has nothing to sweep
  v_me := public.counter_till_or_finance_actor(p_workspace_id);
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    return jsonb_build_object('pending', '[]'::jsonb, 'remaining', 0);
  end if;
  -- what the device answers about a business at rest could not be written down, so nothing of it is handed over: all of it waits
  if not public.business_at_rest(p_workspace_id) then
    -- A second sweep at the same moment does not wait: it takes those behind the ones this one holds.
    with listed as (
      select x.id, coalesce(x.close_tried_at, x.created_datetime) as turn -- real time: who waits longest
        from public.counter_tse_transactions x
       where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null
       order by coalesce(x.close_tried_at, x.created_datetime), x.created_datetime -- real time: who waits longest
       limit v_limit for update skip locked
    ), tried as (
      update public.counter_tse_transactions t set close_tried_at = now() -- real time: when a sweep tried
        from listed l where t.id = l.id returning t as tx, l.turn, t.created_datetime -- real time: who waits longest
    )
    select coalesce(jsonb_agg(public.counter_tse_tx_brief(r.tx) order by r.turn, r.created_datetime), '[]'::jsonb) -- real time: who waits longest
      into v_pending from tried r;
  end if;
  select count(*) into v_waiting from public.counter_tse_transactions x
   where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null;
  return jsonb_build_object('pending', v_pending, 'remaining', v_waiting - jsonb_array_length(v_pending));
end;
$function$;
revoke execute on function public.counter_tse_sweep_v1(uuid, integer) from public, anon;
grant execute on function public.counter_tse_sweep_v1(uuid, integer) to authenticated;
comment on function public.counter_tse_sweep_v1(uuid, integer) is
  'Hands over the transactions of a business that wait to be closed at the security device, p_limit at most, and says how many remain after them. The oldest come first; one handed over before comes after those that have waited since before that.';

-- ── 3. the notices about passes that end ────────────────────────────────────────────────────────────────────────────
-- The answer names the failures too, so the function is made anew; only session_notices_dispatch calls it.
drop function public.session_pass_endings_queue(integer);
create function public.session_pass_endings_queue(p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e record;
  v_queued int := 0;
  v_failures jsonb := '[]'::jsonb;
begin
  -- The limit counts what was queued, so that a pass that fails takes no other's place; the days before the end bound what is looked at.
  for v_e in
    select e.workspace_id, e.id, e.member_id, e.valid_until, e.revision, e.product ->> 'name' as pass
      from public.workspaces w
     cross join lateral (select (public.setting_value(w.id, 'sessions.pass_ending_lead_days') #>> '{}')::int as lead,
                                public.workspace_today(w.id) as today) l
      join public.session_entitlements e
        on e.workspace_id = w.id and e.state = 'active' and e.valid_until between l.today and l.today + l.lead
      join public.members m on m.workspace_id = e.workspace_id and m.id = e.member_id
     where l.lead > 0
       and public.feature_effective(w.id, 'sessionNotices') and public.feature_effective(w.id, 'sessionPasses')
       and not public.business_at_rest(w.id)
       and e.legacy is null and coalesce(e.sessions_left, 1) > 0
       and m.status = 'active' and m.user_id is not null
       and not exists (select 1 from public.session_notices n
                        where n.workspace_id = e.workspace_id and n.entitlement_id = e.id and n.kind = 'session_pass_ending'
                          and n.occasion = 'u' || e.valid_until)
       and not public.session_pass_renewed(e)
     order by e.valid_until, e.id
  loop
    exit when v_queued >= p_limit;
    begin
      insert into public.session_notices (workspace_id, kind, booking_id, session_id, entitlement_id, member_id, occasion,
                                          revision, due_at, facts)
      values (v_e.workspace_id, 'session_pass_ending', null, null, v_e.id, v_e.member_id, 'u' || v_e.valid_until, v_e.revision,
              now(),
              jsonb_build_object('pass', v_e.pass, 'valid_until', v_e.valid_until))
      on conflict do nothing;
      if found then v_queued := v_queued + 1; end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('pass', v_e.id::text, sqlstate);
    end;
  end loop;
  return jsonb_build_object('queued', v_queued, 'failures', v_failures);
end;
$function$;
revoke execute on function public.session_pass_endings_queue(integer) from public, anon, authenticated;
comment on function public.session_pass_endings_queue(integer) is
  'Queues the notice of each pass that ends soon, once per pass and end, p_limit at most. Answers how many were queued and which passes failed, for the record of the job that calls it.';

select pg_temp.patch('public.session_notices_dispatch(integer)', array[
  array[$a$  v_ending int := 0;$a$, $b$  v_passes jsonb;
  v_ending int := 0;$b$],
  array[$a$  -- one statement for all passes that end: when it fails, the notices that wait are still sent
  begin
    v_ending := public.session_pass_endings_queue(p_limit);$a$, $b$  -- each pass that ends is written on its own; when they cannot even be looked for, the notices that wait are still sent
  begin
    v_passes := public.session_pass_endings_queue(p_limit);
    v_ending := (v_passes ->> 'queued')::int;
    v_failures := v_failures || (v_passes -> 'failures');$b$]]);

select public.set_deskilo_schema_version(1532);
