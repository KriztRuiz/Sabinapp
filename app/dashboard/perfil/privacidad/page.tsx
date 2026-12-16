import Link from "next/link";
import { redirect } from "next/navigation";
import { randomUUID } from "node:crypto";
import { createClient } from "@/lib/supabase/server";
import { formatLegalDate } from "@/lib/legal/documents";
import { PAGE_SIZE, PRIVACY_REQUEST_KINDS, PRIVACY_STATUS, PRIVACY_EVENTS, privacyKindLabel, privacyPage, type PrivacyRequest, type PrivacyEvent } from "@/lib/legal/privacy-requests";
import { createRequest, provideInformation } from "./actions";

const path="/dashboard/perfil/privacidad";
const messages:Record<string,string>={received:"Solicitud registrada para revisión.",updated:"Información agregada.",failed:"No se pudo completar la operación.",invalid:"Revisa los datos del formulario."};

export default async function PrivacyPage({searchParams}:{searchParams:Promise<{page?:string;solicitud?:string;result?:string}>}) {
  const supabase=await createClient();
  const {data:{user}}=await supabase.auth.getUser();
  if(!user)redirect("/auth/login");
  const params=await searchParams;
  const page=privacyPage(params.page);
  const {data,error}=await supabase.rpc("get_my_privacy_requests",{p_limit:PAGE_SIZE+1,p_offset:(page-1)*PAGE_SIZE});
  const all=(data??[]) as PrivacyRequest[];
  const rows=all.slice(0,PAGE_SIZE);
  const selected=rows.find(r=>r.id===params.solicitud);
  const events=selected?await supabase.rpc("get_my_privacy_request_events",{p_id:selected.id}):null;
  return <main className="mx-auto max-w-4xl space-y-6 px-6 py-10 text-gray-950">
    <Link href="/dashboard/perfil" className="font-semibold text-orange-700 underline">Volver al perfil</Link>
    <h1 className="text-3xl font-bold">Solicitudes de privacidad</h1>
    <p className="rounded-lg bg-amber-50 p-4 text-sm text-amber-900">Canal en fase beta. No introduzcas identificaciones oficiales, contraseñas, datos sensibles ni información de otras personas. El procedimiento formal de acreditación, entrega y resolución todavía se está preparando. En esta fase no se ejecutan cambios ni eliminaciones automáticas.</p>
    {params.result&&messages[params.result]&&<p role="status" className="rounded-lg border p-4">{messages[params.result]}</p>}
    <section className="rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Nueva solicitud sobre mis datos</h2>
      <form action={createRequest} className="mt-4 space-y-4">
        <input type="hidden" name="client_id" value={randomUUID()}/>
        <label className="block text-sm font-semibold">Tipo de solicitud<select name="kind" required className="mt-1 block w-full rounded-lg border p-3"><option value="">Selecciona</option>{PRIVACY_REQUEST_KINDS.map(([key,label])=><option key={key} value={key}>{label}</option>)}</select></label>
        <label className="block text-sm font-semibold">Describe lo que solicitas<textarea name="description" required minLength={10} maxLength={1200} rows={4} className="mt-1 block w-full rounded-lg border p-3" placeholder="Describe los datos o el tratamiento, sin adjuntar documentos."/></label>
        <button className="rounded-lg bg-orange-700 px-4 py-2 font-semibold text-white">Registrar solicitud</button>
      </form>
    </section>
    <section className="rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Mis solicitudes</h2>
      {error?<p role="alert">No se pudieron consultar tus solicitudes.</p>:!rows.length?<p className="mt-3 text-sm text-gray-600">No hay solicitudes en esta página.</p>:<ul className="mt-3 divide-y">{rows.map(r=><li key={r.id} className="space-y-1 py-3">
        <Link href={path+"?page="+page+"&solicitud="+r.id} className="font-semibold text-orange-700 underline">{privacyKindLabel(r.request_kind)} · {PRIVACY_STATUS[r.status]??r.status}</Link>
        <p className="text-sm text-gray-600">Folio {r.id.slice(0,8)} · {formatLegalDate(r.received_at)}</p>
      </li>)}</ul>}
      <nav className="mt-4 flex gap-4 text-sm">{page>1&&<Link href={path+"?page="+(page-1)}>Anterior</Link>}{all.length>PAGE_SIZE&&<Link href={path+"?page="+(page+1)}>Siguiente</Link>}</nav>
    </section>
    {selected&&<section className="space-y-4 rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Detalle del folio {selected.id.slice(0,8)}</h2>
      <p className="whitespace-pre-wrap break-words">{selected.description}</p>
      <h3 className="font-bold">Historial</h3>
      {events?.error?<p role="alert">No se pudo consultar el historial.</p>:<ul className="divide-y">{((events?.data??[]) as PrivacyEvent[]).map(e=><li key={e.id} className="py-3"><p className="font-semibold">{PRIVACY_EVENTS[e.event_kind]??e.event_kind}</p><p className="text-xs text-gray-600">{formatLegalDate(e.created_at)}</p>{e.message&&<p className="mt-1 whitespace-pre-wrap break-words">{e.message}</p>}</li>)}</ul>}
      {selected.status==="awaiting_information"&&<form action={provideInformation} className="space-y-3 border-t pt-4"><input type="hidden" name="id" value={selected.id}/><label className="block text-sm font-semibold">Información adicional (sin documentos ni datos sensibles)<textarea name="message" required minLength={10} maxLength={1200} rows={3} className="mt-1 block w-full rounded-lg border p-3"/></label><button className="rounded-lg border px-4 py-2 font-semibold">Enviar información</button></form>}
    </section>}
  </main>;
}
