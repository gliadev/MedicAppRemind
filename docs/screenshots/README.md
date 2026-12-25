# Capturas del README

Capturas reales del simulador (iPhone 18 Pro, 402×874, 2026-12-02). Las usan el
README raíz y la web (`docs/index.html`, `docs/eu/`). Para actualizarlas, sustituye
cada archivo **manteniendo el nombre**.

| Archivo | Qué capturar | Notas |
|---|---|---|
| `01-hoy.png` | Vista **Hoy**: tomas del día + progreso | Gancho principal |
| `02-lista.png` | **Lista de medicamentos** con `StockBadge` (ok / bajo / crítico) visibles | Poblar 3–4 meds, uno en stock bajo |
| `03-detalle.png` | **Detalle**: stat cards (pastillas / días), pauta, botón "Registrar toma" | |
| `04-recordatorio.png` | **Notificación** de toma con acciones rápidas | Mockup si no se puede capturar la notificación real |
| `05-accesibilidad.png` | Misma pantalla (Hoy o Detalle) con **Dynamic Type AX3–AX5** | Evidencia el enfoque accesibilidad-first |
| `icon.svg` | App Icon (mismas piezas que `AppIcon.icon`, sin efectos de cristal) | Cabecera del README |

## Cómo generarlas (simulador)

1. Ejecuta en el simulador del dispositivo de referencia (ES y EN).
2. Pobla datos de ejemplo coherentes (3–4 medicamentos, uno en stock bajo).
3. Para la 05: Ajustes ▸ Accesibilidad ▸ Pantalla y tamaño de texto ▸ tamaños AX.
4. Captura con `Cmd+S` en el simulador y renombra según la tabla.

> Plan completo (tamaños App Store 6.9"/6.5", set ES/EN): `../appstore/Screenshots.md`.
