import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { formatLegalDate } from "@/lib/legal/documents";
import { PAGE_SIZE, PRIVACY_STATUS, PRIVACY_EVENTS, privacyKindLabel, privacyPage, type PrivacyRequest, type PrivacyEvent } from "@/lib/legal/privacy-requests";
import { triageRequest } from "./actions";

const path="/dashboard/admin/usuarios/privacidad";
type AdminRequest=PrivacyRequest&{requester_name:string|null};
export default async function AdminPrivacyPage({searchParams}:{searchParams:Promise<{page?:string;solicitud?:string;result?:string}>}) {
  const supabase=await createClient();
  const {data:{user}}=await supabase.auth.getUser();
  if(!user)redirect("/auth/login");
  const [admin,adult,complete]=await Promise.all([supabase.rpc("has_role",{role_key:"admin"}),supabase.rpc("is_current_user_adult"),supabase.rpc("is_profile_complete",{target_user_id:user.id})]);
  if(admin.data!==true||adult.data!==true||complete.data!==true)redirect("/dashboard");
  const params=await searchParams;
  const page=privacyPage(params.page);
  const {data,error}=await supabase.rpc("get_admin_privacy_requests",{p_limit:PAGE_SIZE+1,p_offset:(page-1)*PAGE_SIZE});
  const all=(data??[]) as AdminRequest[];
  const rows=all.slice(0,PAGE_SIZE);
  const selected=rows.find(r=>r.id===params.solicitud);
  const events=selected?await supabase.rpc("get_admin_privacy_request_events",{p_id:selected.id}):null;
  return <main className="mx-auto max-w-5xl space-y-6 px-6 py-10 text-gray-950">
    <Link href="/dashboard/admin/usuarios" className="font-semibold text-orange-700 underline">Volver a usuarios</Link>
    <h1 className="text-3xl font-bold">Revisión privada de solicitudes ARCO</h1>
    <p className="rounded-lg bg-amber-50 p-4 text-sm text-amber-900">Beta: recepción y revisión inicial. No constituye verificación de identidad, resolución formal ni ejecución de una solicitud. No pidas documentos sensibles por este formulario. Las fechas de recepción se conservan para el seguimiento; los plazos legales y la entrega requieren el procedimiento definitivo.</p>
    {params.result&&<p role="status" className="rounded-lg border p-3">{params.result==="saved"?"Estado actualizado.":"No se pudo actualizar."}</p>}
    <section className="rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Bandeja de solicitudes</h2>
      {error?<p role="alert">No fue posible consultar la bandeja.</p>:!rows.length?<p className="mt-2 text-sm">No hay solicitudes en esta página.</p>:<ul className="mt-3 divide-y">{rows.map(r=><li key={r.id} className="space-y-1 py-3">
        <Link href={path+"?page="+page+"&solicitud="+r.id} className="font-semibold text-orange-700 underline">{privacyKindLabel(r.request_kind)} · {PRIVACY_STATUS[r.status]??r.status}</Link>
        <p className="text-sm text-gray-700">{r.requester_name??"Perfil no disponible"} · Folio {r.id.slice(0,8)} · {formatLegalDate(r.received_at)}</p>
      </li>)}</ul>}
      <nav className="mt-4 flex gap-4 text-sm">{page>1&&<Link href={path+"?page="+(page-1)}>Anterior</Link>}{all.length>PAGE_SIZE&&<Link href={path+"?page="+(page+1)}>Siguiente</Link>}</nav>
    </section>
    {selected&&<section className="space-y-4 rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Folio {selected.id.slice(0,8)} · {selected.requester_name??"Perfil no disponible"}</h2>
      <p className="whitespace-pre-wrap break-words">{selected.description}</p>
      {events?.error?<p role="alert">No se pudo consultar el historial.</p>:<ul className="divide-y">{((events?.data??[]) as PrivacyEvent[]).map(e=><li key={e.id} className="py-3"><p className="font-semibold">{PRIVACY_EVENTS[e.event_kind]??e.event_kind}</p><p className="text-xs text-gray-600">{formatLegalDate(e.created_at)}</p>{e.message&&<p className="mt-1 whitespace-pre-wrap break-words">{e.message}</p>}</li>)}</ul>}
      {selected.status!=="in_review"&&<form action={triageRequest}><input type="hidden" name="id" value={selected.id}/><input type="hidden" name="page" value={page}/><input type="hidden" name="action" value="review"/><button className="rounded-lg border px-4 py-2 font-semibold">Marcar en revisión</button></form>}
      {selected.status!=="awaiting_information"&&<form action={triageRequest} className="space-y-3 border-t pt-4"><input type="hidden" name="id" value={selected.id}/><input type="hidden" name="page" value={page}/><input type="hidden" name="action" value="request_information"/><label className="block text-sm font-semibold">Mensaje visible para el solicitante<textarea name="message" required minLength={10} maxLength={1200} rows={3} className="mt-1 block w-full rounded-lg border p-3"/></label><button className="rounded-lg bg-orange-700 px-4 py-2 font-semibold text-white">Solicitar aclaración</button></form>}
    </section>}
  </main>;
}
