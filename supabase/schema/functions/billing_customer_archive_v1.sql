-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customer_archive_v1(p_workspace uuid, p_subject uuid, p_archived boolean, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_party public.billing_parties;
begin
  perform public.billing_manage_guard(p_workspace);
  select b.* into v_party
    from public.billing_parties b join public.members m on m.id = b.member_id
   where b.member_id = p_subject and b.workspace_id = p_workspace 
     and (m.status = 'customer' or (m.status = 'exited' and public.customer_record_kept(m)))
   for update of b;
  if v_party.member_id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if v_party.revision is distinct from p_expected_revision then
    raise exception 'the billing identity changed since it was read' using errcode = 'DKU05', detail = v_party.revision::text;
  end if;
  update public.billing_parties
     set archived_at = case when p_archived then coalesce(archived_at, now()) end,
         revision = revision + 1
   where member_id = p_subject
  returning * into v_party;
  return jsonb_build_object('subject_id', v_party.member_id, 'revision', v_party.revision,
                            'archived', v_party.archived_at is not null);
end;
$function$
