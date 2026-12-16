import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { reviewLink } from "./actions";

type Row={id:string;minor_name:string;guardian_name:string;relationship:string;status:string;requested_at:string;evidence_ref:string|null};
const statuses:Record<string,string>={pending_review:"Pendiente",approved:"Aprobada",rejected:"Rechazada",revoked:"Revocada"};
const relationships:Record<string,string>={mother:"Madre",father:"Padre",legal_representative:"Representante legal"};
export default async function Page({searchParams}:{searchParams:Promise<{result?:string}>}) {
  const supabase=await createClient();
  const {data:{user}}=await supabase.auth.getUser();
  if(!user)redirect("/auth/login");
  const [{data:admin},{data:complete}]=await Promise.all([supabase.rpc("has_role",{role_key:"admin"}),supabase.rpc("is_profile_complete",{target_user_id:user.id})]);
  if(admin!==true||complete!==true)redirect("/dashboard");
  const [{data,error},{data:release,error:releaseError}]=await Promise.all([supabase.rpc("get_admin_guardian_links"),supabase.rpc("get_admin_guardian_release")]);
  const enabled=!releaseError&&release?.[0]?.enabled===true;
  const rows=(data??[]) as Row[];
  const {result}=await searchParams;
  return <main className="mx-auto max-w-5xl space-y-6 px-6 py-10 text-gray-950">
    <Link href="/dashboard/admin/usuarios" className="text-sm font-semibold text-orange-700">Volver a usuarios</Link>
    <h1 className="text-3xl font-bold">Revisión privada de vinculaciones</h1>
    <p className="rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">{enabled?"Aprobación habilitada para el protocolo registrado. Verifica el expediente antes de aprobar.":"Aprobación deshabilitada hasta validar y activar el protocolo de acreditación."} No ingreses documentos ni datos sensibles en la referencia.</p>
    {result && <p role="status" className="rounded-lg border p-3">{result==="saved"?"Decisión registrada.":"No se pudo registrar la decisión. Revisa el estado y los permisos."}</p>}
    {error ? <p role="alert">No se pudieron consultar las solicitudes.</p> : !rows.length ? <p>No hay solicitudes.</p> : rows.map(r=><article key={r.id} className="space-y-3 rounded-xl border bg-white p-5">
      <h2 className="font-bold">{statuses[r.status]??r.status} · {r.id.slice(0,8)}</h2>
      <p>Adolescente: {r.minor_name}</p><p>Representante: {r.guardian_name} · {relationships[r.relationship]??r.relationship}</p>
      <p className="text-sm text-gray-600">{new Date(r.requested_at).toLocaleDateString("es-MX",{timeZone:"America/Monterrey"})}</p>
      {r.evidence_ref && <p className="text-sm">Expediente: {r.evidence_ref}</p>}
      {r.status==="pending_review" && <div className="flex flex-wrap items-end gap-3">
        <form action={reviewLink} className="space-y-2"><input type="hidden" name="id" value={r.id}/><input type="hidden" name="decision" value="approved"/><label className="block text-sm">Referencia de expediente<input disabled={!enabled} name="evidence" required pattern="EXP-[A-Z0-9-]{4,40}" maxLength={44} placeholder="EXP-XXXX" className="mt-1 block rounded-lg border p-2"/></label><button disabled={!enabled} className="rounded-lg bg-green-800 px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">Aprobar</button></form>
        <form action={reviewLink}><input type="hidden" name="id" value={r.id}/><input type="hidden" name="decision" value="rejected"/><button className="rounded-lg border px-4 py-2 text-sm">Rechazar</button></form>
      </div>}
      {r.status==="approved" && <form action={reviewLink}><input type="hidden" name="id" value={r.id}/><input type="hidden" name="decision" value="revoked"/><button className="rounded-lg border border-red-300 px-4 py-2 text-sm text-red-800">Revocar</button></form>}
    </article>)}
  </main>;
}
