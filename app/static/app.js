// Solo detalles de interacción; la app funciona igual sin JavaScript.

// Eliminar en dos pasos, sin modal: el primer clic pide confirmar, el segundo envía.
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-borrar]");
  if (!b || b.dataset.armado) return;
  e.preventDefault();
  const t = b.querySelector(".t");
  b.dataset.armado = "1";
  b.classList.add("armado");
  t.textContent = "¿Seguro?";
  setTimeout(() => {
    delete b.dataset.armado;
    b.classList.remove("armado");
    t.textContent = "Eliminar";
  }, 3500);
});

// Guardar: el botón muestra progreso y no se puede pulsar dos veces.
document.addEventListener("submit", (e) => {
  const b = e.target.querySelector("[data-envio]");
  if (!b || e.defaultPrevented) return;
  setTimeout(() => { b.disabled = true; b.classList.add("cargando"); }, 0);
});
window.addEventListener("pageshow", () => {
  document.querySelectorAll("[data-envio]").forEach((b) => { b.disabled = false; b.classList.remove("cargando"); });
});

// Los avisos se van solos a los 5 s.
document.querySelectorAll(".aviso").forEach((a) => {
  setTimeout(() => { a.classList.add("sale"); setTimeout(() => a.remove(), 320); }, 5000);
});
