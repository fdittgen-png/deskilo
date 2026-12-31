-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Four more things that stopped halfway outside DesKilo are told to whoever may act on them.
--
--   * stopped_outside_v1 knows three more sources. accountingUnclear: documents of which nobody knows whether they stand correctly in the
--     accounting, for manageBilling with viewFinances. passNotices and roomNotices: a notice that a pass ends, or that a room was
--     reserved or moved, that did not arrive and is still true, for viewRoster. accountingTransfers says the year too, one line for each.
--   * That the home server refused a membership is kept with the membership, not with the message, which is deleted when its time ends.
--     It goes when that server accepts the membership, when a newer one replaces it, or when an operator settles it with a note.
--   * instance_refused_memberships_v1 tells the operator which server refused, how many, since when, and whether they are ended ones. It
--     names no person and no business. instance_refused_statuses_settle_v1 settles them too, and instance_settled_statuses_v1 lists both.
--   * Nothing is sent, repeated or settled by itself that was not before.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── what stopped halfway in a business ──────────────────────────────────────────────────────────────────────
-- The notices that did not arrive are few among all that were sent; this finds them without reading the others.
create index if not exists session_notice_deliveries_not_arrived
  on public.session_notice_deliveries (workspace_id, kind) where state in ('failed', 'unknown');
-- Whether a pass was renewed is asked for each of them: the passes of one person, without reading all of the business.
create index if not exists session_entitlements_of_person
  on public.session_entitlements (workspace_id, member_id) where state in ('pending', 'active');

do $do$
declare
  v_def text := pg_get_functiondef('public.stopped_outside_of(uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$    when 'accountingTransfers' then '{manageBilling,viewFinances}' end;$a$,
    $a$    when 'accountingTransfers' then '{manageBilling,viewFinances}'
    when 'accountingUnclear' then '{manageBilling,viewFinances}'
    when 'passNotices' then '{viewRoster}'
    when 'roomNotices' then '{viewRoster}' end;$a$);
  -- the page shows the transfers of one year: those that failed are told by year too, so that the line says which one to open
  v_def := pg_temp.anchor_replace(v_def, $a$its transfers wait for it. One fault usually stops many: one line.
      select jsonb_agg(to_jsonb(x)) into v_said from (
        select 'transfer' as what,$a$, $a$its transfers wait for it. One fault usually stops many: one line
      -- for each year, with the year as its id, because the page shows the transfers of one year.
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select to_char(d.event_date, 'YYYY') as id, 'transfer' as what,$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$d.status = 'failed' and c.status = 'connected' and c.revoked_at is null
        having count(*) > 0) x;
  end case;$a$, $a$d.status = 'failed' and c.status = 'connected' and c.revoked_at is null
         group by to_char(d.event_date, 'YYYY')) x;
    when 'accountingUnclear' then
      -- no answer, a copy that differs or several copies; and a run that broke off after sending. The page shows the transfers of one
      -- year, so each year is a line of its own, with the year as its id.
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select to_char(d.event_date, 'YYYY') as id, 'unclear' as what, min(coalesce(d.sent_at, d.created_datetime)) as since, count(*) as count, -- real time: when it left DesKilo
               case when count(*) = 1 then min(d.document_number collate "C") end as label
          from public.accounting_deliveries d
          join public.accounting_connections c on c.id = d.connection_id and c.workspace_id = d.workspace_id
         where d.workspace_id = p_workspace_id and c.status = 'connected' and c.revoked_at is null
           and (d.status = 'conflict'
                or (d.status = 'sent' and coalesce(d.sent_at, d.created_datetime) <= now() - c_answer_after)) -- real time: the answer of an accounting program
         group by to_char(d.event_date, 'YYYY')) x;
    when 'passNotices' then
      -- the passes that still run are found first, and only their notices are asked whether they are still true
      select jsonb_agg(to_jsonb(x)) into v_said from (
        select 'passNotice' as what, min(f.since) as since, count(distinct f.member_id) as count
          from (select n as notice, d.modified_datetime as since, d.member_id -- real time: when it left DesKilo
                  from public.session_notice_deliveries d
                  join public.session_notices n on n.id = d.notice_id and n.workspace_id = d.workspace_id
                  join public.session_entitlements e on e.id = n.entitlement_id and e.workspace_id = n.workspace_id
                 where d.workspace_id = p_workspace_id and d.kind = 'session_pass_ending' and d.state in ('failed', 'unknown')
                   and e.state = 'active' and e.valid_until >= (select public.workspace_today(p_workspace_id))
                   and exists (select 1 from public.push_config)
                offset 0) f
         where public.session_notice_drop_reason(f.notice) is null
        having count(*) > 0) x;
    when 'roomNotices' then
      -- the page shows the rooms of one day: the line opens the first day on which one of them is held
      select jsonb_agg(to_jsonb(x)) into v_said from (
        select 'roomNotice' as what, min(f.since) as since, count(distinct f.member_id) as count,
               to_char(min(f.starts_at) at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id), 'YYYY-MM-DD') as target
          from (select n as notice, d.modified_datetime as since, d.member_id, r.starts_at -- real time: when it left DesKilo
                  from public.session_notice_deliveries d
                  join public.session_notices n on n.id = d.notice_id and n.workspace_id = d.workspace_id
                  join public.session_room_reservations r on r.id = n.room_reservation_id and r.workspace_id = n.workspace_id
                 where d.workspace_id = p_workspace_id and d.kind in ('session_room_reserved', 'session_room_moved') and d.state in ('failed', 'unknown')
                   and r.state <> 'cancelled' and r.ends_at > (select public.business_now(p_workspace_id))
                   and exists (select 1 from public.push_config)
                offset 0) f
         where public.session_notice_drop_reason(f.notice) is null
        having count(*) > 0) x;
  end case;$a$);
  if v_def is null then raise exception 'stopped_outside_of: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;

