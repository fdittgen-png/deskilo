-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.file_vat_declaration_hmrc_v1(p_declaration_id uuid, p_actor_user uuid, p_receipt text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.vat_declarations;
begin
  select * into d from public.vat_declarations where id = p_declaration_id for update;
  if d.id is null then raise exception 'unknown declaration' using errcode = 'P0002'; end if;
  if not public.feature_effective(d.workspace_id, 'mtdSubmission')
     or not exists (select 1 from public.workspaces w where w.id = d.workspace_id and upper(w.country_code) = 'GB') then
    raise exception 'MTD submission is not available in this space' using errcode = '55000';
  end if;
  if not exists (select 1 from public.members m
                  where m.workspace_id = d.workspace_id and m.user_id = p_actor_user and m.status = 'active'
                    and (m.is_owner or coalesce(m.co_owner, 'none') = 'active')) then
    raise exception 'only the owner files VAT declarations' using errcode = '42501';
  end if;
  perform set_config('request.jwt.claim.sub', p_actor_user::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p_actor_user)::text, true);
  perform set_config('deskilo.hmrc_filing', p_declaration_id::text, true);
  perform public.mark_vat_declaration_submitted(p_declaration_id, 'hmrc_mtd', p_receipt);
  perform set_config('deskilo.hmrc_filing', '', true);
end;
$function$
