BEGIN;
ALTER TABLE public.guardian_link_release ADD COLUMN protocol_version text CHECK (protocol_version ~ '^[a-zA-Z0-9._-]{1,80}$');
ALTER TABLE public.guardian_link_release ADD CONSTRAINT guardian_release_requires_protocol CHECK (NOT enabled OR protocol_version IS NOT NULL);
ALTER TABLE public.guardian_link_requests ADD COLUMN protocol_version text CHECK (protocol_version ~ '^[a-zA-Z0-9._-]{1,80}$');
ALTER TABLE public.guardian_link_requests ADD CONSTRAINT guardian_approved_requires_protocol CHECK (status <> 'approved' OR protocol_version IS NOT NULL);

CREATE OR REPLACE FUNCTION public.cancel_my_guardian_invite()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sesion requerida' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-minor:'||auth.uid()::text,0));
 DELETE FROM public.guardian_link_invites WHERE minor_id=auth.uid();
END $$;
REVOKE ALL ON FUNCTION public.cancel_my_guardian_invite() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.cancel_my_guardian_invite() TO authenticated;

CREATE OR REPLACE FUNCTION public.can_publish_my_community_content()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT COALESCE(auth.uid() IS NOT NULL AND public.is_profile_complete(auth.uid()) AND (
 public.is_current_user_adult() OR (
 public.get_my_age_group()='minor' AND EXISTS (
 SELECT 1 FROM public.guardian_link_requests r
 JOIN public.guardian_link_release s ON s.singleton AND s.enabled AND s.protocol_version=r.protocol_version
 JOIN public.profiles g ON g.id=r.guardian_id
 WHERE r.minor_id=auth.uid() AND r.status='approved' AND r.reviewed_by IS NOT NULL AND r.evidence_ref IS NOT NULL
 AND g.status='active' AND nullif(trim(g.full_name),'') IS NOT NULL AND g.privacy_accepted_at IS NOT NULL AND g.profile_completed_at IS NOT NULL
 AND g.birthdate<=(public.sabinapp_local_date()-interval '18 years')::date
 AND g.birthdate>=(public.sabinapp_local_date()-interval '120 years')::date
 ))),false);
$$;
REVOKE ALL ON FUNCTION public.can_publish_my_community_content() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.can_publish_my_community_content() TO authenticated,service_role;

CREATE OR REPLACE FUNCTION public.review_guardian_link(p_id uuid,p_decision text,p_evidence_ref text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE r public.guardian_link_requests%ROWTYPE; u uuid:=auth.uid(); v_protocol text;
BEGIN
 IF u IS NULL OR NOT public.is_profile_complete(u) OR NOT public.is_current_user_adult() OR NOT public.has_role('admin') THEN
  RAISE EXCEPTION 'No autorizado' USING ERRCODE='42501';
 END IF;
 IF p_decision IS NULL OR p_decision NOT IN ('approved','rejected','revoked') THEN RAISE EXCEPTION 'Decision no valida' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.guardian_link_requests WHERE id=p_id FOR UPDATE;
 IF NOT FOUND OR u IN (r.minor_id,r.guardian_id) OR (p_decision='revoked' AND r.status<>'approved') OR (p_decision<>'revoked' AND r.status<>'pending_review') THEN
  RAISE EXCEPTION 'Solicitud no disponible' USING ERRCODE='42501';
 END IF;
 IF p_decision='approved' THEN
  IF p_evidence_ref IS NULL OR p_evidence_ref !~ '^EXP-[A-Z0-9-]{4,40}$' THEN RAISE EXCEPTION 'Referencia de expediente requerida' USING ERRCODE='22023'; END IF;
  SELECT s.protocol_version INTO v_protocol FROM public.guardian_link_release s WHERE s.singleton AND s.enabled FOR SHARE;
  IF v_protocol IS NULL THEN RAISE EXCEPTION 'Aprobacion deshabilitada hasta validar protocolo de evidencia' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.profiles m JOIN public.profiles g ON g.id=r.guardian_id WHERE m.id=r.minor_id AND m.status='active' AND g.status='active'
  AND nullif(trim(m.full_name),'') IS NOT NULL AND nullif(trim(g.full_name),'') IS NOT NULL
  AND m.privacy_accepted_at IS NOT NULL AND g.privacy_accepted_at IS NOT NULL
  AND m.profile_completed_at IS NOT NULL AND g.profile_completed_at IS NOT NULL
  AND m.birthdate<=(public.sabinapp_local_date()-interval '13 years')::date AND m.birthdate>(public.sabinapp_local_date()-interval '18 years')::date AND g.birthdate<=(public.sabinapp_local_date()-interval '18 years')::date AND g.birthdate>=(public.sabinapp_local_date()-interval '120 years')::date) THEN
   RAISE EXCEPTION 'Perfiles no elegibles' USING ERRCODE='42501';
  END IF;
 END IF;
 IF p_decision='revoked' THEN
  UPDATE public.guardian_link_requests SET status='revoked',revoked_at=now(),revoked_by=u WHERE id=p_id;
 ELSE
  UPDATE public.guardian_link_requests SET status=p_decision,reviewed_at=now(),reviewed_by=u,evidence_ref=CASE WHEN p_decision='approved' THEN p_evidence_ref ELSE NULL END,protocol_version=v_protocol WHERE id=p_id;
 END IF;
END $$;
REVOKE ALL ON FUNCTION public.review_guardian_link(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.review_guardian_link(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_admin_guardian_release()
RETURNS TABLE(enabled boolean,protocol_version text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT s.enabled,s.protocol_version FROM public.guardian_link_release s
 WHERE auth.uid() IS NOT NULL AND public.is_profile_complete(auth.uid()) AND public.is_current_user_adult() AND public.has_role('admin')
$$;
REVOKE ALL ON FUNCTION public.get_admin_guardian_release() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_admin_guardian_release() TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
