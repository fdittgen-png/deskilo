-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.house_member_return_columns()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{"kept": ["id", "joined_into", "workspace_id", "user_id", "joined_at", "member_number", "origin", "person_id",
                    "managed_identity", "managed_name", "claimed_at", "preferred_locale_override",
                    "customer_capacity", "vies_vat_id", "vies_status", "vies_consultation",
                    "vies_checked_at", "vies_detail", "einvoice_endpoint_id",
                    "einvoice_endpoint_scheme", "billing_subdivision", "default_payment_method",
                    "created_datetime", "modified_datetime", "company_id", "site_id",
                    "created_by_user", "modified_by_user"],
           "reset": ["status", "is_admin", "is_owner", "co_owner", "managed_access", "managed_by",
                     "plan_id", "subscription_pct", "overage_policy", "is_kiosk",
                     "max_active_reservations", "max_simultaneous_reservations",
                     "can_reserve_level", "payment_terms", "home_site_id",
                     "vat_treatment", "vat_exemption_reason", "payment_term_profile_id", "one_time",
                     "customer_group_id"]}'::jsonb
$function$
