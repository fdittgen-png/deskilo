-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_day(d purchase_documents, p_tz text)
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(d.original_date, d.received_on,
                  case when d.kind <> 'member_receipt'
                       then (coalesce(d.decided_at, d.legacy_decided_at) at time zone p_tz)::date end);
$function$
