-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_mail_secret_name(p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select 'purchase-order-mail:' || p_workspace_id::text;
$function$
