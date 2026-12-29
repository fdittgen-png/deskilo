-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_party_free(p_workspace_id uuid, p_side text, p_party_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not (p_side = 'buyer' and exists (select 1 from public.suppliers s where s.workspace_id = p_workspace_id and s.id = p_party_id)
          or p_side = 'seller' and exists (select 1 from public.billing_parties b where b.workspace_id = p_workspace_id
                                              and b.member_id = p_party_id and b.archived_at is null)) then
    raise exception 'unknown supplier or customer' using errcode = 'DKU04';
  end if;
  if exists (select 1 from public.remote_business_links l where l.workspace_id = p_workspace_id and l.state <> 'ended'
                and p_party_id in (l.supplier_id, l.member_id)) then
    perform public.refuse('DKR11', null, 'this supplier or customer has a link already');
  end if;
end;
$function$
