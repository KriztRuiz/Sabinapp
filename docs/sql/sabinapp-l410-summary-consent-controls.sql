BEGIN;
-- Specific optional consent; release remains disabled. No personal event ingestion.
ALTER TABLE sabinapp_metrics.summary_release ADD COLUMN release_epoch uuid NOT NULL DEFAULT gen_random_uuid();
ALTER TABLE sabinapp_metrics.summary_consent_events ADD COLUMN release_epoch uuid NOT NULL;
CREATE INDEX summary_consent_epoch_context_idx ON sabinapp_metrics.summary_consent_events(subject_id,release_epoch,policy_version,age_group,guardian_link_id,id DESC);
CREATE FUNCTION sabinapp_metrics.rotate_summary_release_epoch()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
 IF (NEW.enabled,NEW.policy_version) IS DISTINCT FROM (OLD.enabled,OLD.policy_version) THEN
  NEW.release_epoch:=gen_random_uuid();
 ELSE
  NEW.release_epoch:=OLD.release_epoch;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER summary_release_epoch_guard BEFORE UPDATE ON sabinapp_metrics.summary_release
 FOR EACH ROW EXECUTE FUNCTION sabinapp_metrics.rotate_summary_release_epoch();
REVOKE ALL ON FUNCTION sabinapp_metrics.rotate_summary_release_epoch() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION sabinapp_metrics.has_current_summary_consent()
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,pg_temp AS $$
 WITH context AS (
 SELECT s.policy_version,s.release_epoch,public.get_my_age_group()::text AS age_group,
 CASE WHEN public.get_my_age_group()='minor' THEN sabinapp_metrics.eligible_summary_guardian_link(auth.uid()) ELSE NULL::uuid END AS link_id
 FROM sabinapp_metrics.summary_release s
 WHERE s.singleton AND s.enabled AND auth.uid() IS NOT NULL AND public.is_profile_complete(auth.uid())
 ),
 grants AS (
 SELECT x.age_group,x.link_id,
 max(e.id) FILTER (WHERE e.decision='grant' AND e.actor_kind='subject' AND e.actor_id=auth.uid()) AS subject_grant,
 max(e.id) FILTER (WHERE e.decision='grant' AND e.actor_kind='guardian' AND EXISTS (SELECT 1 FROM public.guardian_link_requests r WHERE r.id=x.link_id AND r.guardian_id=e.actor_id)) AS guardian_grant,
 coalesce(max(e.id) FILTER (WHERE e.decision='withdraw'),0) AS last_withdrawal
 FROM context x LEFT JOIN sabinapp_metrics.summary_consent_events e
 ON e.subject_id=auth.uid() AND e.release_epoch=x.release_epoch AND e.policy_version=x.policy_version AND e.age_group=x.age_group AND e.guardian_link_id IS NOT DISTINCT FROM x.link_id
 GROUP BY x.age_group,x.link_id
 )
 SELECT coalesce(EXISTS(SELECT 1 FROM grants
 WHERE subject_grant>last_withdrawal AND
 (age_group='adult' OR (age_group='minor' AND link_id IS NOT NULL AND guardian_grant>last_withdrawal))),false)
$$;