-- ── what the home server refused of the memberships ─────────────────────────────────────────────────────────
-- audience: all row readers (no app role reads membership_fact_state itself, instance_refused_memberships_v1 answers for it)
alter table public.membership_fact_state
  add column if not exists refused_at timestamptz,
  add column if not exists refused_by_installation_id uuid,
  add column if not exists refusal_id uuid,
  add column if not exists handled_at timestamptz,
  add column if not exists handled_by uuid references auth.users(id) on delete set null,
  add column if not exists handled_note text;
alter table public.membership_fact_state drop constraint if exists membership_fact_state_refused_check;
alter table public.membership_fact_state add constraint membership_fact_state_refused_check
  check ((refused_at is null) = (refused_by_installation_id is null) and (refused_at is null) = (refusal_id is null));
alter table public.membership_fact_state drop constraint if exists membership_fact_state_handled_check;
alter table public.membership_fact_state add constraint membership_fact_state_handled_check
  check ((handled_at is null) = (handled_note is null) and (handled_at is null or refused_at is not null) and char_length(handled_note) between 1 and 500);
comment on column public.membership_fact_state.refused_at is 'When the home server first refused this revision; null while it never did, or accepted it since.';
comment on column public.membership_fact_state.refused_by_installation_id is 'The home server that refused it: one that is the home server no longer is not spoken of.';
comment on column public.membership_fact_state.refusal_id is 'Names the refusal for whoever settles it, without naming the person or the business.';
comment on column public.membership_fact_state.handled_at is 'When an operator settled the refusal with the operator of the home server; null while it waits.';
comment on column public.membership_fact_state.handled_by is 'The operator who settled it; null once that account is gone.';
comment on column public.membership_fact_state.handled_note is 'With whom and how it was settled, in the words of the operator.';

-- A newer revision is another membership to the home server: what it said about the older one, and how that was settled, goes.
create or replace function public.membership_fact_refusal_ends()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.refused_at := null;
  new.refused_by_installation_id := null;
  new.refusal_id := null;
  new.handled_at := null;
  new.handled_by := null;
  new.handled_note := null;
  return new;
end;
$function$;
revoke execute on function public.membership_fact_refusal_ends() from public, anon, authenticated, service_role;
comment on function public.membership_fact_refusal_ends() is 'Forgets the refusal of a membership when a newer revision replaces it.';
drop trigger if exists membership_fact_refusal_ends on public.membership_fact_state;
create trigger membership_fact_refusal_ends before update on public.membership_fact_state
  for each row when (new.revision is distinct from old.revision) execute function public.membership_fact_refusal_ends();

