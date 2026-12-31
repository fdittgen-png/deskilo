-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_refused_now()
 RETURNS SETOF identity_status_outbox
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select o.*
    from public.identity_status_outbox o
    join public.enrolled_installations e on e.installation_id = o.target_installation_id and e.enabled
   where o.state = 'refused' and o.handled_at is null
     and not exists (select 1 from public.identity_status_outbox n
                      where n.target_installation_id = o.target_installation_id and n.issuer = o.issuer
                        and n.subject = o.subject and n.revision > o.revision and n.state <> 'expired');
$function$
