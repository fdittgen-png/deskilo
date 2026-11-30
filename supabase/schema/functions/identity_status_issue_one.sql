-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_issue_one(p_subject text, p_status text, p_target uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_issuer text;
  v_until timestamptz := now() + make_interval(secs =>
    (public.setting_value(null, 'identity.status_assertion_lifetime_seconds') #>> '{}')::int);
  v_event uuid := gen_random_uuid();
  v_revision bigint;
begin
  select issuer into v_issuer from public.identity_authority where kind = 'native';
  if v_issuer is null then
    return 0;
  end if;
  v_revision := nextval('public.identity_status_revision');
  insert into public.identity_status_outbox (event_id, target_installation_id, issuer,
    subject, revision, status, issued_at, valid_until, body)
  values (v_event, p_target, v_issuer, p_subject, v_revision, p_status, now(), v_until,
    jsonb_build_object('protocol', 1, 'kind', 'identity_status', 'event_id', v_event,
      'source_installation_id', public.installation_id(),
      'target_installation_id', p_target, 'issuer', v_issuer, 'subject', p_subject,
      'revision', v_revision, 'status', p_status, 'issued_at', now(), 'valid_until', v_until));
  return 1;
end;
$function$
