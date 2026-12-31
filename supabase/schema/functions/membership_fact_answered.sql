-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_answered(p_event uuid)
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
$function$
