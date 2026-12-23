-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_default_permissions(p_role text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_role
    when 'co_owner' then public.role_permission_catalog() || array['viewPay']
    when 'admin' then array[
      'manageMembers','manageDocuments','manageServices','approveExpenses',
      'viewFinances','viewNegotiations','manageNegotiations','paymentTermsEdit',
      'manageSites','manageReservations','operateKiosk','exportData','viewPersonalData',
      'deployToDev','accessProd','viewAnalytics','configureTill','overrideTillPrice',
      'approveCounterDiscounts','viewRoster','checkInSessions']
    else array[]::text[] end;
$function$
