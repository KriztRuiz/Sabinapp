import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { LEGAL_DOCUMENTS, formatLegalDate, type LegalDocument } from "@/lib/legal/documents";

export default async function LegalPage() {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("get_public_legal_documents");
  const documents = (data ?? []) as LegalDocument[];
  return (
    <main className="mx-auto max-w-4xl space-y-6 px-6 py-10 text-gray-950">
      <Link href="/" className="text-sm font-semibold text-orange-700 underline">Volver a Sabinapp</Link>
      <header className="space-y-3">
        <h1 className="text-3xl font-bold">Centro legal</h1>
        <p className="text-gray-700">Consulta los documentos publicados, su versión y fecha de vigencia. Los documentos en preparación no son condiciones vigentes.</p>
      </header>
      {error ? <p role="alert" className="rounded-lg border p-4">No fue posible consultar los documentos. Intenta nuevamente.</p> :
        <section className="grid gap-3" aria-label="Documentos legales">
          {LEGAL_DOCUMENTS.map(([key, label]) => {
            const doc = documents.find((item) => item.document_key === key);
            return <article key={key} className="rounded-xl border border-gray-200 bg-white p-5">
              <h2 className="text-lg font-bold">{doc?.title ?? label}</h2>
              {doc ? <>
                <p className="mt-2 text-sm text-gray-600">Versión {doc.version} · Vigente desde {formatLegalDate(doc.published_at)}</p>
                <Link href={"/legal/"+doc.id} className="mt-3 inline-flex font-semibold text-orange-700 underline">Consultar documento</Link>
              </> : <p className="mt-2 text-sm text-gray-600">Pendiente de publicación.</p>}
            </article>;
          })}
        </section>}
      <Link href="/dashboard/perfil/legal" className="inline-flex font-semibold text-orange-700 underline">Consultar mis registros de aceptación</Link>
    </main>
  );
}
