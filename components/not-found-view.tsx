import Link from "next/link";

type NotFoundViewProps = {
  title: string;
  description: string;
  href: string;
  label: string;
};

export function NotFoundView({ title, description, href, label }: NotFoundViewProps) {
  const linkStyle =
    "inline-flex min-h-11 items-center justify-center rounded-xl px-5 py-3 text-center text-sm font-bold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-orange-700";

  return (
    <main className="grid min-h-svh place-items-center bg-orange-50 px-4 py-10 text-gray-950">
      <section aria-labelledby="not-found-title" className="w-full max-w-lg rounded-3xl border border-orange-100 bg-white p-5 shadow-sm sm:p-8">
        <p className="text-sm font-bold text-orange-700">Sabinapp · Error 404</p>
        <h1 id="not-found-title" className="mt-3 text-3xl font-black tracking-tight">{title}</h1>
        <p className="mt-3 leading-relaxed text-gray-700">{description}</p>
        <nav aria-label="Opciones para continuar" className="mt-6 flex flex-col gap-3 sm:flex-row sm:flex-wrap">
          <Link href="/" className={`${linkStyle} bg-gray-950 text-white hover:bg-gray-800`}>
            Volver al inicio
          </Link>
          <Link href={href} className={`${linkStyle} border border-orange-200 text-orange-800 hover:bg-orange-50`}>
            {label}
          </Link>
        </nav>
      </section>
    </main>
  );
}
