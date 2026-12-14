-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three columns on counter_till_sessions, counter_session_close_v1 restated with two defaulted parameters, two
-- anchored patches; no row changes)
--
-- #4961 -- a manager closes a drawer while a device still holds offline sales of the session it has not sent (the close
-- sheet's "Close anyway", landed in the app before this file). Until now the close kept no trace of it. From here:
--   * the session records that it was closed anyway, and what the device said it held: the number of sales and their
--     cash, or nothing when the device could not read its offline store (it then knows neither);
--   * only someone who may manage the sites (the till's managers, as counter_till_save_v3) closes anyway;
--   * the till journal's till_closed line and the day close's session rows carry the same facts.
-- A close without the exception is unchanged, its replay digest included.

-- ── 1. the facts on the session ──────────────────────────────────────────────
-- audience: all row readers (whoever reads a session reads how it was closed, as its counted amount and difference)
alter table public.counter_till_sessions
  add column if not exists closed_with_unsent boolean not null default false,
  add column if not exists unsent_count integer,
  add column if not exists unsent_minor bigint;

alter table public.counter_till_sessions drop constraint if exists counter_till_sessions_unsent_check;
alter table public.counter_till_sessions add constraint counter_till_sessions_unsent_check check (
  (not closed_with_unsent and unsent_count is null and unsent_minor is null)
  or (closed_with_unsent and ((unsent_count is null and unsent_minor is null) or (unsent_count > 0 and unsent_minor >= 0))));

comment on column public.counter_till_sessions.closed_with_unsent is
  '#4961: a manager closed the session while a device held offline sales of it that were not sent';
comment on column public.counter_till_sessions.unsent_count is
  '#4961: how many unsent sales the closing device held; null when it could not read its offline store';
comment on column public.counter_till_sessions.unsent_minor is
  '#4961: the cash of those sales; null when the closing device could not read its offline store';

-- ── 2. the close takes the exception ─────────────────────────────────────────
drop function if exists public.counter_session_close_v1(uuid, uuid, uuid, bigint, jsonb, text, bigint);

create function public.counter_session_close_v1(
  p_workspace_id uuid,
  p_request_id uuid,
  p_session_id uuid,
  p_counted_minor bigint,
  p_denominations jsonb,
  p_difference_reason text,
  p_banked_minor bigint,
  p_closed_with_unsent boolean default false,
  p_unsent_count integer default null,
  p_unsent_minor bigint default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_session public.counter_till_sessions;
  v_cash jsonb;
  v_diff bigint;
  v_by_denomination boolean;
  v_anyway boolean := coalesce(p_closed_with_unsent, false);
  v_result jsonb;
begin
  v_me := public.counter_till_or_finance_actor(p_workspace_id);
  if p_request_id is null or p_session_id is null or p_counted_minor is null or p_counted_minor < 0
     or coalesce(p_banked_minor, 0) < 0 or coalesce(p_banked_minor, 0) > p_counted_minor then
    perform public.refuse('DKL02', '{"reason": "close_shape"}'::jsonb, 'a session is closed with a request id, its counted amount and what is banked');
  end if;
  -- #4961: the unsent sales come with the exception only, as a count and its cash or as neither
  if (p_unsent_count is null) <> (p_unsent_minor is null)
     or (p_unsent_count is not null and (not v_anyway or p_unsent_count <= 0 or p_unsent_minor < 0)) then
    perform public.refuse('DKL02', '{"reason": "unsent_shape"}'::jsonb, 'a close anyway names the unsent sales by their number and cash, or neither');
  end if;
  v_by_denomination := coalesce((public.setting_value(p_workspace_id, 'counter.count_by_denomination') #>> '{}')::boolean, false);
  if v_by_denomination and public.counter_denominations_total(p_denominations) is distinct from p_counted_minor then
    raise exception 'the drawer is counted by denomination and adds up' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'denominations')::text;
  end if;
  v_digest := md5(p_session_id::text || '|' || p_counted_minor::text || '|' || coalesce(p_denominations::text, '') || '|' || coalesce(p_difference_reason, '') || '|' || coalesce(p_banked_minor, 0)::text
    || case when v_anyway then '|anyway|' || coalesce(p_unsent_count::text, '') || '|' || coalesce(p_unsent_minor::text, '') else '' end);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_session_close', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- for update: a sale finalized in this session holds it for share, so it lands here only if it committed first
  select * into v_session from public.counter_till_sessions s where s.id = p_session_id and s.workspace_id = p_workspace_id for update;
  if v_session.id is null or v_session.state <> 'open' then
    raise exception 'this session is not open' using errcode = 'DKL12', detail = jsonb_build_object('reason', case when v_session.id is null then 'session_unknown' else 'closed' end)::text;
  end if;
  if v_session.opened_by_member_id is distinct from v_me and not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'a session is closed by whoever opened it, or by someone who may see the finances' using errcode = 'DKN01';
  end if;
  if v_anyway and not public.has_permission(p_workspace_id, 'manageSites') then
    raise exception 'a session is closed while sales wait on a device only by someone who manages the sites' using errcode = 'DKN01';
  end if;
  v_cash := public.counter_session_cash(v_session.id);
  v_diff := p_counted_minor - (v_cash ->> 'expected_minor')::bigint;
  if v_diff <> 0 and btrim(coalesce(p_difference_reason, '')) = '' then
    -- the figure is the expected cash seen through the counted one: only the finances are given it before the close is committed
    raise exception 'a difference is closed with its reason' using errcode = 'DKL13',
      detail = (jsonb_build_object('reason', 'difference_reason')
                || case when public.has_permission(p_workspace_id, 'viewFinances') then jsonb_build_object('difference_minor', v_diff::text) else '{}'::jsonb end)::text;
  end if;
  update public.counter_till_sessions set state = 'closed', closed_by_member_id = v_me, closed_at = now(), counted_minor = p_counted_minor,
         counted_denominations = case when v_by_denomination then p_denominations end, expected_minor = (v_cash ->> 'expected_minor')::bigint,
         difference_minor = v_diff, difference_reason = nullif(btrim(coalesce(p_difference_reason, '')), ''), banked_minor = coalesce(p_banked_minor, 0),
         unresolved_card_minor = (v_cash ->> 'unresolved_card_minor')::bigint,
         closed_with_unsent = v_anyway, unsent_count = p_unsent_count, unsent_minor = p_unsent_minor
   where id = v_session.id;
  v_result := jsonb_build_object('session_id', v_session.id, 'expected_minor', v_cash ->> 'expected_minor', 'counted_minor', p_counted_minor::text,
    'difference_minor', v_diff::text, 'banked_minor', coalesce(p_banked_minor, 0)::text, 'unresolved_card_minor', v_cash ->> 'unresolved_card_minor', 'replayed', false)
    || case when v_anyway then jsonb_build_object('closed_with_unsent', true, 'unsent_count', p_unsent_count::text, 'unsent_minor', p_unsent_minor::text) else '{}'::jsonb end;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_session_close', v_digest, v_result);
end;
$fn$;

revoke execute on function public.counter_session_close_v1(uuid, uuid, uuid, bigint, jsonb, text, bigint, boolean, integer, bigint) from public, anon;
grant execute on function public.counter_session_close_v1(uuid, uuid, uuid, bigint, jsonb, text, bigint, boolean, integer, bigint) to authenticated;

-- ── 3. the journal and the day close carry it ────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- the till_closed line names the exception only when there was one, so every other line keeps its payload
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_journal_on_event()'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    E'''expected_minor'', new.expected_minor, ''difference_minor'', new.difference_minor));',
    E'''expected_minor'', new.expected_minor, ''difference_minor'', new.difference_minor)\n                           || case when new.closed_with_unsent then jsonb_strip_nulls(jsonb_build_object(''closed_with_unsent'', true,\n                                ''unsent_count'', new.unsent_count, ''unsent_minor'', new.unsent_minor)) else ''{}''::jsonb end);');
  if v_new is null then
    raise exception '1178: counter_journal_on_event till_closed anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_day_close_v1(uuid, uuid, uuid, date)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    E'''unresolved_card_minor'', s.unresolved_card_minor::text) order by s.closed_at)',
    E'''unresolved_card_minor'', s.unresolved_card_minor::text)\n        || case when s.closed_with_unsent then jsonb_build_object(''closed_with_unsent'', true,\n             ''unsent_count'', s.unsent_count::text, ''unsent_minor'', s.unsent_minor::text) else ''{}''::jsonb end order by s.closed_at)');
  if v_new is null then
    raise exception '1178: counter_day_close_v1 sessions anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1178);
