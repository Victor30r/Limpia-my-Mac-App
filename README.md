# Limpia My Mac App

Aplicación original para macOS creada con SwiftUI. Ofrece limpieza local con confirmación y no incluye antivirus ni gestión de archivos en la nube.

## Funciones

- Escaneo de cachés y registros desde carpetas seleccionadas.
- Detección recursiva de archivos grandes.
- Análisis del volumen, espacio ocupado y elementos limpiables.
- Detección de bundles `.app` y desinstalación con archivos de soporte comunes.
- Detección de archivos duplicados mediante SHA-256.
- Revisión de elementos de inicio en `~/Library/LaunchAgents`.
- Selección individual o total de resultados.
- Movimiento de elementos a la Papelera, sin borrado directo.
- Interfaz original, sin recursos gráficos de otras aplicaciones.

## Requisitos

- macOS 13 o posterior.
- Swift 5.9 o posterior, o Xcode 14 o posterior.

## Ejecutar

Abre `Package.swift` en Xcode, selecciona el scheme `LimpiaMyMac` y ejecuta la aplicación.

También puedes compilar y ejecutar desde la terminal en un Mac con Swift instalado:

```bash
swift run LimpiaMyMac
```

## Pruebas

```bash
swift test
```

Las pruebas crean carpetas temporales y no modifican cachés, registros o aplicaciones reales.

## Seguridad

- Solo escanea carpetas seleccionadas o ubicaciones predeterminadas del usuario.
- Los elementos seleccionados se mueven a la Papelera; no se eliminan directamente del disco.
- La desinstalación mueve la app y archivos de soporte comunes de `~/Library` a la Papelera.
- No modifica carpetas del sistema como `/System` o `/Library`.
- No hay funciones de antivirus, sincronización en la nube o carga de archivos.

## Estructura

- `Sources/LimpiaMyMacCore`: modelos, análisis, escaneo, duplicados y desinstalación.
- `Sources/LimpiaMyMac`: aplicación e interfaces SwiftUI por sección.
- `Tests/LimpiaMyMacTests`: pruebas del núcleo de limpieza.