CREATE FUNCTION public.get_my_personal_summary_policy()
RETURNS TABLE(policy_version text,consent_text text,content_sha256 text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT p.version,p.consent_text,p.content_sha256
 FROM sabinapp_metrics.summary_release s
 JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version
 WHERE s.singleton AND s.enabled AND auth.uid() IS NOT NULL AND public.is_profile_complete(auth.uid())
$$;

-- Internal grant helper: callers verify ownership, age, representation and the release under locks.
CREATE FUNCTION sabinapp_metrics.record_summary_grant(p_subject uuid,p_actor uuid,p_version text,p_epoch uuid,p_age text,p_link uuid,p_actor_kind text)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE v_last_grant bigint; v_last_withdrawal bigint;
BEGIN
 SELECT max(e.id) FILTER (WHERE e.decision='grant' AND e.actor_kind=p_actor_kind AND e.actor_id=p_actor),
 coalesce(max(e.id) FILTER(WHERE e.decision='withdraw'),0)
 INTO v_last_grant,v_last_withdrawal
 FROM sabinapp_metrics.summary_consent_events e
 WHERE e.subject_id=p_subject AND e.release_epoch=p_epoch AND e.policy_version=p_version AND e.age_group=p_age
 AND e.guardian_link_id IS NOT DISTINCT FROM p_link;
 IF coalesce(v_last_grant,0)>v_last_withdrawal THEN RETURN; END IF;
 INSERT INTO sabinapp_metrics.summary_consent_events(subject_id,actor_id,policy_version,release_epoch,age_group,guardian_link_id,actor_kind,decision)
 VALUES(p_subject,p_actor,p_version,p_epoch,p_age,p_link,p_actor_kind,'grant');
END $$;
REVOKE ALL ON FUNCTION sabinapp_metrics.record_summary_grant(uuid,uuid,text,uuid,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.record_my_personal_summary_choice(p_policy_version text,p_content_sha256 text,p_confirmed boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); v_age text; v_link uuid; v_epoch uuid;
BEGIN
 IF u IS NULL OR NOT public.is_profile_complete(u) THEN RAISE EXCEPTION 'Cuenta elegible requerida' USING ERRCODE='42501'; END IF;
 IF p_confirmed IS DISTINCT FROM true THEN RAISE EXCEPTION 'Autorizacion expresa requerida' USING ERRCODE='22023'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('personal-summary:'||u::text,0));
 v_age:=public.get_my_age_group()::text;
 IF v_age NOT IN ('adult','minor') THEN RAISE EXCEPTION 'Cuenta no elegible' USING ERRCODE='42501'; END IF;
 SELECT s.release_epoch INTO v_epoch FROM sabinapp_metrics.summary_release s
 JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version
 WHERE s.singleton AND s.enabled AND p.version=p_policy_version AND p.content_sha256=p_content_sha256 FOR SHARE OF s;
 IF v_epoch IS NULL THEN RAISE EXCEPTION 'Autorizacion estadistica no habilitada o no vigente' USING ERRCODE='42501'; END IF;
 IF v_age='minor' THEN
  v_link:=sabinapp_metrics.eligible_summary_guardian_link(u);
  IF v_link IS NULL THEN RAISE EXCEPTION 'Representacion acreditada requerida' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.guardian_link_requests r WHERE r.id=v_link FOR SHARE;
  IF sabinapp_metrics.eligible_summary_guardian_link(u) IS DISTINCT FROM v_link THEN RAISE EXCEPTION 'Representacion no vigente' USING ERRCODE='42501'; END IF;
 END IF;
 PERFORM sabinapp_metrics.record_summary_grant(u,u,p_policy_version,v_epoch,v_age,v_link,'subject');
 RETURN sabinapp_metrics.has_current_summary_consent();
END $$;

CREATE FUNCTION public.record_my_guardian_summary_choice(p_link_id uuid,p_policy_version text,p_content_sha256 text,p_confirmed boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); m uuid; v_epoch uuid;
BEGIN
 IF u IS NULL OR NOT public.is_current_user_adult() OR NOT public.is_profile_complete(u) THEN RAISE EXCEPTION 'Representante elegible requerido' USING ERRCODE='42501'; END IF;
 IF p_confirmed IS DISTINCT FROM true THEN RAISE EXCEPTION 'Autorizacion expresa requerida' USING ERRCODE='22023'; END IF;
 SELECT r.minor_id INTO m FROM public.guardian_link_requests r WHERE r.id=p_link_id AND r.guardian_id=u;
 IF m IS NULL THEN RAISE EXCEPTION 'Vinculacion no disponible' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('personal-summary:'||m::text,0));
 SELECT s.release_epoch INTO v_epoch FROM sabinapp_metrics.summary_release s
 JOIN sabinapp_metrics.summary_policy_versions p ON p.version=s.policy_version
 WHERE s.singleton AND s.enabled AND p.version=p_policy_version AND p.content_sha256=p_content_sha256 FOR SHARE OF s;
 IF v_epoch IS NULL THEN RAISE EXCEPTION 'Autorizacion estadistica no habilitada o no vigente' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.guardian_link_requests r WHERE r.id=p_link_id AND r.guardian_id=u FOR SHARE;
 IF NOT FOUND OR sabinapp_metrics.eligible_summary_guardian_link(m) IS DISTINCT FROM p_link_id THEN RAISE EXCEPTION 'Representacion no vigente' USING ERRCODE='42501'; END IF;
 PERFORM sabinapp_metrics.record_summary_grant(m,u,p_policy_version,v_epoch,'minor',p_link_id,'guardian');
