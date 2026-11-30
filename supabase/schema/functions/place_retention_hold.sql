-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_retention_hold(p_workspace_id uuid, p_issuer_site_id uuid, p_doc_class text, p_reason text, p_retention_policy_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hold public.retention_holds;
begin
  perform public.retention_hold_writer(p_workspace_id);
  if p_issuer_site_id is not null and not exists (
       select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the issuer is not a site of this workspace' using errcode = 'DKX07', detail = 'hold_issuer';
  end if;
  if p_doc_class is not null and not exists (
       select 1 from public.tax_reference t where t.domain = 'retention' and t.key = p_doc_class) then
    raise exception 'no retention rule knows this class of record' using errcode = 'DKX07', detail = 'hold_class';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 500 then
    raise exception 'a hold names its reason' using errcode = 'DKX07', detail = 'hold_reason';
  end if;
  if p_retention_policy_id is not null then
    perform public.retention_policy_active(p_workspace_id, p_retention_policy_id);
  end if;
  -- One active hold per scope: a second tap does not stack a duplicate.
  if exists (select 1 from public.retention_holds h
              where h.workspace_id = p_workspace_id and h.released_at is null
                and h.issuer_site_id is not distinct from p_issuer_site_id
                and h.doc_class is not distinct from p_doc_class) then
    raise exception 'this hold is already in place' using errcode = '23505';
  end if;
  insert into public.retention_holds (workspace_id, issuer_site_id, doc_class, reason, placed_by, retention_policy_id)
  values (p_workspace_id, p_issuer_site_id, p_doc_class, btrim(p_reason), auth.uid(), p_retention_policy_id)
  returning * into v_hold;
  return public.retention_holds_json(v_hold);
end;
$function$
