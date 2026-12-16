import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { formatLegalDate, type LegalDocument, type LegalReceipt } from "@/lib/legal/documents";
import { recordLegalReceipt } from "./actions";

export default async function MyLegalPage({searchParams}:{searchParams:Promise<{result?:string}>}) {
  const supabase=await createClient();
  const {data:{user}}=await supabase.auth.getUser();
  if(!user) redirect("/auth/login");
  const [docsResult,receiptsResult,ageResult,profileResult]=await Promise.all([
    supabase.rpc("get_public_legal_documents"),
    supabase.rpc("get_my_legal_receipts"),
    supabase.rpc("get_my_age_group"),
    supabase.from("profiles").select("privacy_accepted_at").eq("id",user.id).maybeSingle()
  ]);
  const docs=(docsResult.data??[]) as LegalDocument[];
  const receipts=(receiptsResult.data??[]) as LegalReceipt[];
  const recorded=new Set(receipts.map(r=>r.document_id));
  const adult=ageResult.data==="adult";
  const {result}=await searchParams;
  return <main className="mx-auto max-w-4xl space-y-6 px-6 py-10 text-gray-950">
    <Link href="/dashboard/perfil" className="font-semibold text-orange-700 underline">Volver al perfil</Link>
    <h1 className="text-3xl font-bold">Mis documentos legales</h1>
    <Link href="/dashboard/perfil/privacidad" className="inline-flex font-semibold text-orange-700 underline">Solicitudes de privacidad y derechos ARCO</Link>
    <p className="text-gray-700">Aquí se conservan los registros vinculados a una versión concreta. El reconocimiento del aviso de privacidad no equivale a aceptar todos los tratamientos opcionales.</p>
    {profileResult.data?.privacy_accepted_at && <section className="rounded-xl border bg-white p-5">
      <h2 className="font-bold">Registro histórico anterior</h2>
      <p className="mt-2 text-sm text-gray-700">{formatLegalDate(profileResult.data.privacy_accepted_at)} · Sin versión documental acreditada. Se conserva separado de los registros nuevos.</p>
    </section>}
    {result && <p role="status" className="rounded-lg border p-4">{result==="saved"?"Registro guardado.":"No se pudo registrar. Revisa el documento vigente y confirma expresamente."}</p>}
    {!adult && <p className="rounded-lg bg-amber-50 p-4 text-sm text-amber-900">Puedes consultar los documentos publicados. La aceptación de condiciones para adolescentes requiere un procedimiento específico de representación; no está habilitada aquí.</p>}
    <section className="space-y-4">
      <h2 className="text-xl font-bold">Documentos vigentes</h2>
      {docsResult.error||receiptsResult.error ? <p role="alert">No se pudieron verificar los documentos o tus registros.</p> : !docs.length ? <p className="rounded-lg border bg-white p-4 text-gray-700">Todavía no hay versiones legales publicadas.</p> : docs.map(doc=><article key={doc.id} className="space-y-3 rounded-xl border bg-white p-5">
        <h3 className="font-bold">{doc.title}</h3>
        <p className="text-sm text-gray-600">Versión {doc.version} · {recorded.has(doc.id)?"Registrado":doc.receipt_kind==="information_only"?"Informativo":doc.required_for_account?"Registro pendiente para la cuenta":"Registro disponible"}</p>
        <Link href={"/legal/"+doc.id} className="font-semibold text-orange-700 underline">Leer versión completa</Link>
        {adult && !recorded.has(doc.id) && doc.receipt_kind!=="information_only" && <form action={recordLegalReceipt} className="space-y-3 border-t pt-3">
          <input type="hidden" name="document_id" value={doc.id}/>
          <input type="hidden" name="content_sha256" value={doc.content_sha256}/>
          <label className="flex items-start gap-2 text-sm"><input type="checkbox" name="confirmed" required className="mt-1"/>{doc.receipt_kind==="notice_acknowledged"?"Confirmo que recibí y tuve acceso a esta versión del aviso.":"He leído y acepto las condiciones de esta versión."}</label>
          <button className="rounded-lg bg-orange-700 px-4 py-2 font-semibold text-white">Guardar registro</button>
        </form>}
      </article>)}
    </section>
    <section className="rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Historial versionado</h2>
      {receiptsResult.error?<p role="alert">No fue posible consultar tu historial.</p>:!receipts.length?<p className="mt-3 text-sm text-gray-600">No hay registros versionados.</p>:<ul className="mt-3 divide-y">{receipts.map(r=><li key={r.document_id} className="space-y-1 py-3">
        <Link href={"/legal/"+r.document_id} className="font-semibold text-orange-700 underline">{r.title} · {r.version}</Link>
        <p className="text-sm text-gray-600">{r.receipt_kind==="notice_acknowledged"?"Aviso reconocido":"Condiciones aceptadas"} · {formatLegalDate(r.recorded_at)}</p>
      </li>)}</ul>}
    </section>
  </main>;
}
