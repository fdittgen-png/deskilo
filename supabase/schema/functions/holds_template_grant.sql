-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.holds_template_grant(p_template_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.workspace_template_grants g
     where g.template_id = p_template_id
       and g.grantee_email <> ''
       and g.grantee_email = (
             select lower(u.email)
               from auth.users u
              where u.id = auth.uid()
                and u.email_confirmed_at is not null
           )
  );
$function$
