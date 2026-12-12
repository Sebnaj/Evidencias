# Evidencias académicas

Aplicación nativa para macOS que organiza tareas y exámenes en PDF mediante una nomenclatura uniforme, sin depender de Python ni de entornos virtuales.

## Ejemplos

| Evidencia | Nombre |
| --- | --- |
| Tarea 1 de AVT, alto/medio/bajo | `T1AVTAMB.pdf` |
| Examen 2 de MC, alto/bajo | `E2MCAB.pdf` |
| Tarea 1 de ED, alto | `T1EDA.pdf` |

Los archivos se combinan en orden alto, medio y bajo. Los originales se conservan y los PDF se procesan localmente.

## Instalación 1.2

Apple Silicon (M1 o posterior), macOS 12 o posterior. Descarga el código desde **Code → Download ZIP**, descomprímelo y abre `Instalar.command` (o ejecuta `/bin/bash Instalar.command` desde esa carpeta). Si faltan las herramientas de Apple, ejecuta `xcode-select --install`.

El instalador compila la app, la instala en `~/Applications/Evidencias.app` y genera un ZIP portátil en el Escritorio. Ese ZIP puede copiarse a otras Mac Apple Silicon sin Python, Homebrew ni Xcode. La firma es local (ad hoc), no está notarizada.

## Tecnología

SwiftUI, AppKit y PDFKit. No se incluyen archivos ni datos de alumnos. El código fuente y el instalador requieren verificación de compilación y ejecución en macOS. PDFKit puede no conservar firmas digitales, marcadores o estructuras especiales.

## Herramienta independiente: organizar entregas

`organizar_entregas.sh` copia y renombra los PDF de subcarpetas por alumno. Ejecuta `bash /ruta/a/organizar_entregas.sh` desde la carpeta que contiene las subcarpetas. No forma parte de la app ni del DMG. No subas entregas de alumnos al repositorio público.

## DMG universal

Consulta [Releases](https://github.com/Sebnaj/Evidencias/releases) para descargar el DMG una vez completada la compilación. Abre el DMG y arrastra Evidencias a Aplicaciones. No se necesita Xcode, Python ni Homebrew para ejecutar la aplicación precompilada. Firma ad hoc, sin notarización. Para compilar manualmente en macOS con las herramientas de Apple: `bash scripts/build-dmg.sh`. El resultado queda en `dist/`. El flujo de GitHub Actions publica el primer release de cada versión y conserva los builds posteriores como artefactos, sin sobrescribir releases existentes.


## Organizador de entregas (aplicación independiente)

Aplicación nativa para macOS 12 o posterior, Apple Silicon e Intel. Se encuentra en `Organizador/` y se distribuye con su propio DMG y etiqueta de release `organizador-v1.0`. La aplicación Evidencias original no cambia.

1. Selecciona o arrastra la carpeta madre o el ZIP de las entregas.
2. Indica Tarea/Examen, número y materia.
3. Pulsa **Revisar archivos** y revisa los nombres de salida.
4. Elige la carpeta de destino y pulsa **Organizar PDF**.

Se copia cada PDF directamente dentro de la subcarpeta de un alumno, usando el segundo campo de nombres separados por " - ", o el nombre completo si no existe ese separador. Si hay varios PDF, se numeran en orden de nombre. Los archivos existentes se omiten. Los originales no cambian. Los ZIP se leen localmente sin extraer rutas del archivo; se admite una carpeta envolvente común en el ZIP. No se desciende recursivamente en subcarpetas de los alumnos. No se procesan archivos que no sean PDF. Los ZIP con nombres incompatibles pueden abrirse primero en Finder.

Compilación local: `bash scripts/build-organizador-dmg.sh`. GitHub Actions crea el DMG universal y su SHA-256 en un release independiente. Firma ad hoc, sin notarización.
