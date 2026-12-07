-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioners_consent_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_self boolean := new.member_id is not null and exists (
    select 1 from public.members m where m.workspace_id = new.workspace_id and m.id = new.member_id and m.user_id = auth.uid());
begin
  -- the link to a member is written by #3855's link command under its own authorization, never by whoever manages the services
  if auth.uid() is not null and coalesce(current_setting('deskilo.role_link', true), '') <> 'on'
     and new.member_id is distinct from (case when tg_op = 'UPDATE' then old.member_id end) then
    raise exception 'a practitioner is linked to a member through the link command' using errcode = 'DKO01', detail = 'member_link_elsewhere';
  end if;
  -- a new link, whoever writes it, starts without consent: the consent given for another link or none is not this member's
  if new.member_id is not null
     and (tg_op = 'INSERT' or new.member_id is distinct from old.member_id) then
    new.public_consent := false;
  end if;
  if new.member_id is null or auth.uid() is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and not v_self
     and (new.display_name is distinct from old.display_name or new.public_lines is distinct from old.public_lines
          or new.member_id is distinct from old.member_id) then
    new.public_consent := false;
  end if;
  if new.public_consent and not v_self and (tg_op = 'INSERT' or not old.public_consent) then
    raise exception 'only the practitioner gives their consent to the public page' using errcode = 'DKO01', detail = 'consent_self_only';
  end if;
  return new;
end;
$function$
