BEGIN;
CREATE TABLE public.privacy_requests (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 requester_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
 client_request_id uuid NOT NULL,
 request_kind text NOT NULL CHECK (request_kind IN ('access','rectification','cancellation','opposition','consent_revocation','account_closure')),
 description text NOT NULL CHECK (char_length(trim(description)) BETWEEN 10 AND 1200),
 status text NOT NULL DEFAULT 'received' CHECK (status IN ('received','in_review','awaiting_information')),
 received_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(requester_id,client_request_id)
);
CREATE INDEX privacy_requests_owner_time ON public.privacy_requests(requester_id,received_at DESC);
CREATE INDEX privacy_requests_status_time ON public.privacy_requests(status,received_at);
CREATE TABLE public.privacy_request_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 request_id uuid NOT NULL REFERENCES public.privacy_requests(id) ON DELETE RESTRICT,
 actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
 event_kind text NOT NULL CHECK (event_kind IN ('received','review_started','information_requested','information_provided')),
 message text CHECK (message IS NULL OR char_length(trim(message)) BETWEEN 10 AND 1200),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX privacy_request_events_request_time ON public.privacy_request_events(request_id,created_at,id);
ALTER TABLE public.privacy_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.privacy_request_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.privacy_requests,public.privacy_request_events FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.create_my_privacy_request(p_client_request_id uuid,p_request_kind text,p_description text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); r public.privacy_requests%ROWTYPE; v_id uuid; v_description text:=trim(p_description);
BEGIN
 IF u IS NULL OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=u) THEN
  RAISE EXCEPTION 'Cuenta autenticada requerida' USING ERRCODE='42501';
 END IF;
 IF p_client_request_id IS NULL OR p_request_kind IS NULL OR p_request_kind NOT IN ('access','rectification','cancellation','opposition','consent_revocation','account_closure') OR v_description IS NULL OR char_length(v_description) NOT BETWEEN 10 AND 1200 THEN
  RAISE EXCEPTION 'Solicitud no valida' USING ERRCODE='22023';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('privacy-request:'||u::text,0));
 SELECT * INTO r FROM public.privacy_requests WHERE requester_id=u AND client_request_id=p_client_request_id;
 IF FOUND THEN
  IF r.request_kind IS DISTINCT FROM p_request_kind OR r.description IS DISTINCT FROM v_description THEN RAISE EXCEPTION 'Referencia de solicitud reutilizada' USING ERRCODE='22023'; END IF;
  RETURN r.id;
 END IF;
 INSERT INTO public.privacy_requests(requester_id,client_request_id,request_kind,description) VALUES(u,p_client_request_id,p_request_kind,v_description) RETURNING id INTO v_id;
 INSERT INTO public.privacy_request_events(request_id,actor_id,event_kind) VALUES(v_id,u,'received');
 RETURN v_id;
END $$;

