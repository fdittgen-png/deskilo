-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_sole_decision(p_workspace_id uuid, p_member_id uuid, p_what text, p_amount_minor bigint, p_currency text, p_purchase_id uuid, p_event_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.record_applied_event(p_workspace_id, 'sole_decision', p_member_id, p_member_id,
    case when p_event_id is null then
      (select jsonb_build_object('what', p_what, 'amount_cents', p_amount_minor, 'currency', p_currency,
                                 'purchase_id', p_purchase_id, 'reference', d.original_reference)
         from public.purchase_documents d where d.id = p_purchase_id and d.workspace_id = p_workspace_id)
    else
      (select jsonb_build_object('what', p_what, 'event_id', e.id, 'event_type', e.type)
              || case when p_amount_minor is not null
                       and public.event_type_view_permissions('sole_decision') <@ public.event_type_view_permissions(e.type)
                      then jsonb_build_object('amount_cents', p_amount_minor, 'currency', coalesce(p_currency, w.currency_code))
                      else '{}'::jsonb end
         from public.events e join public.workspaces w on w.id = e.workspace_id
        where e.id = p_event_id and e.workspace_id = p_workspace_id)
    end
    -- read from the business itself, so that no caller has to say it
    || case when public.is_test_side(p_workspace_id) then '{"test_side": true}'::jsonb else '{}'::jsonb end);
end;
$function$
