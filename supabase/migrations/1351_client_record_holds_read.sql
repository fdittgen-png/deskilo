-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions a person calls; one function patched, which now takes a change it refused before. An app of the last
--  release calls neither of the new ones, and its own changes of a record are answered as before)
--
-- Whoever administers the client records sees the holds in place and names the policy a record is kept under.
--
--   * client_record_holds_v1: the holds in place, on one record or on the whole business: who placed it, when and why, and
--     of the record what the preview of a disposal shows of it: its client, kind, day of creation and state. It shows no
--     purpose and no content, and is therefore no read of a record. The hold on the whole business comes first, there is
--     one at most; then the others from the oldest on, in pages of fifty.
--   * client_record_policies_v1: the policies that may be named for a record now, for whoever administers the records or
--     writes them: name, kind, months and action. A retired policy, one not yet in force on the business's own day and one
--     without a period are left out: a record under one of them stays to review.
--   * client_record_update_v1: whoever administers the records names a policy on an active record too, without the right to
--     write. It is that one change alone: beside any other, and to take a policy away, the right to write is needed as before.
-- Refusals: DKN01 the page is closed; DKO01 the key of a page (page_key).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── 1. the holds in place ─────────────────────────────────────────────────────────────────────────────────────────────
-- One page of the holds in place. [p_after] is the key the last page gave under next: the time and the id of its last hold.
create or replace function public.client_record_holds_v1(p_workspace_id uuid, p_after jsonb default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  -- a technical size of one answer, not a choice of the business
  c_page constant integer := 50;
  -- the first page starts after a key before every hold, so that every page is asked the same way
  v_at timestamptz := '-infinity';
  v_id uuid := '00000000-0000-0000-0000-000000000000';
  v_answer jsonb;
begin
  -- the refusal comes before the key is looked at
  perform public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  if p_after is not null then
    begin
      v_at := (p_after ->> 'placed_at')::timestamptz;
      v_id := (p_after ->> 'id')::uuid;
    exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow then
      v_at := null;
    end;
    if v_at is null or v_id is null then
      raise exception 'the next page is asked by the key the last one gave' using errcode = 'DKO01', detail = 'page_key';
    end if;
  end if;
  -- The hold on the business stands on the first page and is never the last of a full one, so a key is always that of a
  -- hold on a record. The row past the page only says that there is a next one.
  with page as (
    select h.id, h.record_id, h.reason, h.placed_by_member_id, h.placed_at,
           row_number() over (order by h.record_id is not null, h.placed_at, h.id) as place
      from public.client_record_holds h
     where h.workspace_id = p_workspace_id and h.released_at is null
       and case when h.record_id is null then p_after is null else (h.placed_at, h.id) > (v_at, v_id) end
     order by place limit c_page + 1),
  -- the names as the other lists of the records say them: who placed it, also if they have left, and null once their
  -- account carries none; the client as in the preview of a disposal
  told as (
    select p.place, p.id, p.placed_at,
           jsonb_build_object('id', p.id, 'scope', case when p.record_id is null then 'business' else 'record' end,
             'placed_by_name', nullif(public.account_display_name(b.user_id), ''), 'placed_at', p.placed_at, 'reason', p.reason,
             'record', case when p.record_id is not null then
               jsonb_build_object('record_id', r.id, 'member_id', r.member_id,
                 'member_name', coalesce(nullif(public.account_display_name(c.user_id), ''),
                                         nullif(public.billing_party_display_name(c.id), '')),
                 'category', r.category, 'created_at', r.created_at, 'state', r.state) end) as told
      from page p
      left join public.members b on b.workspace_id = p_workspace_id and b.id = p.placed_by_member_id
      left join public.client_records r on r.workspace_id = p_workspace_id and r.id = p.record_id
      left join public.members c on c.workspace_id = p_workspace_id and c.id = r.member_id)
  select jsonb_build_object(
           'items', coalesce(jsonb_agg(t.told order by t.place) filter (where t.place <= c_page), '[]'::jsonb),
           'next', case when count(*) > c_page
                        then (select jsonb_build_object('placed_at', l.placed_at, 'id', l.id) from told l where l.place = c_page) end)
    into v_answer from told t;
  return v_answer;
end;
$fn$;
revoke execute on function public.client_record_holds_v1(uuid, jsonb) from public, anon;
grant execute on function public.client_record_holds_v1(uuid, jsonb) to authenticated;

-- ── 2. the policies that may be named ─────────────────────────────────────────────────────────────────────────────────
-- The policies a record can be kept under from now on, by name. Their basis stays with whoever sets the policies.
create or replace function public.client_record_policies_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  -- either right opens the page; the door asks for the one the person has, and refuses who has neither
  perform public.command_actor(p_workspace_id,
                               case when public.has_permission(p_workspace_id, 'administerClientRecords')
                                    then 'administerClientRecords' else 'writeClientRecords' end, 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  return jsonb_build_object('items', coalesce((
    select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'category', p.category, 'period_months', p.period_months,
                                        'action', p.end_action) order by lower(p.name), p.id)
      from public.retention_policies p
     where p.workspace_id = p_workspace_id and p.retired_at is null and p.period_months is not null
       and (p.effective_from is null or p.effective_from <= public.workspace_today(p_workspace_id))), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.client_record_policies_v1(uuid) from public, anon;
grant execute on function public.client_record_policies_v1(uuid) to authenticated;

-- ── 3. a policy named on an active record ─────────────────────────────────────────────────────────────────────────────
do $patch$
declare
  v text;
begin
  v := pg_temp.anchor_replace(pg_get_functiondef('public.client_record_update_v1(uuid, uuid, uuid, integer, jsonb)'::regprocedure),
    $a$  -- whether a policy is named and nothing else asked: the one change an archived record takes$a$,
    $b$  -- whether a policy is named and nothing else asked: the one change an archived record takes, and the one that
  -- whoever administers the records makes without the right to write$b$);
  v := pg_temp.anchor_replace(v,
    $a$    -- an administrator without the right to write passed the door for an archived record only
    perform public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                 'this page is closed to you', 'this page is closed to you');$a$,
    $b$    -- the rights are asked again: the lock above may have waited while one was taken away
    if not (v_policy_only and public.has_permission(p_workspace_id, 'administerClientRecords')) then
      perform public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                   'this page is closed to you', 'this page is closed to you');
    end if;$b$);
  if v is null then raise exception 'client_record_update_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;
end;
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1351);
