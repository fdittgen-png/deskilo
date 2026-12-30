-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_secrets_go(p_rooms uuid[])
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  delete from vault.secrets s using (
    select public.accounting_secret_name(c.id, '') as start from public.accounting_connections c where c.workspace_id = any (p_rooms)
    union all
    select n.start from unnest(p_rooms) r cross join lateral (values (public.einvoice_secret_name(r, '')), (public.counter_tse_secret_name(r, '')),
      (public.counter_journal_key_secret_name(r)), (public.purchase_order_mail_secret_name(r))) n(start)) x
   where starts_with(s.name, x.start)
$function$
