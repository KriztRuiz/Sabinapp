BEGIN;
CREATE FUNCTION public.get_my_pending_account_legal_documents()
RETURNS TABLE(document_id uuid,document_key text,version text,title text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT d.id,d.document_key,d.version,d.title
 FROM public.legal_document_versions d
 WHERE auth.uid() IS NOT NULL AND public.is_current_user_adult()
 AND d.published_at IS NOT NULL AND d.published_at<=now() AND d.retired_at IS NULL AND d.required_for_account
 AND NOT EXISTS(SELECT 1 FROM public.legal_document_receipts r WHERE r.user_id=auth.uid() AND r.document_id=d.id AND r.content_sha256=d.content_sha256 AND r.receipt_kind=d.receipt_kind)
 ORDER BY d.document_key
$$;
REVOKE ALL ON FUNCTION public.get_my_pending_account_legal_documents() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_pending_account_legal_documents() TO authenticated;
CREATE OR REPLACE FUNCTION public.get_my_legal_receipts()
RETURNS TABLE(document_id uuid,document_key text,version text,title text,receipt_kind text,content_sha256 text,recorded_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,pg_temp AS $$
 SELECT r.document_id,d.document_key,d.version,d.title,r.receipt_kind,r.content_sha256,r.recorded_at
 FROM public.legal_document_receipts r JOIN public.legal_document_versions d ON d.id=r.document_id
 WHERE auth.uid() IS NOT NULL AND r.user_id=auth.uid()
 ORDER BY (d.retired_at IS NULL) DESC,r.recorded_at DESC LIMIT 200
$$;
NOTIFY pgrst,'reload schema';
COMMIT;