-- Keeps with the membership what the home server said to one message. The first refusal of a revision stays as it is while the same one
-- is refused again; an acceptance ends it. An answer about an older revision, or one that a later message has overtaken, says nothing.
create or replace function public.membership_fact_answered(p_event uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o public.membership_fact_outbox;
begin
  select * into o from public.membership_fact_outbox where event_id = p_event and state in ('delivered', 'refused');
  if o.event_id is null
     or exists (select 1 from public.membership_fact_outbox n
                 where n.issuer = o.issuer and n.subject = o.subject and n.network_id = o.network_id and n.revision = o.revision
                   and n.state in ('delivered', 'refused') and n.asserted_at > o.asserted_at) then
    return;
  end if;
  -- an ended membership that the home server does not hold leaves nothing to do there
  if o.state = 'refused' and not (o.status = 'tombstone' and o.outcome = 'unlinked_subject') then
    update public.membership_fact_state s
       set refused_at = now(), refused_by_installation_id = o.target_installation_id, refusal_id = gen_random_uuid(), -- real time: the answer of the home server
           handled_at = null, handled_by = null, handled_note = null
     where s.issuer = o.issuer and s.subject = o.subject and s.network_id = o.network_id and s.revision = o.revision
       and s.refused_by_installation_id is distinct from o.target_installation_id;
  else
    update public.membership_fact_state s
       set refused_at = null, refused_by_installation_id = null, refusal_id = null, handled_at = null, handled_by = null, handled_note = null
     where s.issuer = o.issuer and s.subject = o.subject and s.network_id = o.network_id and s.revision = o.revision
       and s.refused_at is not null;
  end if;
end;
$function$;
revoke execute on function public.membership_fact_answered(uuid) from public, anon, authenticated, service_role;
comment on function public.membership_fact_answered(uuid) is 'Keeps with a membership that the home server refused it, or forgets it once it is accepted.';

do $do$
declare
  v_def text := pg_get_functiondef('public.membership_fact_drain()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$        v_settled := v_settled + 1;$a$, $a$        perform public.membership_fact_answered(v_row.event_id);
        v_settled := v_settled + 1;$a$);
  if v_def is null then raise exception 'membership_fact_drain: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
  -- the operator settles both kinds with one form, by the ids that were shown
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.instance_refused_statuses_settle_v1(uuid[], text)'::regprocedure),
    $a$  v_settled int;$a$, $a$  v_settled int;
  v_memberships int;$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$  return jsonb_build_object('settled', v_settled);$a$, $a$  update public.membership_fact_state s
     set handled_at = now(), handled_by = auth.uid(), handled_note = v_note -- real time: when the operator settled it
   where s.refusal_id = any(p_messages) and s.handled_at is null;
  get diagnostics v_memberships = row_count;
  return jsonb_build_object('settled', v_settled + v_memberships);$a$);
  if v_def is null then raise exception 'instance_refused_statuses_settle_v1: an anchor is not there once' using errcode = 'DKN02'; end if;
  execute v_def;
end $do$;
comment on function public.instance_refused_statuses_settle_v1(uuid[], text) is 'Records that refused status messages or refused memberships were settled with the operator of the other server; sends nothing; the operator only.';

-- For the operator: what the home server refused of the memberships here, those that go on and those that ended apart, because an ended
-- one is not sent again. The ids name the refusals, so that settling them means the ones that were shown.
create or replace function public.instance_refused_memberships_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((select jsonb_agg(jsonb_build_object('server', x.home_origin, 'ended', x.ended, 'since', x.since,
                                                       'count', x.count, 'messages', x.refusals) order by x.ended)
    from (select h.home_origin, s.status = 'tombstone' as ended, min(s.refused_at) as since, count(*) as count,
                 jsonb_agg(s.refusal_id order by s.refused_at, s.refusal_id) as refusals
            from public.membership_fact_state s
            join public.membership_fact_home() h on h.home_installation_id = s.refused_by_installation_id
           where s.refused_at is not null and s.handled_at is null
           group by h.home_origin, s.status = 'tombstone') x), '[]'::jsonb);
end;
$function$;
revoke execute on function public.instance_refused_memberships_v1() from public, anon;
grant execute on function public.instance_refused_memberships_v1() to authenticated;
comment on function public.instance_refused_memberships_v1() is 'Which memberships the home server refused, counted, for the operator; it names no person and no business.';

-- restates 1567
-- For the operator: what was settled last, the newest first: the server, which kind, how many, the note, who and when.
create or replace function public.instance_settled_statuses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((select jsonb_agg(jsonb_build_object('server', x.origin, 'kind', x.kind, 'count', x.count, 'note', x.handled_note, 'at', x.handled_at,
      'who', coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), split_part(u.email, '@', 1)))
      order by x.handled_at desc, x.origin collate "C", x.kind collate "C")
    from (select y.origin, y.kind, y.handled_note, y.handled_at, y.handled_by, count(*) as count
            from (select e.origin, 'status' as kind, o.handled_note, o.handled_at, o.handled_by
                    from public.identity_status_outbox o
                    join public.enrolled_installations e on e.installation_id = o.target_installation_id
                   where o.handled_at is not null
                  union all
                  select h.home_origin, case when s.status = 'tombstone' then 'endedMembership' else 'membership' end, s.handled_note, s.handled_at, s.handled_by
                    from public.membership_fact_state s
                    join public.membership_fact_home() h on h.home_installation_id = s.refused_by_installation_id
                   where s.handled_at is not null) y
           group by y.origin, y.kind, y.handled_note, y.handled_at, y.handled_by
           order by y.handled_at desc, y.origin collate "C", y.kind collate "C"
           limit 20) x
    left join auth.users u on u.id = x.handled_by
    left join public.profiles p on p.id = x.handled_by), '[]'::jsonb);
end;
$function$;
revoke execute on function public.instance_settled_statuses_v1() from public, anon;
grant execute on function public.instance_settled_statuses_v1() to authenticated;
comment on function public.instance_settled_statuses_v1() is 'The refused status messages and memberships that operators settled, with kind, note, name and time, for the operator; it names no person they are about.';

select public.set_deskilo_schema_version(1569);
