-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_history_write(p_workspace_id uuid, p_subject text, p_subject_id uuid, p_invoice_id uuid, p_op text, p_image jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.invoice_match_history
    (workspace_id, subject, subject_id, invoice_id, op, image, actor_member_id, actor_function)
  values (p_workspace_id, p_subject, p_subject_id, p_invoice_id, p_op, coalesce(p_image, '{}'::jsonb),
          (select m.id from public.members m
            where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'),
          public.invoice_match_history_function_of(current_query()));
end;
$function$
