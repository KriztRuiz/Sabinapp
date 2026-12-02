import { useState } from "react";

export function FixedBannerPricing({
  initialUnit = "day",
  initialDays = 1,
}: {
  initialUnit?: "day" | "week";
  initialDays?: number;
}) {
  const [unit, setUnit] = useState(initialUnit);
  const [quantity, setQuantity] = useState(String(initialUnit === "week" ? initialDays / 7 : initialDays));
  const weekly = unit === "week";
  const count = Number(quantity);
  const valid = Number.isSafeInteger(count) && count > 0;
  const days = count * (weekly ? 7 : 1);
  const total = count * (weekly ? 150 : 50);

  return (
    <section className="space-y-4 rounded-3xl border border-violet-200 bg-violet-50 p-6">
      <h2 className="text-xl font-black text-gray-950">Duración y precio</h2>
      <p className="text-sm text-gray-700">Elige por día o por semana. Cada semana cubre 7 días consecutivos.</p>
      <label className="block text-sm font-bold">Tarifa
        <select name="billingUnit" value={unit} onChange={event => setUnit(event.target.value === "week" ? "week" : "day")}
          className="mt-2 block w-full rounded-xl border border-violet-300 bg-white px-3 py-3">
          <option value="day">Por día · $50 MXN</option>
          <option value="week">Por semana · $150 MXN</option>
        </select>
      </label>
      <label className="block text-sm font-bold">{weekly ? "Número de semanas" : "Número de días"}
        <input type="number" min="1" required step="1" value={quantity} onChange={event => setQuantity(event.target.value)}
          className="mt-2 block w-full rounded-xl border border-violet-300 bg-white px-3 py-3" />
      </label>
      <input type="hidden" name="requestedDays" value={valid ? days : ""} />
      <p aria-live="polite" className="rounded-xl bg-white p-4 font-bold">
        {valid ? `Total: $${total.toLocaleString("es-MX")} MXN · ${days} ${days === 1 ? "día" : "días"}` : "Introduce una cantidad de períodos completos."}
      </p>
      <p className="text-sm text-gray-700">El pago se solicita después de la aprobación del anuncio.</p>
    </section>
  );
}
