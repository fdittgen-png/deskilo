-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns on party_links; two new functions; party_links_v1 restated with the grant; nothing stored changes)
--
-- #4690 step 4 -- the freelancer's read of the classes held. A teacher linked to the DesKilo business they run (1108)
-- reads nothing by the link alone. The host grants that business, explicitly, the classes the teacher held and their
-- hours; that business reads them through one function, beside the host as its billing customer, to invoice it.
--
--   * `party_links.hours_shared_at` / `hours_shared_by`: the host's grant, on a confirmed teacher link only -- when,
--     and who of the host granted it. Withdrawn, both go back to null. A grant reads nothing once its link is no longer
--     confirmed: the read asks for both.
--   * `share_party_link_hours_v1(link, share)`: the host, under manageServices (never an assistant); a link that is
--     not a confirmed teacher link of the caller's business is unknown (DKU04). The same answer again changes nothing.
--   * `party_link_hours_v1(ws, host, from, to)`: whoever reads the business's billing customers (manageBillingCustomers,
--     issueInvoices or viewFinances; never an assistant), for one host and a span of at most 366 days of the host's
--     calendar (DKU07). For each teacher the host shares: the teacher's name and the classes held -- a session of that
--     teacher that ended by now and was not cancelled, draft or expired: its day, start, end, minutes and service name.
--     Nothing else of the host: no room, no participant, no price. Without a confirmed teacher link of the host to the
--     business that shares its hours, it is refused (DKU04): a business learns nothing of a host that shares nothing.

-- ── the grant ───────────────────────────────────────────────────────────
-- audience: all row readers (who manages the teachers sees whether their hours are shared)
alter table public.party_links
  add column hours_shared_at timestamptz,
  add column hours_shared_by uuid,
  add constraint party_links_hours_shared_by_fk foreign key (workspace_id, hours_shared_by)
    references public.members(workspace_id, id) on delete set null (hours_shared_by),
  add constraint party_links_hours_teacher_only check (hours_shared_at is null or subject_kind = 'teacher'),
  add constraint party_links_hours_shared_by_when check (hours_shared_by is null or hours_shared_at is not null);

create or replace function public.share_party_link_hours_v1(p_link_id uuid, p_share boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.party_links;
  v_me uuid;
begin
  if public.mcp_is_delegated() then
    raise exception 'only someone who manages the teachers shares their hours' using errcode = 'DKN01';
  end if;
  select * into l from public.party_links where id = p_link_id for update;
  if l.id is null or l.subject_kind <> 'teacher' or l.state <> 'confirmed'
     or not public.has_permission(l.workspace_id, 'manageServices') then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  if p_share is null then
    raise exception 'a grant shares or withdraws' using errcode = 'DKU07';
  end if;
  if p_share = (l.hours_shared_at is not null) then
    return jsonb_build_object('link_id', l.id, 'hours_shared', p_share, 'changed', false);
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.party_links
     set hours_shared_at = case when p_share then now() end, hours_shared_by = case when p_share then v_me end
   where id = l.id;
  return jsonb_build_object('link_id', l.id, 'hours_shared', p_share, 'changed', true);
end;
$fn$;
revoke execute on function public.share_party_link_hours_v1(uuid, boolean) from public, anon;
grant execute on function public.share_party_link_hours_v1(uuid, boolean) to authenticated;

-- the host's links of one kind, each with the business's name once it confirmed, and whether the teacher's hours are
-- shared with it
-- restates 1108
create or replace function public.party_links_v1(p_workspace_id uuid, p_kind text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or public.party_link_right(p_kind) is null
     or not public.has_permission(p_workspace_id, public.party_link_right(p_kind)) then
    raise exception 'only whoever manages the teachers or the suppliers reads their links' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.party_link_answer(l, false) - 'replayed'
                     || jsonb_build_object('business', case when l.state = 'confirmed' then w.name end,
                                           'hours_shared', l.hours_shared_at is not null)
                     order by l.requested_at desc, l.id)
      from public.party_links l join public.workspaces w on w.id = l.target_workspace_id
     where l.workspace_id = p_workspace_id and l.subject_kind = p_kind), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_links_v1(uuid, text) from public, anon;
grant execute on function public.party_links_v1(uuid, text) to authenticated;

-- ── the read ────────────────────────────────────────────────────────────
create or replace function public.party_link_hours_v1(
  p_workspace_id uuid, p_host_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tz text;
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'only whoever reads the business''s customers reads the hours shared with it' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'a span of at most a year' using errcode = 'DKU07';
  end if;
  if not exists (select 1 from public.party_links l
                  where l.workspace_id = p_host_workspace_id and l.target_workspace_id = p_workspace_id
                    and l.subject_kind = 'teacher' and l.state = 'confirmed' and l.hours_shared_at is not null) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_host_workspace_id;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'link_id', l.id, 'teacher', p.display_name,
             'classes', coalesce((
               select jsonb_agg(jsonb_build_object(
                        'day', (s.starts_at at time zone v_tz)::date, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
                        'minutes', (extract(epoch from s.ends_at - s.starts_at) / 60)::int, 'service', sv.name)
                      order by s.starts_at, s.id)
                 from public.sessions s join public.services sv on sv.id = s.service_id
                where s.workspace_id = l.workspace_id and s.practitioner_id = l.practitioner_id
                  and s.state in ('scheduled', 'held_for_payment', 'completed') and s.ends_at <= now()
                  and (s.starts_at at time zone v_tz)::date between p_from and p_to), '[]'::jsonb))
           order by p.display_name, l.id)
      from public.party_links l join public.session_practitioners p on p.id = l.practitioner_id
     where l.workspace_id = p_host_workspace_id and l.target_workspace_id = p_workspace_id
       and l.subject_kind = 'teacher' and l.state = 'confirmed' and l.hours_shared_at is not null), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_link_hours_v1(uuid, uuid, date, date) from public, anon;
grant execute on function public.party_link_hours_v1(uuid, uuid, date, date) to authenticated;

select public.set_deskilo_schema_version(1110);
