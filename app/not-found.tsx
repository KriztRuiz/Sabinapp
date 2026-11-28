import { NotFoundView } from "@/components/not-found-view";

export const metadata = { title: "Página no encontrada | Sabinapp" };

export default function NotFound() {
  return (
    <NotFoundView
      title="Página no encontrada"
      description="Revisa la dirección o busca un negocio en el directorio de Sabinas Hidalgo."
      href="/negocios"
      label="Ir al directorio"
    />
  );
}
