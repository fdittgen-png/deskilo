-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new keys in the answer about a code, new functions; an app of the last release reads neither and shows what it showed)
--
-- Who joins with a code reads the plan they will be on and its price for a month before they join. Who is paused
-- without a decision gets one entry with the first day and the day the membership is taken up again: at once, also for a pause
-- planned for a later day. And who has left a business finds it again among their own data, as long as something of theirs is kept there.

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end
$fn$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- ── 1. the price of a plan ──────────────────────────────────────────────────────────────────────────────────────────
-- What a share costs a month in a business: the fee of the band it falls in; null where no band covers it.
create or replace function public.plan_month_fee(p_workspace_id uuid, p_share int)
returns bigint language sql stable security definer set search_path = public as $fn$
  select b.fee_cents::bigint from public.fee_bands b
   where b.workspace_id = p_workspace_id and b.from_pct < p_share and p_share <= b.to_pct
   limit 1;
$fn$;
revoke execute on function public.plan_month_fee(uuid, int) from public, anon, authenticated;

-- The plan somebody who joins this business begins with, and its price: nothing where the business charges no plan. A record
-- the business kept for the person ([p_member_id]) brings its own share, unless that person had left: then they begin as a
-- new member. Where a price was agreed with them the share stands alone, as the general price is not theirs.
create or replace function public.joining_plan(p_workspace_id uuid, p_member_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_share int;
  v_fee bigint;
  v_deal boolean := false;
begin
  if not public.feature_effective(p_workspace_id, 'moneyTab') then return '{}'::jsonb; end if;
  select m.subscription_pct into v_share from public.members m
   where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status <> 'exited';
  if v_share is not null then
    v_deal := public.feature_effective(p_workspace_id, 'priceNegotiations')
      and (public.member_deal_in(p_member_id, date_trunc('month', public.workspace_today(p_workspace_id))::date)).id is not null;
  end if;
  v_share := coalesce(v_share, public.new_member_share(p_workspace_id));
  v_fee := public.plan_month_fee(p_workspace_id, v_share);
  if coalesce(v_fee, 0) = 0 then return '{}'::jsonb; end if;
  if v_deal then return jsonb_build_object('plan_pct', v_share); end if;
  return jsonb_build_object('plan_pct', v_share, 'plan_month_minor', v_fee,
    'currency_code', (select w.currency_code from public.workspaces w where w.id = p_workspace_id));
end;
$fn$;
revoke execute on function public.joining_plan(uuid, uuid) from public, anon, authenticated;

do $patch$
declare
  v_def text;
begin
  -- the people whose plan nobody chose are priced by the same function
  v_def := pg_temp.place_replace(pg_get_functiondef('public.unchosen_plan_people(uuid)'::regprocedure),
    $p$coalesce\(\(select\s+b\.fee_cents\s+from\s+public\.fee_bands\s+b\s+where\s+b\.workspace_id\s*=\s*m\.workspace_id\s+and\s+b\.from_pct\s*<\s*m\.subscription_pct\s+and\s+m\.subscription_pct\s*<=\s*b\.to_pct\s+limit\s+1\),\s*0\)::bigint$p$,
    $n$coalesce(public.plan_month_fee(m.workspace_id, m.subscription_pct), 0)$n$);
  if v_def is null then raise exception 'unchosen_plan_people: the price was not found' using errcode = 'DKN02'; end if;
  execute v_def;

  -- only a code that can be used says the plan: every other answer stays as it was
  v_def := pg_temp.place_replace(pg_get_functiondef('public.invitation_state(text)'::regprocedure),
    $p$(return\s+v_public\s*\|\|\s*jsonb_build_object\('state',\s*'valid',\s*'requires_approval',\s*true\));$p$,
    $n$\1 || public.joining_plan(v_ws.id, v_inv.member_id);$n$);
  if v_def is null then raise exception 'invitation_state: the answer for a valid code was not found' using errcode = 'DKN02'; end if;
  execute v_def;

  -- ── 2. a pause nobody has to decide ────────────────────────────────────────────────────────────────────────────────
  -- planned for a later day it is told when it is planned, as one that waits for a decision; the change names its entry, so
  -- its first day writes no second one. The day the membership is taken up again is told when it comes
  v_def := pg_temp.place_replace(pg_get_functiondef('public.schedule_member_pause(uuid, date, date, uuid)'::regprocedure),
    $p$return\s+jsonb_build_object\('change_id',\s*v_id,\s*'state',\s*public\.apply_member_term_change\(v_id\)\)$p$,
    $n$v_state := public.apply_member_term_change(v_id);
  if v_state = 'scheduled' then
    v_event := public.record_applied_event(v_m.workspace_id, 'member_status_change', v_actor.id, p_member_id,
      jsonb_build_object('member_id', p_member_id, 'before', v_m.status, 'after', 'paused',
        'change_id', v_id, 'effective_on', p_from, 'until', p_to));
    update public.member_term_changes set event_id = v_event where id = v_id;
  end if;
  return jsonb_build_object('change_id', v_id, 'state', v_state)$n$);
  if v_def is null then raise exception 'schedule_member_pause: its end was not found' using errcode = 'DKN02'; end if;
  execute v_def;

  -- a pause that applies at once has its entry from here; it says too when the membership is taken up again
  v_def := pg_temp.place_replace(pg_get_functiondef('public.apply_member_term_change(uuid)'::regprocedure),
    $p$('effective_on',\s*v_c\.due_on\))(\);\s+end\s+if;\s+return\s+'applied';)$p$,
    $n$\1
        || case when v_c.kind = 'status' and v_c.to_status = 'paused' then jsonb_build_object('until',
             (select e.due_on from public.member_term_changes e
               where e.group_id = v_c.group_id and e.id <> v_c.id and e.to_status = 'active' limit 1))
           else '{}'::jsonb end\2$n$);
  if v_def is null then raise exception 'apply_member_term_change: its entry was not found' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- ── 3. the businesses one has left ──────────────────────────────────────────────────────────────────────────────────
-- The businesses the caller has left and has not had erased: name and side, by name. What is kept there and until when is the
-- answer of preview_my_erasure, asked for one of them.
create or replace function public.my_left_businesses_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('workspace_id', w.id, 'name', w.name, 'environment', w.environment)
                     order by w.name collate "C", w.id)
      from public.members m join public.workspaces w on w.id = m.workspace_id
     where m.user_id = auth.uid() and m.status = 'exited' and not public.member_erased(m.id)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.my_left_businesses_v1() from public, anon;
grant execute on function public.my_left_businesses_v1() to authenticated;

select public.set_deskilo_schema_version(1609);
