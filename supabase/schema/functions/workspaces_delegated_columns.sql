-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_delegated_columns()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_changed text[];
  v_allowed text[] := '{}';
  v_col text;
begin
  if current_user = 'authenticated' and new.role_permissions is distinct from old.role_permissions then
    raise exception 'what a role may do is changed on the page of the roles' using errcode = 'DKN01';
  end if;
  if current_user <> 'authenticated' or public.is_owner_of(old.id) then
    return new;
  end if;
  select coalesce(array_agg(n.key), '{}') into v_changed
    from jsonb_each(to_jsonb(new)) n
    join jsonb_each(to_jsonb(old)) o on o.key = n.key
   where n.value is distinct from o.value
     and not (n.key = any(public.system_column_names()));
  if public.has_permission(old.id, 'workspaceSettings') then
    v_allowed := v_allowed || array['timezone', 'country_code', 'currency_code',
      'default_locale', 'invitation_template', 'invitation_templates',
      'address', 'whatsapp_group', 'desk_opacity', 'document_language_confirmed', 'paper'];
  end if;
  if public.has_permission(old.id, 'manageBilling') then
    v_allowed := v_allowed || array['subscription_vat_rate_id',
      'subscription_levels'];
  end if;
  if public.has_permission(old.id, 'manageIntegrations') then
    v_allowed := v_allowed || array['payment_instructions', 'whatsapp_group'];
  end if;
  foreach v_col in array v_changed loop
    if not (v_col = any(v_allowed)) then
      raise exception 'only the owner changes % of a workspace', v_col
        using errcode = 'DKN01';
    end if;
  end loop;
  return new;
end
$function$
