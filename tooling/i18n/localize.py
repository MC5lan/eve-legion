#!/usr/bin/env python3
"""Extract CJK UI string literals and rewrite them as tr()/trf() calls.

Usage:
  localize.py extract <dir> <out.json>
  localize.py rewrite <dir> <out.json>

The rewrite keeps Chinese source strings as keys. Static literals become
`tr('...')`; literals with interpolation become
`trf('...{0}...', [expr0, ...])`, preserving runtime values.
Adjacent string literal concatenations are merged so wrapped calls stay valid.
Comments are never modified.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

CJK = re.compile(r'[\u3400-\u9fff]')
IDENT_START = re.compile(r'[A-Za-z_$]')
IDENT_RE = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')


class Literal:
    __slots__ = ("start", "end", "segments", "raw", "quote")

    def __init__(self, start, end, segments, raw, quote):
        self.start = start
        self.end = end
        self.segments = segments  # list of ('text', str) or ('expr', src)
        self.raw = raw
        self.quote = quote


def _decode_escape(src: str, i: int) -> tuple[str, int]:
    """Decode a Dart escape sequence at src[i] == '\\'. Returns (text, next_i)."""
    n = len(src)
    j = i + 1
    if j >= n:
        return "\\", j
    c = src[j]
    simple = {
        "n": "\n", "r": "\r", "t": "\t", "b": "\b", "f": "\f", "v": "\v",
        "\\": "\\", "'": "'", '"': '"', "$": "$",
    }
    if c in simple:
        return simple[c], j + 1
    if c == "x" and j + 2 < n:
        try:
            return chr(int(src[j + 1 : j + 3], 16)), j + 3
        except ValueError:
            return c, j + 1
    if c == "u":
        if j + 1 < n and src[j + 1] == "{":
            k = src.find("}", j + 2)
            if k != -1:
                try:
                    return chr(int(src[j + 2 : k], 16)), k + 1
                except ValueError:
                    return c, j + 1
        elif j + 4 < n:
            try:
                return chr(int(src[j + 1 : j + 5], 16)), j + 5
            except ValueError:
                return c, j + 1
    return c, j + 1


def _scan_balanced_expr(src: str, i: int) -> tuple[str, int]:
    """Scan a ${ ... } expression starting at src[i] == '{'. Returns (inner, after_close)."""
    n = len(src)
    depth = 0
    j = i
    out_start = i + 1
    while j < n:
        c = src[j]
        if c == "{":
            depth += 1
            j += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return src[out_start:j], j + 1
            j += 1
        elif c in "'\"":
            # skip nested string literal (including raw prefix)
            raw = j > 0 and src[j - 1] in "rR" and (j - 2 < 0 or not (src[j - 2].isalnum() or src[j - 2] in "_$"))
            quote = c
            triple = src.startswith(quote * 3, j)
            delim = quote * 3 if triple else quote
            j += len(delim)
            while j < n:
                if src.startswith(delim, j):
                    j += len(delim)
                    break
                if not raw and src[j] == "\\":
                    j += 2
                    continue
                j += 1
        elif c == "/" and j + 1 < n and src[j + 1] == "/":
            nl = src.find("\n", j)
            j = n if nl == -1 else nl + 1
        elif c == "/" and j + 1 < n and src[j + 1] == "*":
            end = src.find("*/", j + 2)
            j = n if end == -1 else end + 2
        else:
            j += 1
    raise ValueError("unterminated interpolation expression")


def parse_literal(src: str, i: int) -> Literal:
    n = len(src)
    raw = False
    if src[i] in "rR" and i + 1 < n and src[i + 1] in "'\"" and (
        i == 0 or not (src[i - 1].isalnum() or src[i - 1] in "_$")
    ):
        raw = True
        i += 1
    quote = src[i]
    triple = src.startswith(quote * 3, i)
    delim = quote * 3 if triple else quote
    j = i + len(delim)
    segments: list[tuple[str, str]] = []
    buf: list[str] = []

    def flush():
        if buf:
            segments.append(("text", "".join(buf)))
            buf.clear()

    while j < n:
        if src.startswith(delim, j):
            flush()
            return Literal(i - (1 if raw else 0), j + len(delim), segments, raw, quote)
        c = src[j]
        if not raw and c == "\\":
            text, j2 = _decode_escape(src, j)
            buf.append(text)
            j = j2
            continue
        if not raw and c == "$":
            if j + 1 < n and src[j + 1] == "{":
                flush()
                inner, j2 = _scan_balanced_expr(src, j + 1)
                segments.append(("expr", inner))
                j = j2
                continue
            m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[j + 1 :])
            if m:
                flush()
                segments.append(("expr", m.group(0)))
                j += 1 + len(m.group(0))
                continue
        buf.append(c)
        j += 1
    raise ValueError(f"unterminated string literal at {i}")


def _encode_template(text: str) -> str:
    out = (
        text.replace("\\", "\\\\")
        .replace("'", "\\'")
        .replace("$", "\\$")
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
    )
    return "'" + out + "'"


def transform_code(src: str, collected: list[str] | None = None) -> str:
    out: list[str] = []
    n = len(src)
    i = 0
    while i < n:
        c = src[i]
        # comments
        if c == "/" and i + 1 < n and src[i + 1] == "/":
            nl = src.find("\n", i)
            end = n if nl == -1 else nl + 1
            out.append(src[i:end])
            i = end
            continue
        if c == "/" and i + 1 < n and src[i + 1] == "*":
            end = src.find("*/", i + 2)
            end = n if end == -1 else end + 2
            out.append(src[i:end])
            i = end
            continue
        # string literal (plain or raw)
        if c in "'\"" or (
            c in "rR"
            and i + 1 < n
            and src[i + 1] in "'\""
            and (i == 0 or not (src[i - 1].isalnum() or src[i - 1] in "_$"))
        ):
            parts: list[Literal] = [parse_literal(src, i)]
            end = parts[-1].end
            # merge adjacent string literal expressions
            while True:
                m = re.match(r"(?:\s|//[^\n]*\n|/\*.*?\*/)+", src[end:], re.S)
                nxt = end + (m.end() if m else 0)
                if nxt < n and (
                    src[nxt] in "'\""
                    or (
                        src[nxt] in "rR"
                        and nxt + 1 < n
                        and src[nxt + 1] in "'\""
                        and (nxt == 0 or not (src[nxt - 1].isalnum() or src[nxt - 1] in "_$"))
                    )
                ):
                    lit = parse_literal(src, nxt)
                    parts.append(lit)
                    end = lit.end
                else:
                    break

            original = src[i:end]
            changed = False
            all_segments: list[tuple[str, str]] = []
            for part in parts:
                for kind, val in part.segments:
                    if kind == "text":
                        all_segments.append((kind, val))
                    else:
                        transformed_expr = transform_code(val, collected)
                        if transformed_expr != val:
                            changed = True
                        all_segments.append((kind, transformed_expr))

            has_cjk = any(kind == "text" and CJK.search(val) for kind, val in all_segments)
            if not has_cjk and not changed:
                out.append(original)
                i = end
                continue

            # Build template + args
            template_parts: list[str] = []
            args: list[str] = []
            for kind, val in all_segments:
                if kind == "text":
                    template_parts.append(val)
                else:
                    template_parts.append("{" + str(len(args)) + "}")
                    args.append(val)
            template = "".join(template_parts)

            if not has_cjk and changed:
                # Only nested expressions changed: keep a normal concatenated literal with transformed exprs.
                rebuilt = _rebuilt_literal(all_segments)
                out.append(rebuilt)
                i = end
                continue

            if not args:
                out.append(f"tr({_encode_template(template)})")
            else:
                out.append(f"trf({_encode_template(template)}, [{', '.join(args)}])")
            if collected is not None and template not in collected:
                collected.append(template)
            i = end
            continue
        out.append(c)
        i += 1
    return "".join(out)


def _rebuilt_literal(segments: list[tuple[str, str]]) -> str:
    text = ""
    args: list[str] = []
    for kind, val in segments:
        if kind == "text":
            text += val
        else:
            text += "${" + val + "}"
    return _encode_template_raw_interp(segments)


def _encode_text_piece(text: str) -> str:
    return (
        text.replace("\\", "\\\\")
        .replace("'", "\\'")
        .replace("$", "\\$")
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
    )


def _encode_template_raw_interp(segments: list[tuple[str, str]]) -> str:
    pieces = []
    for kind, val in segments:
        if kind == "text":
            pieces.append(_encode_text_piece(val))
        else:
            pieces.append("${" + val + "}")
    return "'" + "".join(pieces) + "'"


def collect_strings(root: Path) -> list[str]:
    found: list[str] = []
    for path in sorted(root.rglob("*.dart")):
        transform_code(path.read_text(), found)
    return found


def main() -> None:
    if len(sys.argv) != 4 or sys.argv[1] not in {"extract", "rewrite"}:
        print(__doc__)
        raise SystemExit(2)
    mode, root_arg, out_arg = sys.argv[1], sys.argv[2], sys.argv[3]
    root = Path(root_arg)
    found = collect_strings(root)
    if mode == "extract":
        Path(out_arg).write_text(json.dumps(found, ensure_ascii=False, indent=1))
        print(f"unique templates: {len(found)}")
        return
    changed = 0
    for path in sorted(root.rglob("*.dart")):
        original = path.read_text()
        updated = transform_code(original)
        if updated != original:
            path.write_text(updated)
            changed += 1
    Path(out_arg).write_text(json.dumps(found, ensure_ascii=False, indent=1))
    print(f"files changed: {changed}; unique templates: {len(found)}")


if __name__ == "__main__":
    main()
