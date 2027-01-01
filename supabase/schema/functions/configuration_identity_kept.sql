-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_identity_kept(p_workspace_id uuid, p_ws jsonb, p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select case
      when not p_ws ? p_key then false
      when p_key = 'vat_regime' then w.vat_regime_confirmed_at is not null and p_ws ->> p_key is distinct from w.vat_regime
      when p_key = 'tax_exemption_reason' then p_ws ? 'vat_regime' and w.vat_regime_confirmed_at is not null
        and p_ws ->> 'vat_regime' is distinct from w.vat_regime
      when p_key = 'default_locale' then coalesce(w.default_locale, '') <> '' and p_ws ->> p_key is distinct from w.default_locale
        and (coalesce(p_ws ->> p_key, '') = '' or public.document_language_supported(p_ws ->> p_key))
      else false end
    from public.workspaces w where w.id = p_workspace_id), false)
$function$