END $$;

-- Withdrawal is independent of feature availability and current age. Both parties must
-- provide new affirmative choices after any withdrawal in a minor context.
CREATE FUNCTION public.withdraw_my_personal_summary()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid();
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Sesion requerida' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('personal-summary:'||u::text,0));
 INSERT INTO sabinapp_metrics.summary_consent_events(subject_id,actor_id,policy_version,release_epoch,age_group,guardian_link_id,actor_kind,decision)
 SELECT u,u,e.policy_version,e.release_epoch,e.age_group,e.guardian_link_id,'subject','withdraw'
 FROM sabinapp_metrics.summary_consent_events e WHERE e.subject_id=u
 GROUP BY e.policy_version,e.release_epoch,e.age_group,e.guardian_link_id
 HAVING max(e.id) FILTER(WHERE e.decision='grant')>coalesce(max(e.id) FILTER(WHERE e.decision='withdraw'),0);
END $$;

CREATE FUNCTION public.withdraw_my_guardian_summary_choice(p_link_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); m uuid;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Sesion requerida' USING ERRCODE='42501'; END IF;
 SELECT r.minor_id INTO m FROM public.guardian_link_requests r WHERE r.id=p_link_id AND r.guardian_id=u;
 IF m IS NULL THEN RAISE EXCEPTION 'Vinculacion no disponible' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('personal-summary:'||m::text,0));
 INSERT INTO sabinapp_metrics.summary_consent_events(subject_id,actor_id,policy_version,release_epoch,age_group,guardian_link_id,actor_kind,decision)
 SELECT m,u,e.policy_version,e.release_epoch,'minor',p_link_id,'guardian','withdraw'
 FROM sabinapp_metrics.summary_consent_events e WHERE e.subject_id=m AND e.guardian_link_id=p_link_id
 GROUP BY e.policy_version,e.release_epoch
 HAVING max(e.id) FILTER(WHERE e.decision='grant')>coalesce(max(e.id) FILTER(WHERE e.decision='withdraw'),0);
END $$;

REVOKE ALL ON FUNCTION public.get_my_personal_summary_policy(),public.record_my_personal_summary_choice(text,text,boolean),public.record_my_guardian_summary_choice(uuid,text,text,boolean),public.withdraw_my_personal_summary(),public.withdraw_my_guardian_summary_choice(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_personal_summary_policy(),public.record_my_personal_summary_choice(text,text,boolean),public.record_my_guardian_summary_choice(uuid,text,text,boolean),public.withdraw_my_personal_summary(),public.withdraw_my_guardian_summary_choice(uuid) TO authenticated;
DO $verify$
BEGIN
 IF EXISTS(SELECT 1 FROM sabinapp_metrics.summary_release WHERE enabled OR policy_version IS NOT NULL) OR EXISTS(SELECT 1 FROM sabinapp_metrics.summary_consent_events) THEN RAISE EXCEPTION 'Unexpected activation'; END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
