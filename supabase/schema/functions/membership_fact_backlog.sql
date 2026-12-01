-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_backlog()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select concat_ws('|',
    (select count(*) from public.membership_fact_outbox
      where state = 'pending'
        and asserted_at <= now() - make_interval(secs =>
          (public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int)),
    (select count(*) from public.membership_fact_outbox where state = 'pending'),
    (select count(*) from public.membership_fact_state where status <> 'tombstone'),
    public.membership_fact_drain_batch() *
      ((public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int / 60));
$function$
