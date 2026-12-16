import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { InviteForm } from "./invite-form";
import { requestLink, revokeLink, cancelInvite } from "./actions";

type LinkRow = { id:string; relationship:string; status:string; requested_at:string; my_side:string };
const statusLabels: Record<string,string> = {pending_review:"Pendiente de revisión",approved:"Aprobada",rejected:"Rechazada",revoked:"Revocada"};
const relations: Record<string,string> = {mother:"Madre",father:"Padre",legal_representative:"Representante legal"};
const notices: Record<string,string> = {requested:"Solicitud enviada. No habilita la participación por sí sola.",revoked:"Vinculación revocada.",cancelled:"Código cancelado.",invalid:"No se pudo registrar la solicitud. Verifica el código, tu perfil y los límites.",failed:"No se pudo completar la operación."};
export default async function Page({searchParams}:{searchParams:Promise<{result?:string}>}) {
  const supabase = await createClient();
  const {data:{user}} = await supabase.auth.getUser();
  if(!user) redirect("/auth/login");
  const [{data:age},{data:complete},{data,error}] = await Promise.all([
    supabase.rpc("get_my_age_group"),supabase.rpc("is_profile_complete",{target_user_id:user.id}),supabase.rpc("get_my_guardian_links")
  ]);
  const rows=(data??[]) as LinkRow[];
  const open=rows.some(r=>r.my_side==="minor"&&["pending_review","approved"].includes(r.status));
  const {result}=await searchParams;
  return <main className="mx-auto max-w-3xl space-y-6 px-6 py-10 text-gray-950">
    <Link href="/dashboard/perfil" className="text-sm font-semibold text-orange-700">Volver al perfil</Link>
    <h1 className="text-3xl font-bold">Vinculación con representante legal</h1>
    <p className="text-gray-700">Procedimiento privado de prueba. La autorización requiere revisión manual y un protocolo de acreditación validado. No compartas identificaciones, contraseñas ni datos familiares en este formulario.</p>
    {result && notices[result] && <p role="status" className="rounded-lg bg-amber-50 p-4 text-amber-900">{notices[result]}</p>}
    {complete===true && age==="minor" && !open && <section className="space-y-4 rounded-xl border bg-white p-5">
      <h2 className="text-lg font-bold">Invita a tu representante</h2><InviteForm key={result??"idle"}/>
      <form action={cancelInvite}><button className="rounded-lg border px-3 py-2 text-sm">Cancelar código vigente</button></form>
    </section>}
    {complete===true && age==="adult" && <section className="rounded-xl border bg-white p-5">
      <h2 className="text-lg font-bold">Solicitar vinculación</h2>
      <form action={requestLink} className="mt-4 space-y-4">
        <label className="block text-sm font-semibold">Código privado<input name="code" required minLength={32} maxLength={32} autoComplete="off" className="mt-1 block w-full rounded-lg border p-2 font-mono"/></label>
        <label className="block text-sm font-semibold">Relación<select name="relationship" required className="mt-1 block w-full rounded-lg border p-2"><option value="">Selecciona</option><option value="mother">Madre</option><option value="father">Padre</option><option value="legal_representative">Representante legal</option></select></label>
        <label className="flex gap-2 text-sm"><input type="checkbox" name="acknowledge" required/>Declaro que solicito la vinculación como representante legal. Entiendo que esta declaración no acredita la representación ni sustituye la revisión.</label>
        <button className="rounded-lg bg-orange-700 px-4 py-2 font-semibold text-white">Enviar solicitud</button>
      </form>
    </section>}
    <section className="rounded-xl border bg-white p-5"><h2 className="text-lg font-bold">Mis vinculaciones</h2>
      {error ? <p role="alert">No se pudieron consultar las solicitudes.</p> : !rows.length ? <p className="mt-2 text-sm text-gray-600">No hay solicitudes registradas.</p> : <ul className="mt-3 divide-y">{rows.map(r=><li key={r.id} className="space-y-2 py-4">
        <p className="font-semibold">{statusLabels[r.status]??r.status} · {relations[r.relationship]??r.relationship}</p>
        <p className="text-sm text-gray-600">Referencia {r.id.slice(0,8)} · {r.my_side==="minor"?"Cuenta adolescente":"Representante"} · {new Date(r.requested_at).toLocaleDateString("es-MX",{timeZone:"America/Monterrey"})}</p>
        {["pending_review","approved"].includes(r.status) && <form action={revokeLink}><input type="hidden" name="id" value={r.id}/><button className="rounded-lg border border-red-300 px-3 py-2 text-sm font-semibold text-red-800">Revocar vinculación</button></form>}
      </li>)}</ul>}
    </section>
  </main>;
}
