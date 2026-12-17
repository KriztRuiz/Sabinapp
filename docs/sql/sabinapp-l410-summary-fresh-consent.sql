BEGIN;
-- Require fresh version context on explicit grants. A previously submitted grant
-- cannot restore consent after a withdrawal or after the release changes.
CREATE FUNCTION public.get_my_personal_summary_offer()
RETURNS TABLE(policy_version text,consent_text text,content_sha256 text,release_epoch uuid,withdrawal_revision text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 WITH ctx AS (
 SELECT public.get_my_age_group()::text AS age_group,
 CASE WHEN public.get_my_age_group()='minor' THEN sabinapp_metrics.eligible_summary_guardian_link(auth.uid()) ELSE NULL::uuid END AS link_id
 WHERE auth.uid() IS NOT NULL AND public.is_profile_complete(auth.uid())
 )
 SELECT p.version,p.consent_text,p.content_sha256,s.release_epoch,
 (SELECT coalesce(max(e.id),0)::text FROM sabinapp_metrics.summary_consent_events e WHERE e.subject_id=auth.uid() AND e.policy_version=p.version AND e.release_epoch=s.release_epoch AND e.age_group=x.age_group AND e.guardian_link_id IS NOT DISTINCT FROM x.link_id AND e.decision='withdraw')
 FROM sabinapp_metrics.summary_release s JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version CROSS JOIN ctx x
 WHERE s.singleton AND s.enabled AND (x.age_group='adult' OR (x.age_group='minor' AND x.link_id IS NOT NULL))
$$;
CREATE FUNCTION public.get_my_guardian_summary_offer(p_link_id uuid)
RETURNS TABLE(policy_version text,consent_text text,content_sha256 text,release_epoch uuid,withdrawal_revision text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT p.version,p.consent_text,p.content_sha256,s.release_epoch,
 (SELECT coalesce(max(e.id),0)::text FROM sabinapp_metrics.summary_consent_events e WHERE e.subject_id=r.minor_id AND e.policy_version=p.version AND e.release_epoch=s.release_epoch AND e.age_group='minor' AND e.guardian_link_id=r.id AND e.decision='withdraw')
 FROM sabinapp_metrics.summary_release s JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version
 JOIN public.guardian_link_requests r ON r.id=p_link_id AND r.guardian_id=auth.uid()
 WHERE s.singleton AND s.enabled AND auth.uid() IS NOT NULL AND public.is_current_user_adult() AND public.is_profile_complete(auth.uid()) AND sabinapp_metrics.eligible_summary_guardian_link(r.minor_id)=r.id
$$;
CREATE OR REPLACE FUNCTION sabinapp_metrics.record_summary_grant(p_subject uuid, p_actor uuid, p_version text, p_epoch uuid, p_age text, p_link uuid, p_actor_kind text, p_expected_revision text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE v_last_grant bigint; v_last_withdrawal bigint;
BEGIN
 SELECT max(e.id) FILTER (WHERE e.decision='grant' AND e.actor_kind=p_actor_kind AND e.actor_id=p_actor),
 coalesce(max(e.id) FILTER(WHERE e.decision='withdraw'),0)
 INTO v_last_grant,v_last_withdrawal
 FROM sabinapp_metrics.summary_consent_events e
 WHERE e.subject_id=p_subject AND e.release_epoch=p_epoch AND e.policy_version=p_version AND e.age_group=p_age
 AND e.guardian_link_id IS NOT DISTINCT FROM p_link;
 IF p_expected_revision IS DISTINCT FROM v_last_withdrawal::text THEN RAISE EXCEPTION 'La autorizacion cambio; consulta la version vigente' USING ERRCODE='22023'; END IF;
 IF coalesce(v_last_grant,0)>v_last_withdrawal THEN RETURN; END IF;
 INSERT INTO sabinapp_metrics.summary_consent_events(subject_id,actor_id,policy_version,release_epoch,age_group,guardian_link_id,actor_kind,decision)
 VALUES(p_subject,p_actor,p_version,p_epoch,p_age,p_link,p_actor_kind,'grant');
END $function$;
CREATE OR REPLACE FUNCTION public.record_my_personal_summary_choice(p_policy_version text, p_content_sha256 text, p_confirmed boolean, p_release_epoch uuid, p_expected_revision text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE u uuid:=auth.uid(); v_age text; v_link uuid; v_epoch uuid;
BEGIN
 IF u IS NULL OR NOT public.is_profile_complete(u) THEN RAISE EXCEPTION 'Cuenta elegible requerida' USING ERRCODE='42501'; END IF;
 IF p_confirmed IS DISTINCT FROM true THEN RAISE EXCEPTION 'Autorizacion expresa requerida' USING ERRCODE='22023'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('personal-summary:'||u::text,0));
 v_age:=public.get_my_age_group()::text;
 IF v_age NOT IN ('adult','minor') THEN RAISE EXCEPTION 'Cuenta no elegible' USING ERRCODE='42501'; END IF;
 SELECT s.release_epoch INTO v_epoch FROM sabinapp_metrics.summary_release s
 JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version
 WHERE s.singleton AND s.enabled AND p.version=p_policy_version AND p.content_sha256=p_content_sha256 AND s.release_epoch=p_release_epoch FOR SHARE OF s;
 IF v_epoch IS NULL THEN RAISE EXCEPTION 'Autorizacion estadistica no habilitada o no vigente' USING ERRCODE='42501'; END IF;
 IF v_age='minor' THEN
  v_link:=sabinapp_metrics.eligible_summary_guardian_link(u);
  IF v_link IS NULL THEN RAISE EXCEPTION 'Representacion acreditada requerida' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.guardian_link_requests r WHERE r.id=v_link FOR SHARE;
  IF sabinapp_metrics.eligible_summary_guardian_link(u) IS DISTINCT FROM v_link THEN RAISE EXCEPTION 'Representacion no vigente' USING ERRCODE='42501'; END IF;
 END IF;
 PERFORM sabinapp_metrics.record_summary_grant(u,u,p_policy_version,v_epoch,v_age,v_link,'subject',p_expected_revision);
 RETURN sabinapp_metrics.has_current_summary_consent();
END $function$;
CREATE OR REPLACE FUNCTION public.record_my_guardian_summary_choice(p_link_id uuid, p_policy_version text, p_content_sha256 text, p_confirmed boolean, p_release_epoch uuid, p_expected_revision text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
DECLARE u uuid:=auth.uid(); m uuid; v_epoch uuid;
BEGIN
 IF u IS NULL OR NOT public.is_current_user_adult() OR NOT public.is_profile_complete(u) THEN RAISE EXCEPTION 'Representante elegible requerido' USING ERRCODE='42501'; END IF;
 IF p_confirmed IS DISTINCT FROM true THEN RAISE EXCEPTION 'Autorizacion expresa requerida' USING ERRCODE='22023'; END IF;
 SELECT r.minor_id INTO m FROM public.guardian_link_requests r WHERE r.id=p_link_id AND r.guardian_id=u;
 IF m IS NULL THEN RAISE EXCEPTION 'Vinculacion no disponible' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('personal-summary:'||m::text,0));
 SELECT s.release_epoch INTO v_epoch FROM sabinapp_metrics.summary_release s
 JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version
 WHERE s.singleton AND s.enabled AND p.version=p_policy_version AND p.content_sha256=p_content_sha256 AND s.release_epoch=p_release_epoch FOR SHARE OF s;
 IF v_epoch IS NULL THEN RAISE EXCEPTION 'Autorizacion estadistica no habilitada o no vigente' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.guardian_link_requests r WHERE r.id=p_link_id AND r.guardian_id=u FOR SHARE;
 IF NOT FOUND OR sabinapp_metrics.eligible_summary_guardian_link(m) IS DISTINCT FROM p_link_id THEN RAISE EXCEPTION 'Representacion no vigente' USING ERRCODE='42501'; END IF;
 PERFORM sabinapp_metrics.record_summary_grant(m,u,p_policy_version,v_epoch,'minor',p_link_id,'guardian',p_expected_revision);
END $function$;

REVOKE ALL ON FUNCTION public.get_my_personal_summary_policy(),public.record_my_personal_summary_choice(text,text,boolean),public.record_my_guardian_summary_choice(uuid,text,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION sabinapp_metrics.record_summary_grant(uuid,uuid,text,uuid,text,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_my_personal_summary_offer(),public.get_my_guardian_summary_offer(uuid),public.record_my_personal_summary_choice(text,text,boolean,uuid,text),public.record_my_guardian_summary_choice(uuid,text,text,boolean,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_personal_summary_offer(),public.get_my_guardian_summary_offer(uuid),public.record_my_personal_summary_choice(text,text,boolean,uuid,text),public.record_my_guardian_summary_choice(uuid,text,text,boolean,uuid,text) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
