BEGIN;
-- Dormant optional personal-summary authorization. No collection is enabled.
CREATE TABLE sabinapp_metrics.summary_policy_versions (
 version text PRIMARY KEY CHECK (version ~ '^[A-Za-z0-9._-]{1,80}$'),
 consent_text text NOT NULL CHECK (char_length(trim(consent_text)) BETWEEN 20 AND 20000),
 content_sha256 text NOT NULL CHECK (content_sha256=encode(sha256(convert_to(consent_text,'UTF8')),'hex')),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE sabinapp_metrics.summary_release (
 singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
 enabled boolean NOT NULL DEFAULT false,
 policy_version text REFERENCES sabinapp_metrics.summary_policy_versions(version) ON DELETE RESTRICT,
 CHECK (NOT enabled OR policy_version IS NOT NULL)
);
INSERT INTO sabinapp_metrics.summary_release(singleton,enabled) VALUES(true,false);

CREATE TABLE sabinapp_metrics.summary_consent_events (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 subject_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 actor_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 policy_version text NOT NULL REFERENCES sabinapp_metrics.summary_policy_versions(version) ON DELETE RESTRICT,
 age_group text NOT NULL CHECK (age_group IN ('adult','minor')),
 guardian_link_id uuid REFERENCES public.guardian_link_requests(id) ON DELETE CASCADE,
 actor_kind text NOT NULL CHECK (actor_kind IN ('subject','guardian')),
 decision text NOT NULL CHECK (decision IN ('grant','withdraw')),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK ((age_group='minor')=(guardian_link_id IS NOT NULL)),
 CHECK ((actor_kind='subject' AND actor_id=subject_id) OR
 (actor_kind='guardian' AND actor_id<>subject_id AND age_group='minor'))
);
CREATE INDEX summary_consent_subject_context_idx ON sabinapp_metrics.summary_consent_events(subject_id,policy_version,age_group,guardian_link_id,id DESC);
CREATE INDEX summary_consent_actor_idx ON sabinapp_metrics.summary_consent_events(actor_id,id DESC);

CREATE TABLE sabinapp_metrics.user_yearly_summary_counts (
 user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 calendar_year integer NOT NULL CHECK (calendar_year BETWEEN 2000 AND 9999),
 metric_key text NOT NULL CHECK (metric_key IN ('business_views','searches','contact_clicks','reviews_published')),
 event_count bigint NOT NULL CHECK (event_count>=0),
 PRIMARY KEY(user_id,calendar_year,metric_key)
);
ALTER TABLE sabinapp_metrics.summary_policy_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE sabinapp_metrics.summary_release ENABLE ROW LEVEL SECURITY;
ALTER TABLE sabinapp_metrics.summary_consent_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE sabinapp_metrics.user_yearly_summary_counts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON sabinapp_metrics.summary_policy_versions,sabinapp_metrics.summary_release,sabinapp_metrics.summary_consent_events,sabinapp_metrics.user_yearly_summary_counts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON SEQUENCE sabinapp_metrics.summary_consent_events_id_seq FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION sabinapp_metrics.reject_summary_policy_mutation()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
 RAISE EXCEPTION 'Registrar una nueva version de la autorizacion' USING ERRCODE='42501';
END $$;
CREATE TRIGGER summary_policy_immutable BEFORE UPDATE OR DELETE ON sabinapp_metrics.summary_policy_versions
 FOR EACH ROW EXECUTE FUNCTION sabinapp_metrics.reject_summary_policy_mutation();
REVOKE ALL ON FUNCTION sabinapp_metrics.reject_summary_policy_mutation() FROM PUBLIC,anon,authenticated,service_role;

-- A link must be current, specifically approved under the active representation protocol,
-- and both participants must still have complete, active and age-eligible profiles.
CREATE FUNCTION sabinapp_metrics.eligible_summary_guardian_link(p_minor_id uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT r.id
 FROM public.guardian_link_requests r
 JOIN public.guardian_link_release s ON s.singleton AND s.enabled AND s.protocol_version=r.protocol_version
 JOIN public.profiles m ON m.id=r.minor_id
 JOIN public.profiles g ON g.id=r.guardian_id
 WHERE r.minor_id=p_minor_id AND r.status='approved' AND r.reviewed_by IS NOT NULL AND r.evidence_ref IS NOT NULL
 AND r.declared_at IS NOT NULL AND r.declaration_version IS NOT NULL
 AND m.status='active' AND g.status='active'
 AND nullif(trim(m.full_name),'') IS NOT NULL AND nullif(trim(g.full_name),'') IS NOT NULL
 AND m.privacy_accepted_at IS NOT NULL AND g.privacy_accepted_at IS NOT NULL
 AND m.profile_completed_at IS NOT NULL AND g.profile_completed_at IS NOT NULL
 AND m.birthdate<=(public.sabinapp_local_date()-interval '13 years')::date
 AND m.birthdate>(public.sabinapp_local_date()-interval '18 years')::date
 AND g.birthdate<=(public.sabinapp_local_date()-interval '18 years')::date
 AND g.birthdate>=(public.sabinapp_local_date()-interval '120 years')::date
 LIMIT 1
$$;
REVOKE ALL ON FUNCTION sabinapp_metrics.eligible_summary_guardian_link(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION sabinapp_metrics.has_current_summary_consent()
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,pg_temp AS $$
 WITH context AS (
 SELECT s.policy_version,public.get_my_age_group()::text AS age_group,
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
 ON e.subject_id=auth.uid() AND e.policy_version=x.policy_version AND e.age_group=x.age_group AND e.guardian_link_id IS NOT DISTINCT FROM x.link_id
 GROUP BY x.age_group,x.link_id
 )
 SELECT coalesce(EXISTS(SELECT 1 FROM grants
 WHERE subject_grant>last_withdrawal AND
 (age_group='adult' OR (age_group='minor' AND link_id IS NOT NULL AND guardian_grant>last_withdrawal))),false)
$$;
REVOKE ALL ON FUNCTION sabinapp_metrics.has_current_summary_consent() FROM PUBLIC,anon,authenticated,service_role;

-- Read-only self-service status. No grant/collection endpoints are installed yet.
CREATE FUNCTION public.get_my_personal_summary_status()
RETURNS TABLE(feature_enabled boolean,policy_version text,consent_effective boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT s.enabled,CASE WHEN s.enabled THEN s.policy_version ELSE NULL END,
 sabinapp_metrics.has_current_summary_consent()
 FROM sabinapp_metrics.summary_release s
 WHERE s.singleton AND auth.uid() IS NOT NULL
$$;
REVOKE ALL ON FUNCTION public.get_my_personal_summary_status() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_personal_summary_status() TO authenticated;
DO $verify$
BEGIN
 IF EXISTS(SELECT 1 FROM sabinapp_metrics.summary_release WHERE enabled OR policy_version IS NOT NULL)
 OR EXISTS(SELECT 1 FROM sabinapp_metrics.summary_consent_events)
 OR EXISTS(SELECT 1 FROM sabinapp_metrics.user_yearly_summary_counts)
 OR sabinapp_metrics.has_current_summary_consent() THEN
  RAISE EXCEPTION 'Personal summaries must remain disabled';
 END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
