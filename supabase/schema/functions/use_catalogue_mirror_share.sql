-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_mirror_share()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
begin
  if tg_op = 'DELETE' then
    perform public.use_catalogue_drop_holdings(old.workspace_id, 'members', array[old.id::text]);
    delete from public.session_entitlement_uses u using public.session_entitlements e
     where u.entitlement_id = e.id and e.member_id = old.id and e.legacy is not null;
    delete from public.session_entitlements e where e.member_id = old.id and e.legacy is not null;
    return old;
  end if;
  if tg_op = 'UPDATE' and new.subscription_pct is not distinct from old.subscription_pct
     and new.status is not distinct from old.status then
    return new;
  end if;
  update public.session_entitlements set state = 'revoked'
   where workspace_id = new.workspace_id and legacy ->> 'table' = 'members' and legacy ->> 'id' = new.id::text
     and state <> 'revoked';
  if coalesce(new.subscription_pct, 0) > 0 and new.status = 'active' then
    select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = new.workspace_id;
    perform public.use_catalogue_put_holding(new.workspace_id, new.id,
      public.use_catalogue_share_product(new.workspace_id, new.subscription_pct::int),
      jsonb_build_object('table', 'members', 'id', new.id::text), null, (now() at time zone v_tz)::date, null);
  end if;
  return new;
end
$function$
