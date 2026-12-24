-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_account_v1(p_workspace_id uuid, p_practitioner_id uuid, p_member_id uuid, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_p public.session_practitioners;
  v_open text := coalesce(current_setting('deskilo.role_link', true), '');
  v_before uuid;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    p_refusal => 'a teacher is linked to an account by whoever manages the services and the members, never by an assistant',
    p_off_refusal => 'the sessions are off', p_off_code => 'DKN01');
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'a teacher is linked to an account by whoever manages the services and the members' using errcode = 'DKN01';
  end if;
  select * into v_p from public.session_practitioners p
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id for update;
  -- a retired teacher gets no account; the one they have can be taken back
  if v_p.id is null or (v_p.retired_at is not null and p_member_id is not null) then
    raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
  end if;
  if p_expected_revision is distinct from v_p.revision then
    raise exception 'the practitioner changed since it was read' using errcode = 'DKO05', detail = 'practitioner_changed';
  end if;
  if p_member_id is not distinct from v_p.member_id then
    return jsonb_build_object('member_id', v_p.member_id, 'revision', v_p.revision);
  end if;
  if p_member_id is not null and not exists (
      select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id and m.status = 'active') then
    raise exception 'not an active member of this business' using errcode = 'DKO01', detail = 'account_unknown';
  end if;
  v_before := v_p.member_id;
  begin
    -- the rule on links is opened for this one row and closed again
    perform set_config('deskilo.role_link', 'on', true);
    -- the consent to the public page was the person's of the link before: it ends with that link, also when nobody follows
    update public.session_practitioners set member_id = p_member_id, public_consent = false where id = v_p.id returning * into v_p;
    perform set_config('deskilo.role_link', v_open, true);
  exception when unique_violation then
    -- session_practitioners_one_member: one member is one teacher
    raise exception 'the member is another practitioner already' using errcode = 'DKO01', detail = 'account_taken';
  end;
  if v_before is not null then
    perform public.session_practitioner_account_notice(p_workspace_id, v_p.id, v_before, false);
  end if;
  if p_member_id is not null then
    perform public.session_practitioner_account_notice(p_workspace_id, v_p.id, p_member_id, true);
  end if;
  return jsonb_build_object('member_id', v_p.member_id, 'revision', v_p.revision);
end;
$function$
