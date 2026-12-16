BEGIN;
CREATE TABLE public.guardian_link_invites (
  minor_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  code_hash text NOT NULL UNIQUE CHECK (code_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  CHECK (expires_at > created_at)
);
CREATE TABLE public.guardian_link_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  minor_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  guardian_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  relationship text NOT NULL CHECK (relationship IN ('mother','father','legal_representative')),
  status text NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_review','approved','rejected','revoked')),
  requested_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  evidence_ref text CHECK (evidence_ref ~ '^EXP-[A-Z0-9-]{4,40}$'),
  revoked_at timestamptz,
  revoked_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  CHECK (minor_id <> guardian_id),
  CHECK (status <> 'approved' OR (reviewed_at IS NOT NULL AND evidence_ref IS NOT NULL)),
  CHECK (status <> 'revoked' OR revoked_at IS NOT NULL)
);
CREATE UNIQUE INDEX guardian_link_one_open_per_minor ON public.guardian_link_requests(minor_id) WHERE status IN ('pending_review','approved');
CREATE INDEX guardian_link_guardian_time ON public.guardian_link_requests(guardian_id,requested_at DESC);
CREATE TABLE public.guardian_link_release (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  enabled boolean NOT NULL DEFAULT false
);
INSERT INTO public.guardian_link_release(singleton,enabled) VALUES(true,false);
ALTER TABLE public.guardian_link_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.guardian_link_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.guardian_link_release ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.guardian_link_invites,public.guardian_link_requests,public.guardian_link_release FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.create_my_guardian_invite()
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); c text;
BEGIN
 IF u IS NULL OR NOT public.is_profile_complete(u) OR public.get_my_age_group()<>'minor' THEN
  RAISE EXCEPTION 'Cuenta no elegible' USING ERRCODE='42501';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-minor:'||u::text,0));
 IF EXISTS(SELECT 1 FROM public.guardian_link_requests WHERE minor_id=u AND status IN ('pending_review','approved')) THEN
  RAISE EXCEPTION 'Ya existe una vinculacion abierta' USING ERRCODE='22023';
 END IF;
 IF EXISTS(SELECT 1 FROM public.guardian_link_invites WHERE minor_id=u AND created_at>now()-interval '60 seconds') THEN
  RAISE EXCEPTION 'Espera un minuto para generar otro codigo' USING ERRCODE='22023';
 END IF;
 c:=replace(gen_random_uuid()::text,'-','');
 INSERT INTO public.guardian_link_invites(minor_id,code_hash,expires_at)
 VALUES(u,encode(sha256(convert_to(c,'UTF8')),'hex'),now()+interval '24 hours')
 ON CONFLICT(minor_id) DO UPDATE SET code_hash=EXCLUDED.code_hash,created_at=now(),expires_at=EXCLUDED.expires_at;
 RETURN c;
END $$;

CREATE OR REPLACE FUNCTION public.request_my_guardian_link(p_code text,p_relationship text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); m uuid; result uuid; h text;
BEGIN
 IF u IS NULL OR NOT public.is_profile_complete(u) OR NOT public.is_current_user_adult() THEN
  RAISE EXCEPTION 'Cuenta adulta completa requerida' USING ERRCODE='42501';
 END IF;
 IF p_code IS NULL OR p_code !~ '^[0-9a-f]{32}$' OR p_relationship IS NULL OR p_relationship NOT IN ('mother','father','legal_representative') THEN
  RAISE EXCEPTION 'Solicitud no valida' USING ERRCODE='22023';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-adult:'||u::text,0));
 IF (SELECT count(*) FROM public.guardian_link_requests WHERE guardian_id=u AND requested_at>now()-interval '24 hours')>=5 THEN
  RAISE EXCEPTION 'Limite diario de solicitudes' USING ERRCODE='22023';
 END IF;
 h:=encode(sha256(convert_to(p_code,'UTF8')),'hex');
 SELECT i.minor_id INTO m FROM public.guardian_link_invites i WHERE i.code_hash=h AND i.expires_at>now();
 IF m IS NULL OR m=u THEN RAISE EXCEPTION 'Codigo no disponible' USING ERRCODE='22023'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('guardian-minor:'||m::text,0));
 IF NOT EXISTS(SELECT 1 FROM public.guardian_link_invites i WHERE i.minor_id=m AND i.code_hash=h AND i.expires_at>now())
 OR NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=m AND p.status='active' AND p.profile_completed_at IS NOT NULL AND p.birthdate<= (public.sabinapp_local_date()-interval '13 years')::date AND p.birthdate>(public.sabinapp_local_date()-interval '18 years')::date) THEN
  RAISE EXCEPTION 'Codigo no disponible' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.guardian_link_requests(minor_id,guardian_id,relationship) VALUES(m,u,p_relationship) RETURNING id INTO result;
 DELETE FROM public.guardian_link_invites WHERE minor_id=m;
 RETURN result;
