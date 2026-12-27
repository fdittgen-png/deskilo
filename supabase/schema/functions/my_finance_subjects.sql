-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_finance_subjects()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select unnest(public.member_records(m.id)) from public.members m where auth.uid() is not null and m.user_id = auth.uid()
  union
  select g.financial_subject_id from public.billing_access_grants g
   where auth.uid() is not null and g.principal_user_id = auth.uid() and g.revoked_at is null;
$function$
