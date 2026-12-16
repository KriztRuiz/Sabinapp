BEGIN;
DO $test$
DECLARE d uuid; h text; blocked boolean:=false;
BEGIN
 INSERT INTO public.legal_document_versions(document_key,version,title,body,receipt_kind,required_for_account,content_sha256)
 VALUES('privacy_notice','audit-rollback-'||gen_random_uuid()::text,'Documento sintetico de prueba','Contenido sintetico exclusivo de una prueba transaccional.','notice_acknowledged',true,repeat('0',64))
 RETURNING id,content_sha256 INTO d,h;
 IF h<>encode(sha256(convert_to('Contenido sintetico exclusivo de una prueba transaccional.','UTF8')),'hex') THEN RAISE EXCEPTION 'Hash mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM public.get_public_legal_documents(d)) THEN RAISE EXCEPTION 'Draft exposed'; END IF;
 UPDATE public.legal_document_versions SET published_at=now()-interval '1 year' WHERE id=d;
 IF NOT EXISTS(SELECT 1 FROM public.get_public_legal_documents() WHERE id=d AND published_at=now()) THEN RAISE EXCEPTION 'Publication mismatch'; END IF;
 BEGIN UPDATE public.legal_document_versions SET body='Texto modificado que no debe guardarse.' WHERE id=d; EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Immutable document modified'; END IF;
 blocked:=false;
 BEGIN DELETE FROM public.legal_document_versions WHERE id=d; EXCEPTION WHEN insufficient_privilege THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Published document deleted'; END IF;
 UPDATE public.legal_document_versions SET retired_at=now() WHERE id=d;
 IF EXISTS(SELECT 1 FROM public.get_public_legal_documents() WHERE id=d) OR NOT EXISTS(SELECT 1 FROM public.get_public_legal_documents(d) WHERE retired_at IS NOT NULL) THEN RAISE EXCEPTION 'Retirement mismatch'; END IF;
 blocked:=false;
 BEGIN UPDATE public.legal_document_versions SET retired_at=NULL WHERE id=d; EXCEPTION WHEN invalid_parameter_value THEN blocked:=true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Retired version restored'; END IF;
END $test$;
ROLLBACK;