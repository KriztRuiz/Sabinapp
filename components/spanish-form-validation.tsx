"use client";

import { useEffect } from "react";

type Field = HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement;

function isField(target: EventTarget | null): target is Field {
  return target instanceof HTMLInputElement ||
    target instanceof HTMLSelectElement ||
    target instanceof HTMLTextAreaElement;
}

function spanishMessage(field: Field): string {
  const v = field.validity;
  if (v.valueMissing) {
    if (field instanceof HTMLSelectElement) return "Selecciona una opción de la lista.";
    if (field instanceof HTMLInputElement && field.type === "checkbox")
      return "Marca esta casilla para continuar.";
    if (field instanceof HTMLInputElement && field.type === "radio")
      return "Selecciona una opción.";
    if (field instanceof HTMLInputElement && field.type === "file")
      return "Selecciona un archivo.";
    return "Completa este campo.";
  }
  if (v.typeMismatch) {
    if (field instanceof HTMLInputElement && field.type === "email")
      return "Ingresa un correo electrónico válido.";
    if (field instanceof HTMLInputElement && field.type === "url")
      return "Ingresa una dirección web válida.";
    return "Ingresa un valor válido.";
  }
  if (v.badInput) return "Ingresa un valor válido.";
  if (v.patternMismatch) return field.title || "Verifica el formato de este campo.";
  if (v.tooShort) return "Ingresa al menos " + (field instanceof HTMLSelectElement ? "" : field.minLength) + " caracteres.";
  if (v.tooLong) return "Reduce la longitud de este campo.";
  if (v.rangeUnderflow) return "El valor es menor que el mínimo permitido.";
  if (v.rangeOverflow) return "El valor supera el máximo permitido.";
  if (v.stepMismatch) return "Ingresa un valor dentro de los intervalos permitidos.";
  return "Revisa este campo.";
}

export default function SpanishFormValidation() {
  useEffect(() => {
    // Record only messages assigned by this component.
    const ownMessages = new WeakMap<Field, string>();

    function clearOwn(field: Field) {
      const own = ownMessages.get(field);
      if (own !== undefined && field.validationMessage === own) {
        field.setCustomValidity("");
      }
      ownMessages.delete(field);
    }

    function invalid(event: Event) {
      const field = event.target;
      if (!isField(field)) return;
      clearOwn(field);
      // Respect messages supplied by individual forms.
      if (field.validity.customError || field.validity.valid) return;
      const message = spanishMessage(field);
      field.setCustomValidity(message);
      ownMessages.set(field, message);
    }

    function edited(event: Event) {
      if (!isField(event.target)) return;
      clearOwn(event.target);
      // Changing a radio option may validate other controls in its group.
      if (event.target instanceof HTMLInputElement &&
          event.target.type === "radio" && event.target.form) {
        const radio = event.target;
        for (const control of Array.from(radio.form?.elements ?? [])) {
          if (control instanceof HTMLInputElement && control.type === "radio" &&
              control.name === radio.name) clearOwn(control);
        }
      }
    }

    document.addEventListener("invalid", invalid, true);
    document.addEventListener("input", edited, true);
    document.addEventListener("change", edited, true);
    return () => {
      document.removeEventListener("invalid", invalid, true);
      document.removeEventListener("input", edited, true);
      document.removeEventListener("change", edited, true);
    };
  }, []);

  return null;
}
