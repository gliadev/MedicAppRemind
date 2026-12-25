# <img src="docs/screenshots/icon.svg" alt="" width="40" align="top" /> MediRemind

App para iPhone y iPad que te recuerda cada toma y te avisa antes de que se acaben las pastillas. La he hecho pensando en personas mayores y pacientes crónicos. En revisión en el App Store · [web](https://gliadev.github.io/MedicAppRemind/)

<img src="docs/screenshots/recorrido.png" alt="Recorrido por la app: tomas de hoy, lista de medicamentos, detalle y edición" width="260" />

## Qué hace

- Notificación a la hora de cada toma, que se puede marcar desde la propia notificación.
- Descuenta el stock y calcula cuántos días quedan.
- Alta a mano, escaneando la caja o dictando la pauta (Apple Intelligence, en el dispositivo).
- Calendario, Siri y sincronización con iCloud.
- Español e inglés. Dynamic Type y VoiceOver; ningún estado depende solo del color.

## Arquitectura y stack

100% frameworks de Apple, **cero dependencias externas**.

```
Domain (value types) → SwiftData @Model → @Query / View
                     ↘ Services (Notifications, Calendar, Intents)
```

| Área | Tecnología |
|---|---|
| Lenguaje | Swift 6.2 — modo estricto, `StrictConcurrency = complete`, Approachable Concurrency |
| UI | SwiftUI exclusivamente, Liquid Glass (iOS 26) |
| Persistencia | SwiftData como Single Source of Truth local |
| Sincronización | CloudKit (contenedor privado, `NSPersistentCloudKitContainer`) |
| Notificaciones | UserNotifications (recordatorios de toma + bajo stock) |
| Calendario | EventKit |
| Siri / Atajos | App Intents + `AppShortcutsProvider` |
| Red | `URLSession` + `async/await` + `Codable` |
| Tests | Swift Testing (`@Test`, `#expect`, `#require`) |

**Principios:** dominio puro y testeable para los cálculos clínicos, `@Query` solo dentro de vistas,
escrituras vía `@ModelActor`, schema CloudKit-safe desde el diseño, cero warnings (tratados como error),
strings en String Catalog (nada hardcodeado).

## Estructura del repositorio

```
MedicAppRemind/            # Código de la app, organizado por feature
MedicAppRemindTests/       # Tests unitarios (Swift Testing)
MedicAppRemind.xcodeproj/  # Proyecto Xcode
MedicAppRemind.xctestplan  # Plan de tests
ci_scripts/                # Scripts de Xcode Cloud
docs/screenshots/          # Capturas del README
```

## Privacidad

Privacidad por diseño: tus datos viven en tu dispositivo y en tu iCloud privado.
Sin servidor propio ni analítica. Solo el escáner consulta el registro público de medicamentos de la AEMPS (CIMA) con el código de la caja, sin enviar datos personales. No se recopilan ni se venden datos.

> MediRemind no sustituye el consejo de un profesional sanitario.

## Build

Proyecto: `MedicAppRemind-iOS/MedicAppRemind/MedicAppRemind.xcodeproj`.
Requiere Xcode 26+ y iOS/iPadOS 26+. Build y tests desde Xcode (`Cmd+B` / `Cmd+U`).

## Licencia

Pendiente de definir.

Contacto: support@gliadev.dev