CREATE FUNCTION public.get_my_privacy_requests(p_limit int DEFAULT 50,p_offset int DEFAULT 0)
RETURNS TABLE(id uuid,request_kind text,description text,status text,received_at timestamptz,updated_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT r.id,r.request_kind,r.description,r.status,r.received_at,r.updated_at
 FROM public.privacy_requests r WHERE auth.uid() IS NOT NULL AND r.requester_id=auth.uid()
 ORDER BY r.received_at DESC,r.id LIMIT greatest(1,least(coalesce(p_limit,50),100)) OFFSET greatest(0,least(coalesce(p_offset,0),10000))
$$;

CREATE FUNCTION public.get_my_privacy_request_events(p_id uuid)
RETURNS TABLE(id uuid,event_kind text,message text,created_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT e.id,e.event_kind,e.message,e.created_at FROM public.privacy_request_events e
 JOIN public.privacy_requests r ON r.id=e.request_id
 WHERE auth.uid() IS NOT NULL AND r.requester_id=auth.uid() AND r.id=p_id
 ORDER BY e.created_at,e.id LIMIT 200
$$;

CREATE FUNCTION public.add_my_privacy_request_information(p_id uuid,p_message text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); v_message text:=trim(p_message);
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Sesion requerida' USING ERRCODE='42501'; END IF;
 IF v_message IS NULL OR char_length(v_message) NOT BETWEEN 10 AND 1200 THEN RAISE EXCEPTION 'Mensaje no valido' USING ERRCODE='22023'; END IF;
 UPDATE public.privacy_requests SET status='in_review',updated_at=now()
 WHERE id=p_id AND requester_id=u AND status='awaiting_information';
 IF NOT FOUND THEN RAISE EXCEPTION 'Solicitud no disponible' USING ERRCODE='42501'; END IF;
 INSERT INTO public.privacy_request_events(request_id,actor_id,event_kind,message) VALUES(p_id,u,'information_provided',v_message);
END $$;

CREATE FUNCTION public.get_admin_privacy_requests(p_limit int DEFAULT 50,p_offset int DEFAULT 0)
RETURNS TABLE(id uuid,requester_name text,request_kind text,description text,status text,received_at timestamptz,updated_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT r.id,p.full_name,r.request_kind,r.description,r.status,r.received_at,r.updated_at
 FROM public.privacy_requests r LEFT JOIN public.profiles p ON p.id=r.requester_id
 WHERE auth.uid() IS NOT NULL AND public.is_current_user_adult() AND public.is_profile_complete(auth.uid()) AND public.has_role('admin')
 ORDER BY r.received_at,r.id LIMIT greatest(1,least(coalesce(p_limit,50),100)) OFFSET greatest(0,least(coalesce(p_offset,0),10000))
$$;

CREATE FUNCTION public.get_admin_privacy_request_events(p_id uuid)
RETURNS TABLE(id uuid,event_kind text,message text,created_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT e.id,e.event_kind,e.message,e.created_at FROM public.privacy_request_events e
 WHERE auth.uid() IS NOT NULL AND public.is_current_user_adult() AND public.is_profile_complete(auth.uid()) AND public.has_role('admin') AND e.request_id=p_id
 ORDER BY e.created_at,e.id LIMIT 200
$$;

CREATE FUNCTION public.triage_privacy_request(p_id uuid,p_action text,p_message text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); v_message text:=nullif(trim(p_message),''); v_status text; v_event text;
BEGIN
 IF u IS NULL OR NOT public.is_current_user_adult() OR NOT public.is_profile_complete(u) OR NOT public.has_role('admin') THEN
  RAISE EXCEPTION 'No autorizado' USING ERRCODE='42501';
 END IF;
 IF p_action IS NULL OR p_action NOT IN ('review','request_information') OR (v_message IS NOT NULL AND char_length(v_message) NOT BETWEEN 10 AND 1200) OR (p_action='request_information' AND v_message IS NULL) THEN
  RAISE EXCEPTION 'Accion no valida' USING ERRCODE='22023';
 END IF;
 v_status:=CASE WHEN p_action='review' THEN 'in_review' ELSE 'awaiting_information' END;
 v_event:=CASE WHEN p_action='review' THEN 'review_started' ELSE 'information_requested' END;
 UPDATE public.privacy_requests SET status=v_status,updated_at=now()
 WHERE id=p_id AND status IN ('received','in_review','awaiting_information') AND status<>v_status;
 IF NOT FOUND THEN RAISE EXCEPTION 'Solicitud o transicion no disponible' USING ERRCODE='22023'; END IF;
 INSERT INTO public.privacy_request_events(request_id,actor_id,event_kind,message) VALUES(p_id,u,v_event,v_message);
END $$;

REVOKE ALL ON FUNCTION public.create_my_privacy_request(uuid,text,text),public.get_my_privacy_requests(int,int),public.get_my_privacy_request_events(uuid),public.add_my_privacy_request_information(uuid,text),public.get_admin_privacy_requests(int,int),public.get_admin_privacy_request_events(uuid),public.triage_privacy_request(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.create_my_privacy_request(uuid,text,text),public.get_my_privacy_requests(int,int),public.get_my_privacy_request_events(uuid),public.add_my_privacy_request_information(uuid,text),public.get_admin_privacy_requests(int,int),public.get_admin_privacy_request_events(uuid),public.triage_privacy_request(uuid,text,text) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
