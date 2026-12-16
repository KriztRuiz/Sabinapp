BEGIN;
CREATE TABLE public.legal_document_versions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 document_key text NOT NULL CHECK (document_key IN ('privacy_notice','terms','business_publication','community_rules','commercial_ads','editorial','cookies')),
 version text NOT NULL CHECK (version ~ '^[A-Za-z0-9._-]{1,80}$'),
 title text NOT NULL CHECK (char_length(trim(title)) BETWEEN 1 AND 180),
 body text NOT NULL CHECK (char_length(trim(body)) BETWEEN 20 AND 100000),
 receipt_kind text NOT NULL CHECK (receipt_kind IN ('notice_acknowledged','agreement_accepted','information_only')),
 required_for_account boolean NOT NULL DEFAULT false CHECK (NOT required_for_account OR receipt_kind <> 'information_only'),
 content_sha256 text NOT NULL CHECK (content_sha256 ~ '^[a-f0-9]{64}$'),
 created_at timestamptz NOT NULL DEFAULT now(),
 published_at timestamptz,
 retired_at timestamptz,
 UNIQUE(document_key,version),
 CHECK (retired_at IS NULL OR (published_at IS NOT NULL AND retired_at >= published_at)),
 CHECK (content_sha256=encode(sha256(convert_to(body,'UTF8')),'hex')),
 CHECK (NOT required_for_account OR document_key IN ('privacy_notice','terms')),
 CHECK ((document_key <> 'privacy_notice' OR receipt_kind='notice_acknowledged') AND (document_key <> 'terms' OR receipt_kind='agreement_accepted'))
);
CREATE UNIQUE INDEX legal_document_one_current ON public.legal_document_versions(document_key) WHERE published_at IS NOT NULL AND retired_at IS NULL;
CREATE TABLE public.legal_document_receipts (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 document_id uuid NOT NULL REFERENCES public.legal_document_versions(id) ON DELETE RESTRICT,
 receipt_kind text NOT NULL CHECK (receipt_kind IN ('notice_acknowledged','agreement_accepted')),
 content_sha256 text NOT NULL CHECK (content_sha256 ~ '^[a-f0-9]{64}$'),
 recorded_at timestamptz NOT NULL DEFAULT now(),
 context text NOT NULL DEFAULT 'account' CHECK (context='account'),
 UNIQUE(user_id,document_id)
);
ALTER TABLE public.legal_document_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.legal_document_receipts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.legal_document_versions,public.legal_document_receipts FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.guard_legal_document_version()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,pg_temp AS $$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.published_at IS NOT NULL OR NEW.retired_at IS NOT NULL THEN
   RAISE EXCEPTION 'Registrar primero el borrador' USING ERRCODE='22023';
  END IF;
  NEW.content_sha256:=encode(sha256(convert_to(NEW.body,'UTF8')),'hex');
  NEW.created_at:=now();
  RETURN NEW;
 END IF;
 IF TG_OP='DELETE' THEN
  IF OLD.published_at IS NOT NULL THEN RAISE EXCEPTION 'Version publicada inmutable' USING ERRCODE='42501'; END IF;
  RETURN OLD;
 END IF;
 IF (NEW.id,NEW.document_key,NEW.version,NEW.title,NEW.body,NEW.receipt_kind,NEW.required_for_account,NEW.content_sha256,NEW.created_at)
 IS DISTINCT FROM (OLD.id,OLD.document_key,OLD.version,OLD.title,OLD.body,OLD.receipt_kind,OLD.required_for_account,OLD.content_sha256,OLD.created_at) THEN
  RAISE EXCEPTION 'Crear una nueva version para modificar el documento' USING ERRCODE='42501';
 END IF;
 IF OLD.published_at IS NULL AND NEW.published_at IS NOT NULL AND NEW.retired_at IS NULL THEN
  NEW.published_at:=now();
 ELSIF OLD.published_at IS NOT NULL AND NEW.published_at IS NOT DISTINCT FROM OLD.published_at AND OLD.retired_at IS NULL AND NEW.retired_at IS NOT NULL THEN
  NEW.retired_at:=now();
 ELSIF (NEW.published_at,NEW.retired_at) IS DISTINCT FROM (OLD.published_at,OLD.retired_at) THEN
  RAISE EXCEPTION 'Transicion documental no valida' USING ERRCODE='22023';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER legal_document_version_guard BEFORE INSERT OR UPDATE OR DELETE ON public.legal_document_versions FOR EACH ROW EXECUTE FUNCTION public.guard_legal_document_version();
REVOKE ALL ON FUNCTION public.guard_legal_document_version() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.get_public_legal_documents(p_document_id uuid DEFAULT NULL)
RETURNS TABLE(id uuid,document_key text,version text,title text,body text,receipt_kind text,required_for_account boolean,content_sha256 text,published_at timestamptz,retired_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT d.id,d.document_key,d.version,d.title,d.body,d.receipt_kind,d.required_for_account,d.content_sha256,d.published_at,d.retired_at
 FROM public.legal_document_versions d
 WHERE d.published_at IS NOT NULL AND d.published_at<=now()
 AND ((p_document_id IS NULL AND d.retired_at IS NULL) OR d.id=p_document_id)
 ORDER BY d.document_key
$$;

CREATE FUNCTION public.get_my_legal_receipts()
RETURNS TABLE(document_id uuid,document_key text,version text,title text,receipt_kind text,content_sha256 text,recorded_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT r.document_id,d.document_key,d.version,d.title,r.receipt_kind,r.content_sha256,r.recorded_at
 FROM public.legal_document_receipts r JOIN public.legal_document_versions d ON d.id=r.document_id
 WHERE auth.uid() IS NOT NULL AND r.user_id=auth.uid()
 ORDER BY r.recorded_at DESC LIMIT 200
$$;

CREATE FUNCTION public.record_my_legal_receipt(p_document_id uuid,p_content_sha256 text,p_confirmed boolean)
RETURNS timestamptz LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); d public.legal_document_versions%ROWTYPE; t timestamptz;
BEGIN
 IF u IS NULL OR NOT public.is_current_user_adult() THEN RAISE EXCEPTION 'Cuenta adulta activa requerida' USING ERRCODE='42501'; END IF;
 IF p_confirmed IS DISTINCT FROM true THEN RAISE EXCEPTION 'Confirmacion expresa requerida' USING ERRCODE='22023'; END IF;
 SELECT * INTO d FROM public.legal_document_versions WHERE id=p_document_id FOR SHARE;
 IF NOT FOUND OR d.published_at IS NULL OR d.published_at>now() OR d.retired_at IS NOT NULL OR d.receipt_kind='information_only' OR d.content_sha256 IS DISTINCT FROM p_content_sha256 THEN
  RAISE EXCEPTION 'Documento no vigente o version distinta' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.legal_document_receipts(user_id,document_id,receipt_kind,content_sha256)
 VALUES(u,d.id,d.receipt_kind,d.content_sha256) ON CONFLICT(user_id,document_id) DO NOTHING;
 SELECT r.recorded_at INTO t FROM public.legal_document_receipts r WHERE r.user_id=u AND r.document_id=d.id;
 RETURN t;
END $$;
REVOKE ALL ON FUNCTION public.get_public_legal_documents(uuid),public.get_my_legal_receipts(),public.record_my_legal_receipt(uuid,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_public_legal_documents(uuid) TO anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_legal_receipts(),public.record_my_legal_receipt(uuid,text,boolean) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
