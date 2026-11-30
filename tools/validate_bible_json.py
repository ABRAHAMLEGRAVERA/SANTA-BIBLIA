#!/usr/bin/env python3
"""
Valida un módulo bíblico antes de importarlo en SANTA-BIBLIA. Funciona sin dependencias (Python 3.8+),
también en Termux. Aplica las mismas reglas que BibleModuleValidator (Swift) y NO modifica el archivo.

Formatos de entrada (los mismos que importa la app):
  - JSON anidado: {"books":[{"id":1,"chapters":[{"chapter":1,"verses":[{"verse":1,"text":"..."}]}]}]}
  - JSON plano:   [{"book":1,"chapter":1,"verse":1,"text":"..."}]

Uso:  python3 validate_bible_json.py archivo.json [--strict]
Salida: informe en pantalla; código 0 si no hay errores bloqueantes (con --strict, también exige módulo completo).
"""
import hashlib
import json
import sys
from collections import defaultdict

# Capítulos por libro (66 libros, versificación protestante).
CHAPTERS = [50, 40, 27, 36, 34, 24, 21, 4, 31, 24, 22, 25, 29, 36, 10, 13, 10, 42, 150, 31, 12, 8, 66, 52, 5, 48,
            12, 14, 3, 9, 1, 4, 7, 3, 3, 3, 2, 14, 4, 28, 16, 24, 21, 28, 16, 16, 13, 6, 6, 4, 4, 5, 3, 6, 4, 3, 1,
            13, 5, 5, 3, 5, 1, 1, 1, 22]
assert len(CHAPTERS) == 66

LIST_CAP = 12


def load_verses(path):
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    rows = []
    if isinstance(data, dict):
        for idx, book in enumerate(data.get("books", [])):
            bid = book.get("id", book.get("book", idx + 1))
            for ch in book.get("chapters", []):
                for v in ch.get("verses", []):
                    rows.append((int(bid), int(ch["chapter"]), int(v["verse"]), v.get("text", "")))
    else:
        for r in data:
            rows.append((int(r["book"]), int(r["chapter"]), int(r["verse"]), r.get("text", "")))
    return rows


class Report:
    def __init__(self):
        self.errors = 0
        self.warnings = 0
        self.totals = defaultdict(int)
        self.listed = defaultdict(int)
        self.lines = []

    def add(self, severity, code, message):
        self.totals[code] += 1
        if severity == "error":
            self.errors += 1
        else:
            self.warnings += 1
        if self.listed[code] < LIST_CAP:
            self.lines.append((severity, code, message))
            self.listed[code] += 1
        elif self.listed[code] == LIST_CAP:
            self.lines.append((severity, code, f"… hay más casos de «{code}»; solo se muestran {LIST_CAP}."))
            self.listed[code] += 1


def inspect_text(text, label, rep):
    if not text.strip():
        rep.add("warning", "empty_text", f"Versículo vacío: {label} (puede ser marcador de versificación)")
        return
    cps = {ord(c) for c in text}
    if 0xFFFD in cps:
        rep.add("error", "replacement_char", f"Carácter de reemplazo en {label}")
    if any(c < 0x20 and c not in (0x09, 0x0A, 0x0D) or c == 0x7F for c in cps):
        rep.add("error", "control_char", f"Carácter de control en {label}")
    if 0x0132 in cps or 0x0133 in cps:
        rep.add("warning", "ligature_ij", f"Ligadura tipográfica (ĳ) en {label}")
    if 0x00AD in cps:
        rep.add("warning", "soft_hyphen", f"Guion suave en {label}")
    if text.strip().endswith("-"):
        rep.add("warning", "hyphen_end", f"Termina en guion en {label}")
    if text[:1].isdigit():
        rep.add("warning", "digit_edge", f"Empieza con número en {label}")
    lt = text.find("<")
    if lt >= 0 and ">" in text[lt:]:
        rep.add("warning", "markup_remnant", f"Restos de marcado en {label}")
    if len(text) > 2500:
        rep.add("warning", "very_long", f"Texto muy largo ({len(text)}) en {label}")


def validate(rows):
    rep = Report()
    if not rows:
        rep.add("error", "empty", "El módulo no contiene versículos.")
        return rep, ""
    h = hashlib.sha256()
    prev = None
    by_chapter = defaultdict(list)
    chapters_by_book = defaultdict(set)
    for b, c, v, t in sorted(rows, key=lambda r: (r[0], r[1], r[2])):
        label = f"libro {b} {c}:{v}"
        if not 1 <= b <= 66:
            rep.add("error", "book_range", f"Libro fuera de rango ({b})"); continue
        if c < 1 or c > CHAPTERS[b - 1]:
            rep.add("error", "chapter_range", f"Capítulo fuera de rango: {label}"); continue
        if not 1 <= v <= 999:
            rep.add("error", "verse_range", f"Versículo fuera de rango: {label}"); continue
        if prev is not None and prev[:3] == (b, c, v):
            if prev[3] == t:
                rep.add("warning", "duplicate_identical", f"Duplicado idéntico descartado: {label}")
            else:
                rep.add("error", "duplicate_conflict", f"Duplicado con texto distinto: {label}")
            continue
        prev = (b, c, v, t)
        by_chapter[(b, c)].append(v)
        chapters_by_book[b].add(c)
        h.update(f"{b * 1_000_000 + c * 1_000 + v}\t{t}\n".encode("utf-8"))
        inspect_text(t, label, rep)

    seen = {b for (b, _c) in by_chapter}
    missing_books = [b for b in range(1, 67) if b not in seen]
    if missing_books:
        rep.add("warning", "missing_book", f"Módulo parcial: faltan {len(missing_books)} libros (ids {missing_books[:8]}…)")
    for b in sorted(seen):
        miss = [c for c in range(1, CHAPTERS[b - 1] + 1) if c not in chapters_by_book[b]]
        if miss:
            rep.add("warning", "missing_chapter", f"Libro {b}: faltan capítulos {miss[:10]}")
    for (b, c), nums in sorted(by_chapter.items()):
        if len(nums) != max(nums):
            gone = sorted(set(range(1, max(nums) + 1)) - set(nums))
            rep.add("warning", "gap", f"Libro {b} cap. {c}: salto de versículos (faltan {gone[:8]})")
    rep.summary = (len(rows), len(seen))
    return rep, h.hexdigest()


def main(argv):
    if len(argv) < 2:
        print(__doc__); return 2
    strict = "--strict" in argv
    rows = load_verses(argv[1])
    rep, digest = validate(rows)
    print(f"{rep.summary[0] if hasattr(rep,'summary') else 0} versículos · "
          f"{rep.summary[1] if hasattr(rep,'summary') else 0}/66 libros · {rep.errors} errores · {rep.warnings} avisos")
    for sev, code, msg in rep.lines:
        print(f"  [{sev}:{code}] {msg}")
    print("SHA-256 del contenido:", digest or "—")
    complete = (rep.errors == 0 and rep.totals["missing_book"] == 0 and rep.totals["missing_chapter"] == 0
                and rep.totals["gap"] == 0)
    print("Estado:", "COMPLETA" if complete else ("CON ERRORES" if rep.errors else "PARCIAL / CON AVISOS"))
    if rep.errors:
        return 1
    return 0 if (complete or not strict) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
