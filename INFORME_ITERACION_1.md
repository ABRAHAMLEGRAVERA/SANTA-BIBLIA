# SANTA-BIBLIA · Informe de la iteración 1

## Estado honesto
- **No se compiló ni se ejecutó nada en Xcode/dispositivo** (no hay Xcode en este entorno). Todo el Swift está revisado a mano pero **sin compilar**. Los primeros pasos: compilar en Codemagic (`ios-biblia-unsigned`, que ya corre `BibliaTests`) y corregir cualquier error de sintaxis que aparezca.
- **No se hicieron commits ni push.**
- **No se midieron tiempos en el iPad.** No hay cifras "antes/después" reales; el diagnóstico local nuevo servirá para obtenerlas (ver Pruebas).
- Esta iteración cubre importación/RVR1960, rendimiento del interlineal y diagnóstico. **Quedan para las iteraciones 2 y 3:** exégesis, hermenéutica, homilética, y conservar la posición exacta al alternar lectura/interlineal.

## Causas reales de la lentitud del interlineal (por inspección del código y de la BD)
La consulta SQL **no** es el problema (usa la clave primaria; hasta 1784 palabras por capítulo, mediana 486, Juan 3 = 657).
1. `InterlinearTokenFlowView` resolvía Auto Layout (`systemLayoutSizeFitting`) **por cada palabra** en cada `intrinsicContentSize` **y** en cada `layoutSubviews`, sin caché.
2. Una sola firma de contenido incluía el total de tokens: al llegar los datos se **reconstruía el capítulo entero dos veces** (primero con tokens vacíos).
3. Al cambiar de capítulo se mostraban tokens del capítulo anterior hasta terminar la consulta, y la posición de desplazamiento se aplicaba antes de tener la mitad inferior.
4. Sin precarga de capítulos vecinos; caché de 4.

## Cambios
- **Interlineal:** tamaño de cada palabra medido una vez (sin Auto Layout) y layout cacheado por ancho; firmas separadas arriba/abajo (el español se pinta primero, el original se construye una sola vez al llegar); estado "cargando"; descarte de cargas obsoletas; caché LRU de 6 capítulos y precarga de anterior/siguiente en prioridad baja; el scroll al versículo espera a tener ambas mitades.
- **Importador:** `prepare` (leer+validar) / `commit` (atómico), progreso por fases, cancelación segura, detección de reimportación por hash, FTS incremental (antes reconstruía todo el índice) y comprobación de cada `step()` (antes los errores se ignoraban y una escritura parcial podía confirmarse). Migración aditiva de la tabla `versions`. Hoja de revisión en Ajustes.
- **Diagnóstico local:** Ajustes → Diagnóstico local (tiempos de consulta, pintado inicial, reconstrucción, importación; memoria residente; copiar informe). Sin red.

## Archivos
Nuevos: `Logic/DiagnosticsLog.swift`, `Import/ImportValidation.swift`, `Import/ImportReviewModels.swift`, `Views/Settings/ImportReviewSheet.swift`, `Views/Settings/DiagnosticsView.swift`, `BibliaTests/ImportValidationTests.swift`, `tools/validate_bible_json.py`, `docs/RVR1960_LICENCIA_Y_IMPORTACION.md`. Modificados: `TranslationImporter`, `BibleDatabaseManager`, `SQLiteConnection` (busy_timeout), `BibliaViewModel`, `InterlinearReaderView`, `SettingsView`, `project.pbxproj`.

## Pruebas
Verificado de verdad (en Python/SQLite 3.45 de este entorno, no en iOS): la secuencia SQL de FTS incremental (reemplazo sin resultados obsoletos, rollback, integrity-check); las reglas de validación contra la RV1909 incluida (31 102 versículos, 66 libros, 0 errores) y contra variantes dañadas (duplicado conflictivo, salto, ligadura, libro faltante, carácter de reemplazo).
Escritas pero **sin ejecutar**: `ImportValidationTests` (validador, hash, escritura atómica, cancelación que conserva la versión previa, reemplazo sin hits obsoletos, rechazo de PDF y siglas reservadas).
Pasos manuales en el iPad: Ajustes → Diagnóstico → Borrar; abrir Juan 3, activar interlineal, volver a Diagnóstico y leer `interlinear → primer pintado` y `→ completo`; repetir con Salmos 119. Registrar los valores reales.

## Hallazgos sin tocar
- La RV1909 incluida tiene 18 filas de versículo vacías (marcadores de versificación, p. ej. Nm 12:16, Job 40:20-24, Jon 1:17); el texto va en el versículo anterior. El validador las trata como aviso.
- `loadCurrentChapter()` y `verseCount()` consultan SQLite en el hilo principal (rápido con caché, pero evitable).
- `reloadMetadata()` escribe `books/versions` desde hilos de fondo sin sincronización.

## Compilar
Igual que antes: subir a GitHub y ejecutar `ios-biblia-unsigned` en Codemagic. Cambios de esquema: solo columnas aditivas en `versions` del archivo `biblia_imported.sqlite`.
