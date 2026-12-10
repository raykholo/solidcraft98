#!/usr/bin/env python3
"""Check shipped English lists for a serial comma (heuristic, not a grammar parser).

Only literals are checked in source files. Allow entries are reserved for verbatim
third-party quotations, licences, and URLs: path: exact candidate text. A reviewed false
positive (a two-item phrase or a clause, not a list) is path<TAB>fragment<TAB>reason, matched
as a substring of the candidate.
"""
import html
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {'.git', '.lane', 'target', 'build', 'out', 'dist-out', 'node_modules', 'vendor'}
PAT = re.compile(r"\b[\w'-]+, [\w' -]{1,40}? (?:and|or) [\w'-]+")
# Clause transitions are not list items: 'x, then y and z'.
CLAUSE = re.compile(r", (?:then|but|because|if|when|where|while|which|who|so|with|without|every|closed|including|using|allowing|making|keeping|each|both|and|or|not|for|built|rebuilt|click)\b")
DOUBLE = re.compile(r'"(?:\\.|""|[^"\\])*"')
SINGLE = re.compile(r"'(?:''|[^'])*'")
RUST = re.compile(r'r(?P<hash>\#{0,20})"[\s\S]*?"(?P=hash)|"(?:\\.|[^"\\])*"|//[^\n]*|/\*[\s\S]*?\*/')


def selected(p):
    s = p.as_posix()
    return (p.suffix == '.md' and not (s.startswith('docs/SPEC-'))
            or s.startswith('src/') and p.suffix in {'.bas', '.frm'}
            or s.startswith('delphi/') and p.suffix in {'.pas', '.lfm'}
            or s.startswith('freebasic/') and p.suffix in {'.bas', '.bi'}
            or s.startswith('rust/') and p.suffix == '.rs'
            or p.parent == Path('dist') and p.suffix == '.TXT'
            or s == 'rust/terminal-readme.txt'
            or p.parent == Path('site') and p.suffix == '.html'
            or s in {'site/install.sh', 'site/install.ps1'})


def candidates(p, text):
    if p.suffix == '.rs':
        for m in RUST.finditer(text):
            if not m.group().startswith(('/',)):
                yield text.count('\n', 0, m.start()) + 1, m.group()
        return
    if p.suffix in {'.md', '.TXT', '.txt'}:
        # Join wrapped prose, retaining the start line for diagnostics.
        for m in re.finditer(r"[^\n]+(?:\n(?!\s*\n)[^\n]+)*", text):
            yield text.count('\n', 0, m.start()) + 1, ' '.join(m.group().split())
        return
    for number, line in enumerate(text.splitlines(), 1):
        if p.suffix in {'.bas', '.bi', '.frm'}:
            # Apostrophe comments may contain quoted examples; stop outside literals.
            for m in re.finditer(r'"(?:""|[^"])*"|\x27.*$', line):
                if m.group().startswith('"'):
                    yield number, m.group()
        elif p.suffix in {'.pas', '.lfm'}:
            # Remove Pascal comments before extracting literals (see scan below).
            for m in SINGLE.finditer(line):
                yield number, m.group()
        elif p.suffix in {'.sh', '.ps1'}:
            if re.search(r'\b(?:echo|printf|Write-Host|Write-Output)\b', line, re.I):
                yield number, line
        else:
            yield number, html.unescape(re.sub(r'<[^>]*>', ' ', line)) if p.suffix == '.html' else line


def missing(text):
    return [m for m in PAT.finditer(text)
            if not CLAUSE.search(m.group())
            # Open-ended examples and coordinated predicates are not three nouns.
            and not re.search(r" (?:and|or) so$", m.group())
            # Adjectival alternatives describe a single preceding noun.
            and not re.search(r", (?:wireframe or shaded|new or join)\b", m.group())
            # A preceding predicate or repeated adverb closes a clause, not an item.
            and not re.search(r"(?:sent|fits|byte), ", m.group())
            and not re.search(r", (?:the .*? allows|a .*? with)\b", m.group())
            and not re.search(r", (?:\w+ )*(?:reconnects|advances|turns|compacts|maps|includes|accepts|edits)\b", m.group())]


def main():
    allow_path = ROOT / 'tools/oxford-allow.txt'
    lines = [s for s in allow_path.read_text().splitlines() if s and not s.startswith('#')]
    allow = {s for s in lines if '\t' not in s}
    reviewed = [s.split('\t')[:2] for s in lines if '\t' in s]
    hits = 0
    for path in sorted(ROOT.rglob('*')):
        p = path.relative_to(ROOT)
        if any(part in SKIP or part.startswith('.buildq') for part in p.parts) or not path.is_file() or not selected(p):
            continue
        text = path.read_bytes().decode('cp1252' if p.parts[0] == 'src' else 'utf-8')
        if p.suffix in {'.pas', '.lfm'}:
            text = re.sub(r"'(?:''|[^'])*'|//[^\n]*|\{[\s\S]*?\}|\(\*[\s\S]*?\*\)",
                          lambda m: m.group() if m.group().startswith("'") else '\n' * m.group().count('\n'), text)
        for line, candidate in candidates(p, text):
            if missing(candidate) and f'{p.as_posix()}: {candidate}' not in allow and not any(
                    rp == p.as_posix() and frag in candidate for rp, frag in reviewed):
                print(f'{p.as_posix()}:{line}: {candidate}')
                hits += 1
    return bool(hits)


if __name__ == '__main__':
    raise SystemExit(main())
