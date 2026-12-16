import Link from "next/link";
import { notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { LEGAL_ID_PATTERN, formatLegalDate, type LegalDocument } from "@/lib/legal/documents";

export default async function LegalDocumentPage({params}: {params: Promise<{documentId: string}>}) {
  const {documentId} = await params;
  if (!LEGAL_ID_PATTERN.test(documentId)) notFound();
  const supabase = await createClient();
  const {data, error} = await supabase.rpc("get_public_legal_documents", {p_document_id:documentId});
  if (error) throw new Error("No fue posible consultar el documento legal.");
  const doc = ((data??[]) as LegalDocument[])[0];
  if (!doc) notFound();
  return <main className="mx-auto max-w-4xl space-y-6 px-6 py-10 text-gray-950">
    <Link href="/legal" className="font-semibold text-orange-700 underline">Volver al centro legal</Link>
    <header className="space-y-2">
      <h1 className="text-3xl font-bold">{doc.title}</h1>
      <p className="text-sm text-gray-600">Versión {doc.version} · Publicado {formatLegalDate(doc.published_at)}</p>
      {doc.retired_at && <p className="rounded-lg bg-amber-50 p-3 text-sm text-amber-900">Versión histórica. Dejó de estar vigente el {formatLegalDate(doc.retired_at)}.</p>}
    </header>
    <article className="whitespace-pre-wrap break-words rounded-xl border bg-white p-6 leading-7">{doc.body}</article>
    <p className="break-all font-mono text-xs text-gray-600">SHA-256: {doc.content_sha256}</p>
  </main>;
}
