# BIBLIA — Aplicación iOS Nativa para iPad Air 2 (iOS 15.8.9+)

Aplicación bíblica nativa en **Swift** y **SwiftUI / UIKit**, optimizada específicamente para **iPad Air 2 (iOS 15.8.9, chip Apple A8X, 2 GB de RAM)** y compatible con **iOS 15.0 o superior**. Funciona **100% sin conexión a Internet**.

## Funciones incluidas

1. **Lector bíblico completo (66 libros)**:
   - Navegación instantánea por libro, capítulo y versículo (`QuickNavigatorSheet`) diseñada para uso en casa y durante cultos dominicales.
   - Modo lectura pública / púlpito a pantalla completa con texto grande y opción de mantener la pantalla encendida.
   - Tipografía ajustable (Serif / Sans), tamaño de letra, espaciado entre versículos y números de versículos ocultables.
   - Tres temas calibrados: **Claro**, **Oscuro** y **Sepia**.
   - Continuar lectura desde el último pasaje e historial persistente.
2. **Biblioteca de versiones e importación modular**:
   - Incluye textos íntegros de dominio público: **Reina-Valera 1909 (RV1909)**, **King James Version 1769 (KJV)** y **American Standard Version 1901 (ASV)**.
   - Importador modular local para añadir traducciones legalmente disponibles (por ejemplo RVR1960, NVI, LBLA, NTV, DHH, RVC, NBLA, etc.) en formatos **`.json`**, **`.xml` (Zefania / OSIS)** o **`.sqlite` / `.db`** desde la app Archivos sin modificar el código.
3. **Favoritos, Marcadores, Colecciones y Notas**:
   - Selección de uno o varios versículos con un toque.
   - Colecciones preconfiguradas (**Predicaciones**, **Promesas**, **Salvación**, **Oración**, **Santificación**, **Iglesia**, **Evangelismo**) y colecciones personalizadas.
   - Etiquetas, comentarios personales, notas por versículo o capítulo organizadas en cuadernos, buscador dentro de favoritos/notas y respaldo exportable en JSON.
4. **Modo Estudio Bíblico**:
   - Panel de estudio integrado junto al texto en iPad horizontal o como espacio dedicado.
   - **327,982 referencias cruzadas** (OpenBible / Treasury of Scripture Knowledge).
   - Diccionario bíblico y glosario textual modular, contexto canónico de los 66 libros y buscador léxico Strong.
5. **Modo Interlineal Griego y Hebreo**:
   - Nuevo Testamento griego (**SBLGNT**, 137,741 palabras) y Antiguo Testamento hebreo (**WLCM**, 469,476 tokens) alineados palabra por palabra con **Reina-Valera 1909** (Aquifer CC0).
   - Vista Sencilla y Detallada, transliteración académica al alfabeto latino, morfología en español (RMAC / decodificador hebreo), diccionario **Strong completo (14,197 entradas)** y **concordancia en vivo** por palabra con salto directo a cualquier pasaje.
6. **Comparación de Versiones y Buscador SQLite FTS5**:
   - Comparación en pantalla dividida o lista entre las versiones instaladas que seleccione el usuario.
   - Búsqueda rápida offline indexada con **SQLite FTS5** (insensible a tildes), frases exactas entre comillas, filtros por testamento/libro/versión y detección automática de citas (`Jn 3:16`, `Sal 23`, `1 Co 13:4-7`).
7. **Compartir y Tarjetas Visuales**:
   - Copiar texto y referencia con versión, hoja nativa de compartir segura para iPad y generador ligero de tarjetas visuales (`UIGraphicsImageRenderer`, compatible con iOS 15).

## Optimización para iPad Air 2 (A8X · 2 GB RAM · iOS 15.8.9)

- Cero APIs exclusivas de iOS 16, 17 o 18.
- Cero dependencias externas pesadas; utiliza `SQLite3` y `Compression` nativos de Apple.
- La base de datos `Resources/biblia_core.sqlite.deflate` (26,2 MB) se descomprime en streaming (búfer de 64 KB) en el primer arranque hacia `Application Support` con exclusión de iCloud Backup y caché SQLite limitada a 2 MB por conexión.
- Caché LRU acotada a 8 capítulos en memoria con liberación automática ante `applicationDidReceiveMemoryWarning`.

## Fuentes abiertas y de dominio público

- **Reina-Valera 1909** y alineaciones RV09: [BibleAquifer/ReinaValera1909](https://github.com/BibleAquifer/ReinaValera1909) (Dominio Público CC0) y [scrollmapper/bible_databases](https://github.com/scrollmapper/bible_databases).
- **King James Version (1769)** y **American Standard Version (1901)**: Dominio Público.
- **Griego NT (SBLGNT)** y **Hebreo OT (WLCM)**: SBLGNT (CC BY 4.0) / Westminster Leningrad Codex.
- **Diccionario Strong (Hebreo y Griego)**: [openscriptures/strongs](https://github.com/openscriptures/strongs).
- **Morfología RMAC en español**: [eliranwong/OpenGNT](https://github.com/eliranwong/OpenGNT) (CC BY-SA 4.0).
- **Referencias cruzadas**: OpenBible.info / Treasury of Scripture Knowledge (CC BY).

## Estructura del proyecto

```
SANTA-BIBLIA/
├── Biblia.xcodeproj/
│   ├── project.pbxproj
│   └── xcshareddata/xcschemes/Biblia.xcscheme
├── Biblia/
│   ├── App/
│   ├── Assets.xcassets/
│   ├── Base.lproj/LaunchScreen.storyboard
│   ├── Database/
│   ├── Import/
│   ├── Logic/
│   ├── Models/
│   ├── Theme/
│   ├── ViewModels/
│   ├── Views/
│   └── Info.plist
├── BibliaTests/
│   └── BibliaCoreTests.swift
├── Resources/
│   └── biblia_core.sqlite.deflate
├── codemagic.yaml
├── README.md
└── .gitignore
```

## Cómo subir a GitHub desde Termux y compilar en CodeMagic

1. Descomprime `SANTA-BIBLIA-IOS.zip` y entra en la carpeta `SANTA-BIBLIA`:
   ```bash
   unzip SANTA-BIBLIA-IOS.zip
   cd SANTA-BIBLIA
   git init
   git branch -M main
   git remote add origin https://github.com/ABRAHAMLEGRAVERA/SANTA-BIBLIA.git
   git add .
   git commit -m "Proyecto completo BIBLIA iPadOS 15"
   git push -u origin main
   ```
2. Conecta el repositorio `ABRAHAMLEGRAVERA/SANTA-BIBLIA` en **CodeMagic**.
3. Ejecuta el flujo que necesites en `codemagic.yaml`:
   - **`ios-biblia-unsigned`**: ejecuta `BibliaTests` en simulador iPad y genera `build/ios/ipa/Biblia-unsigned.ipa` sin requerir certificados de Apple (útil para verificación o firma posterior con AltStore / Sideloadly).
   - **`ios-biblia-signed`**: requiere configurar en CodeMagic tu certificado y perfil de aprovisionamiento (`ad_hoc` / `development` / `app_store`) asociados al Bundle ID `com.abrahamlegravera.biblia` para generar un `.ipa` firmado listo para instalar en el iPad Air 2.


## Iteración 1 (importación segura, interlineal más rápido, diagnóstico)
Ver `INFORME_ITERACION_1.md` y `docs/RVR1960_LICENCIA_Y_IMPORTACION.md`. La app no incluye RVR1960 (derechos de autor); se importa desde una fuente autorizada con validación e integridad. Los PDF no se importan.
