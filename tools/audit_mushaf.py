#!/usr/bin/env python3
"""
Automated 604-page Mushaf Audit & Repair Script for Jood Flutter App.
Usage:
  python tools/audit_mushaf.py          # Audit only
  python tools/audit_mushaf.py --fix    # Repair page mismatches, sort strictly, sanitize U+06DF, then audit
"""
import argparse
import json
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ML_PATH = ROOT / "assets" / "data" / "mushaf_lines.json"
DB_PATH = ROOT / "assets" / "data" / "quran.db"


def tok_sort_key(tok):
    s, a = tok[0].split(":")
    wi = int(tok[1])
    return (int(s), int(a), 999999 if wi < 0 else wi)


def load_db_pages():
    conn = sqlite3.connect(str(DB_PATH))
    try:
        return {
            f"{s}:{a}": pg
            for s, a, pg in conn.execute(
                "SELECT surah_number, number_in_surah, page FROM ayahs"
            )
        }
    finally:
        conn.close()


def repair(ml, db_pages):
    fixed = {}
    moved_tokens = 0
    sanitized_06df = 0
    for pg_str, lines in ml.items():
        pg = int(pg_str)
        for ln_str, toks in lines.items():
            ln = int(ln_str)
            for tok in toks:
                ak = tok[0]
                text = tok[2]
                if "\u06df" in text:
                    sanitized_06df += text.count("\u06df")
                    text = text.replace("\u06df", "\u06e0")
                target_pg = db_pages.get(ak, pg)
                if target_pg != pg:
                    moved_tokens += 1
                fixed.setdefault(target_pg, {}).setdefault(ln, []).append(
                    [ak, int(tok[1]), text]
                )

    out = {}
    for pg in range(1, 605):
        p = fixed.get(pg, {})
        out[str(pg)] = {}
        for ln in sorted(p.keys()):
            p[ln].sort(key=tok_sort_key)
            out[str(pg)][str(ln)] = p[ln]
    return out, moved_tokens, sanitized_06df


def audit(ml, db_pages):
    missing_pages = []
    line_range_issues = []
    out_of_order = []
    non_contiguous_line_jumps = []
    page_db_mismatches = []
    empty_line_entries = []
    broken_06df = 0
    total_tokens = 0
    total_ayah_markers = 0
    max_words_in_line = (0, 0, 0)  # (count, page, line)

    prev_global = None
    for pg in range(1, 605):
        p = ml.get(str(pg))
        if not p:
            missing_pages.append(pg)
            continue
        prev_in_page = None
        for ln_str in sorted(p.keys(), key=lambda x: int(x)):
            ln = int(ln_str)
            if ln < 1 or ln > 15:
                line_range_issues.append((pg, ln))
            toks = p[ln_str]
            if not toks:
                empty_line_entries.append((pg, ln))
                continue
            if len(toks) > max_words_in_line[0]:
                max_words_in_line = (len(toks), pg, ln)
            line_ayahs = []
            for tok in toks:
                total_tokens += 1
                ak = tok[0]
                if int(tok[1]) < 0:
                    total_ayah_markers += 1
                if "\u06df" in tok[2]:
                    broken_06df += tok[2].count("\u06df")
                exp_pg = db_pages.get(ak)
                if exp_pg is not None and exp_pg != pg:
                    page_db_mismatches.append((pg, exp_pg, ak))
                k = tok_sort_key(tok)
                if prev_in_page is not None and k <= prev_in_page:
                    out_of_order.append((pg, ln, k, prev_in_page))
                if prev_global is not None and k <= prev_global:
                    out_of_order.append((pg, ln, k, prev_global))
                prev_in_page = k
                prev_global = k
                sa = (k[0], k[1])
                if not line_ayahs or line_ayahs[-1] != sa:
                    line_ayahs.append(sa)
            for i in range(1, len(line_ayahs)):
                s0, a0 = line_ayahs[i - 1]
                s1, a1 = line_ayahs[i]
                if s0 == s1 and a1 != a0 + 1:
                    non_contiguous_line_jumps.append((pg, ln, f"{s0}:{a0}->{s1}:{a1}"))

    print("=== JOOD MUSHAF 604-PAGE AUDIT REPORT ===")
    print(f"Pages checked:               {604 - len(missing_pages)} / 604")
    print(f"Total tokens:                {total_tokens}")
    print(f"Total ayah end markers:      {total_ayah_markers} (expected 6236)")
    print(f"Max tokens in a single line: {max_words_in_line[0]} (Page {max_words_in_line[1]}, Line {max_words_in_line[2]})")
    print(f"Missing pages:               {len(missing_pages)}")
    print(f"Out-of-range line numbers:   {len(line_range_issues)}")
    print(f"Empty line entries:          {len(empty_line_entries)}")
    print(f"Page vs quran.db mismatches: {len(page_db_mismatches)}")
    print(f"Out-of-order tokens:         {len(out_of_order)}")
    print(f"Non-contiguous line jumps:   {len(non_contiguous_line_jumps)}")
    print(f"Broken U+06DF glyphs found:  {broken_06df}")

    ok = (
        not missing_pages
        and not line_range_issues
        and not empty_line_entries
        and not page_db_mismatches
        and not out_of_order
        and not non_contiguous_line_jumps
        and broken_06df == 0
        and total_ayah_markers == 6236
    )
    print(f"STATUS:                      {'PASS' if ok else 'FAIL'}")
    return 0 if ok else 1


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fix", action="store_true")
    args = parser.parse_args()

    db_pages = load_db_pages()
    with open(ML_PATH, encoding="utf-8") as f:
        ml = json.load(f)

    if args.fix:
        ml, moved, sanitized = repair(ml, db_pages)
        with open(ML_PATH, "w", encoding="utf-8") as f:
            json.dump(ml, f, ensure_ascii=False, separators=(",", ":"))
        print(f"Repaired mushaf_lines.json: moved {moved} tokens, sanitized {sanitized} U+06DF marks.")

    sys.exit(audit(ml, db_pages))


if __name__ == "__main__":
    main()