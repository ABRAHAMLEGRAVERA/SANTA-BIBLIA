# RVR1960: decisión de licencia e importación

## Qué se evaluó
`La_Biblia_Reina-Valera_1960_para_descargar.pdf` (1720 páginas, A5, generado con pdfLaTeX; **tiene capa de texto**, no requiere OCR).

## Decisión: NO se integra el texto de ese PDF
1. **Licencia.** La página 2 del PDF dice: "All rights reserved. Copyright 2001–2005 Bibles.org.uk … Permission for personal use only". Uso personal ≠ permiso para redistribuir dentro de una app. Además, la RVR1960 tiene derechos de autor de las Sociedades Bíblicas Unidas (la propia app ya lo indicaba en Ajustes).
2. **Fidelidad técnica.** En el PDF los números de versículo van en el margen, en la línea donde empieza el versículo, y muchos versículos empiezan a mitad de línea (p. ej. Gn 1:3: "…sobre la faz de las aguas. Y dĳo Dios: Sea 3 / la luz"). Separar los versículos exige adivinar dónde corta cada uno, lo que contradice la regla de no reconstruir ni alterar versículos. También hay guiones de fin de línea, la ligadura "ĳ" (U+0133) en lugar de "ij" y números de capítulo como letra capital.
3. Por eso el importador **rechaza .pdf con una explicación** en vez de intentar una extracción poco fiable.

## Cómo cargar RVR1960 (o cualquier traducción) con una fuente autorizada
Ajustes → Biblia en español → Importar. Formatos: `.json`, `.xml` (Zefania/OSIS), `.sqlite/.db/.mybible`.
Flujo: **leer → validar → revisar el informe → confirmar → escribir**.

- Validación: 66 libros, capítulos, saltos de versículos, duplicados (idénticos = aviso; con texto distinto = error), caracteres de reemplazo/control, ligaduras, guiones de corte, números pegados al texto, restos de marcado, comparación de versificación con la RV1909 incluida (solo aviso).
- El texto **nunca se modifica**; solo se informa.
- Escritura atómica en una sola transacción (WAL, conexión propia): si falla o cancelas, la versión anterior queda intacta. Se verifican cantidad de versículos e índice FTS antes de confirmar.
- Reimportar el mismo contenido se detecta por hash SHA-256 y no reescribe nada. Contenido distinto con las mismas siglas pide reemplazo.
- Las siglas `RV1909` están reservadas.

## Validar fuera de la app
`tools/validate_bible_json.py archivo.json` (Python 3, sin dependencias; sirve en Termux) aplica las mismas reglas.
