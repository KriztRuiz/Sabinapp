import Link from "next/link";

export const metadata = { title: "Enlace vencido | Sabinapp" };

export default function ExpiredEmailLinkPage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-md flex-col justify-center px-4 py-8">
      <section className="rounded-2xl border border-gray-200 bg-white p-5 shadow-sm sm:p-8">
        <p className="text-sm font-medium text-orange-600">Sabinapp</p>
        <h1 className="mt-2 text-2xl font-bold text-gray-950">
          Este enlace ya se usó o venció
        </h1>
        <p className="mt-3 text-sm text-gray-700">
          Si quieres cambiar tu contraseña, solicita otro enlace de recuperación.
          Si ya la cambiaste, puedes iniciar sesión con tu nueva contraseña.
        </p>
        <Link href="/auth/forgot-password" className="mt-6 block rounded-lg bg-gray-950 px-4 py-3 text-center font-semibold text-white hover:bg-gray-800">
          Solicitar otro enlace
        </Link>
        <Link href="/auth/login" className="mt-3 block rounded-lg py-2 text-center font-semibold text-orange-700 hover:underline">
          Iniciar sesión
        </Link>
      </section>
    </main>
  );
}
