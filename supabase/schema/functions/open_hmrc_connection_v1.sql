-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_hmrc_connection_v1(p_workspace_id uuid, p_issuer_site_id uuid, p_display_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.hmrc_actor(p_workspace_id);
  v_vrn text;
  c public.accounting_connections;
begin
  select public.hmrc_vrn(w.vat_id) into v_vrn from public.workspaces w where w.id = p_workspace_id;
  if v_vrn is null then
    raise exception 'the space has no valid UK VAT number' using errcode = 'DKA03';
  end if;
  if not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the issuer is not a site of this space' using errcode = 'DKA03';
  end if;
  if exists (select 1 from public.accounting_connections x
              where x.issuer_site_id = p_issuer_site_id and x.target_id = 'hmrc_mtd' and x.revoked_at is null) then
    raise exception 'this issuer is already connected to HMRC: revoke it first' using errcode = 'DKA01';
  end if;
  insert into public.accounting_connections
    (workspace_id, issuer_site_id, target_id, auth_kind, remote_tenant_id, display_name, connected_by_member_id)
  values (p_workspace_id, p_issuer_site_id, 'hmrc_mtd', 'oauth2', v_vrn,
          left(btrim(coalesce(p_display_name, '')), 120), v_me)
  returning * into c;
  return public.accounting_connection_json(c);
end;
$function$
