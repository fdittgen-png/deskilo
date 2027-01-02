-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_invoice(p_workspace_id uuid, p_member_id uuid, p_period text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines jsonb;
  v_total int;
begin
  if not exists (
    select 1 from public.members
     where id = p_member_id and workspace_id = p_workspace_id
  ) then
    raise exception 'unknown subject member';
  end if;
  -- #980 — a member previews their OWN charges; anyone else needs the
  -- finance permissions the invoice hub itself demands.
  if not (exists (select 1 from public.members m where m.id = p_member_id and m.user_id = auth.uid())
          or public.has_permission(p_workspace_id, 'viewFinances')
          or public.has_permission(p_workspace_id, 'issueInvoices')) then
    raise exception 'not allowed to preview this member''s charges';
  end if;
  v_lines := public.invoice_lines_for(p_member_id, p_period, 'full');
  select coalesce(sum((l->>'amount_cents')::int), 0) into v_total
    from jsonb_array_elements(v_lines) l;
  return jsonb_build_object('lines', v_lines, 'total_cents', v_total);
end;
$function$
