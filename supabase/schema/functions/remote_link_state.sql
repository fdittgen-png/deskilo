-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_state(l remote_business_links)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when l.ended_at is not null then 'ended'
              when l.active_at is null then case when l.inviting and l.agreed_at is null then 'waiting_us' else 'waiting_them' end
              when l.we_paused_at is not null then 'paused_us'
              when l.they_paused_at is not null then 'paused_them'
              else 'active' end
$function$
