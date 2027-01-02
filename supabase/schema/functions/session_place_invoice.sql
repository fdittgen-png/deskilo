-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_invoice(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_service_invoice(p_workspace_id, p_request_id, public.member_record_kept(b.member_id), s.service_id,
                                        case when s.origin = 'appointment' and b.state in ('no_show', 'cancelled')
                                             then public.unattended_line_label(sv.name, b.state = 'cancelled',
                                                    public.document_language_for(p_workspace_id, public.member_record_kept(b.member_id)))
                                             else sv.name end,
                                        s.offered_price_minor, s.currency, s.starts_at)
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where b.workspace_id = p_workspace_id and b.id = p_booking_id;
$function$
