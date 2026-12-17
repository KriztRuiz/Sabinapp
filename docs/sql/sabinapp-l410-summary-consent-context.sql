BEGIN;
-- Bind an affirmative choice to the age and representation context shown in the form.
CREATE OR REPLACE FUNCTION public.get_my_personal_summary_offer_v2()
 RETURNS TABLE(policy_version text, consent_text text, content_sha256 text, release_epoch uuid, withdrawal_revision text, context_age text, context_link_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
 WITH ctx AS (
 SELECT public.get_my_age_group()::text AS age_group,
 CASE WHEN public.get_my_age_group()='minor' THEN sabinapp_metrics.eligible_summary_guardian_link(auth.uid()) ELSE NULL::uuid END AS link_id
 WHERE auth.uid() IS NOT NULL AND public.is_profile_complete(auth.uid())
 )
 SELECT p.version,p.consent_text,p.content_sha256,s.release_epoch,
 (SELECT coalesce(max(e.id),0)::text FROM sabinapp_metrics.summary_consent_events e WHERE e.subject_id=auth.uid() AND e.policy_version=p.version AND e.release_epoch=s.release_epoch AND e.age_group=x.age_group AND e.guardian_link_id IS NOT DISTINCT FROM x.link_id AND e.decision='withdraw'), x.age_group, x.link_id
 FROM sabinapp_metrics.summary_release s JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version CROSS JOIN ctx x
 WHERE s.singleton AND s.enabled AND (x.age_group='adult' OR (x.age_group='minor' AND x.link_id IS NOT NULL))
$function$;
CREATE OR REPLACE FUNCTION public.record_my_personal_summary_choice(p_policy_version text, p_content_sha256 text, p_confirmed boolean, p_release_epoch uuid, p_expected_revision text, p_expected_age text, p_expected_link_id uuid)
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
 IF v_age IS DISTINCT FROM p_expected_age OR v_link IS DISTINCT FROM p_expected_link_id THEN RAISE EXCEPTION 'La edad o vinculacion cambio; consulta la autorizacion vigente' USING ERRCODE='22023'; END IF;
 PERFORM sabinapp_metrics.record_summary_grant(u,u,p_policy_version,v_epoch,v_age,v_link,'subject',p_expected_revision);
 RETURN sabinapp_metrics.has_current_summary_consent();
END $function$;
REVOKE ALL ON FUNCTION public.get_my_personal_summary_offer(),public.record_my_personal_summary_choice(text,text,boolean,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_my_personal_summary_offer_v2(),public.record_my_personal_summary_choice(text,text,boolean,uuid,text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_personal_summary_offer_v2(),public.record_my_personal_summary_choice(text,text,boolean,uuid,text,text,uuid) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
