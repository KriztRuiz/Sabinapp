"use client";
import { useActionState } from "react";
import { generateInvite, type InviteState } from "./actions";

const initial: InviteState = {};
export function InviteForm() {
  const [state, action, pending] = useActionState(generateInvite, initial);
  return <form action={action} className="space-y-3">
    <button disabled={pending} className="rounded-lg bg-orange-700 px-4 py-2 font-semibold text-white disabled:opacity-50">{pending ? "Generando…" : "Generar código privado"}</button>
    {state.error && <p role="alert" className="text-sm text-red-800">{state.error}</p>}
    {state.code && <div className="rounded-lg border border-orange-200 p-4">
      <p className="text-sm font-semibold">Comparte este código únicamente con tu representante de confianza. Caduca en 24 horas y solo se puede usar una vez.</p>
      <p className="mt-2 break-all select-all font-mono text-base">{state.code}</p>
      <button type="button" onClick={() => navigator.clipboard.writeText(state.code!)} className="mt-2 rounded-lg border px-3 py-2 text-sm">Copiar código</button>
    </div>}
  </form>;
}