END $$;

CREATE OR REPLACE FUNCTION public.get_my_guardian_links()
RETURNS TABLE(id uuid,relationship text,status text,requested_at timestamptz,reviewed_at timestamptz,revoked_at timestamptz,my_side text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT r.id,r.relationship,r.status,r.requested_at,r.reviewed_at,r.revoked_at,
 CASE WHEN r.minor_id=auth.uid() THEN 'minor' ELSE 'guardian' END
 FROM public.guardian_link_requests r
 WHERE auth.uid() IS NOT NULL AND (r.minor_id=auth.uid() OR r.guardian_id=auth.uid())
 ORDER BY r.requested_at DESC LIMIT 100
$$;

CREATE OR REPLACE FUNCTION public.revoke_my_guardian_link(p_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sesion requerida' USING ERRCODE='42501'; END IF;
 UPDATE public.guardian_link_requests SET status='revoked',revoked_at=now(),revoked_by=auth.uid()
 WHERE id=p_id AND (minor_id=auth.uid() OR guardian_id=auth.uid()) AND status IN ('pending_review','approved');
 IF NOT FOUND THEN RAISE EXCEPTION 'Vinculacion no disponible' USING ERRCODE='42501'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public.get_admin_guardian_links()
RETURNS TABLE(id uuid,minor_name text,guardian_name text,relationship text,status text,requested_at timestamptz,reviewed_at timestamptz,evidence_ref text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT r.id,m.full_name,g.full_name,r.relationship,r.status,r.requested_at,r.reviewed_at,r.evidence_ref
 FROM public.guardian_link_requests r JOIN public.profiles m ON m.id=r.minor_id JOIN public.profiles g ON g.id=r.guardian_id
 WHERE auth.uid() IS NOT NULL AND public.is_profile_complete(auth.uid()) AND public.is_current_user_adult() AND public.has_role('admin')
 ORDER BY (r.status='pending_review') DESC,r.requested_at DESC LIMIT 100
$$;

CREATE OR REPLACE FUNCTION public.review_guardian_link(p_id uuid,p_decision text,p_evidence_ref text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE r public.guardian_link_requests%ROWTYPE; u uuid:=auth.uid();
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
  IF NOT EXISTS(SELECT 1 FROM public.guardian_link_release WHERE singleton AND enabled) THEN RAISE EXCEPTION 'Aprobacion deshabilitada hasta validar protocolo de evidencia' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.profiles m JOIN public.profiles g ON g.id=r.guardian_id WHERE m.id=r.minor_id AND m.status='active' AND g.status='active' AND m.profile_completed_at IS NOT NULL AND g.profile_completed_at IS NOT NULL AND m.birthdate<=(public.sabinapp_local_date()-interval '13 years')::date AND m.birthdate>(public.sabinapp_local_date()-interval '18 years')::date AND g.birthdate<=(public.sabinapp_local_date()-interval '18 years')::date AND g.birthdate>=(public.sabinapp_local_date()-interval '120 years')::date) THEN
   RAISE EXCEPTION 'Perfiles no elegibles' USING ERRCODE='42501';
  END IF;
 END IF;
 IF p_decision='revoked' THEN
  UPDATE public.guardian_link_requests SET status='revoked',revoked_at=now(),revoked_by=u WHERE id=p_id;
 ELSE
  UPDATE public.guardian_link_requests SET status=p_decision,reviewed_at=now(),reviewed_by=u,evidence_ref=CASE WHEN p_decision='approved' THEN p_evidence_ref ELSE NULL END WHERE id=p_id;
 END IF;
END $$;

REVOKE ALL ON FUNCTION public.create_my_guardian_invite(),public.request_my_guardian_link(text,text),public.get_my_guardian_links(),public.revoke_my_guardian_link(uuid),public.get_admin_guardian_links(),public.review_guardian_link(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.create_my_guardian_invite(),public.request_my_guardian_link(text,text),public.get_my_guardian_links(),public.revoke_my_guardian_link(uuid),public.get_admin_guardian_links(),public.review_guardian_link(uuid,text,text) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
