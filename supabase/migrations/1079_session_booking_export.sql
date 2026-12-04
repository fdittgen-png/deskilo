-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (export_my_data is patched at an asserted anchor; one reader is added)
--
-- #3632 (S3, app part): a person's own sessions in their data export. export_my_data gains three keys: the bookings
-- they hold or held (every state, the rule version and deadline each was made under), the courses they are enrolled
-- in, and what they were told about a booking (a place held for them, a class called off).
--
-- session_places_v1: for the booking page, how many places of each session to come are taken and how many people wait.
-- A member sees only their own bookings (1065), so the count is read here, never a booking of anyone else.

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

do $patch$
declare
  v_def text;
  v_next text;
begin
  v_def := pg_get_functiondef('public.export_my_data(uuid)'::regprocedure);
  v_next := pg_temp.anchor_replace(v_def,
    $o$  ) || jsonb_build_object(
    'tax_exemption_certificates',$o$,
    $n$  ) || jsonb_build_object(
    -- #3632 -- the sessions they booked, the courses they are enrolled in, and what they were told about them.
    'session_bookings', (select coalesce(jsonb_agg(to_jsonb(b)), '[]'::jsonb)
                           from public.session_bookings b
                          where b.workspace_id = p_workspace_id and b.member_id = v_me.id),
    'session_enrolments', (select coalesce(jsonb_agg(to_jsonb(e)), '[]'::jsonb)
                             from public.session_enrolments e
                            where e.workspace_id = p_workspace_id and e.member_id = v_me.id),
    'session_notices', (select coalesce(jsonb_agg(to_jsonb(n)), '[]'::jsonb)
                          from public.session_notices n
                         where n.workspace_id = p_workspace_id and n.member_id = v_me.id)
  ) || jsonb_build_object(
    'tax_exemption_certificates',$n$);
  if v_next is null then raise exception '1079: the anchor of export_my_data is not found' using errcode = 'P0001'; end if;
  execute v_next;
end
$patch$;

create or replace function public.session_places_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table (session_id uuid, taken int, waiting int) language sql stable security definer set search_path = public as $fn$
  select s.id,
         (select count(*)::int from public.session_bookings b where b.session_id = s.id and b.state in ('booked', 'held', 'offered')),
         (select count(*)::int from public.session_bookings b where b.session_id = s.id and b.state = 'waiting')
    from public.sessions s
   where s.workspace_id = p_workspace_id and s.state = 'scheduled'
     and s.starts_at >= p_from and s.starts_at < p_to and p_to - p_from <= interval '62 days'
     and public.feature_effective(p_workspace_id, 'sessions')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
$fn$;
revoke execute on function public.session_places_v1(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.session_places_v1(uuid, timestamptz, timestamptz) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1079);
