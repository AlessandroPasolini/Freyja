#!/usr/bin/env python3
"""Comprueba los límites entre módulos de Freyja según Tools/module-access.json.

Un único target de Xcode no impide que una carpeta use tipos de otra, así que esta comprobación lo hace:
  1. cada archivo Swift de Freyja/ pertenece a un módulo declarado;
  2. cada `import` está en la lista de frameworks del módulo;
  3. cada tipo de primer nivel declarado en otro módulo solo se nombra si ese módulo está en `uses`.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
CONFIG = json.loads((REPO / 'Tools/module-access.json').read_text())['modules']
IMPORT = re.compile(r'^\s*(?:@\w+\s+)*import\s+(?:class\s+|struct\s+|enum\s+)?(\w+)', re.M)
DECLARATION = re.compile(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:nonisolated|final|public|internal|open|indirect)\s+)*'
                         r'(?:struct|enum|class|protocol|actor|typealias)\s+([A-Z]\w*)', re.M)
STRINGS_AND_COMMENTS = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*[\s\S]*?\*/')
IDENTIFIER = re.compile(r'\b[A-Z]\w*\b')


def module_of(path: Path) -> str | None:
    relative = path.relative_to(REPO).as_posix()
    matches = [name for name in CONFIG if relative.startswith(name + '/')]
    return max(matches, key=len) if matches else None


def main() -> int:
    files = sorted((REPO / 'Freyja').rglob('*.swift'))
    problems: list[str] = []
    sources: dict[Path, str] = {path: path.read_text() for path in files}
    owners: dict[str, set[str]] = {}
    for path, text in sources.items():
        module = module_of(path)
        if module is None:
            problems.append(f'{path.relative_to(REPO)}: no pertenece a ningún módulo de Tools/module-access.json')
            continue
        for name in DECLARATION.findall(text):
            owners.setdefault(name, set()).add(module)
    # Un nombre declarado en dos módulos no permite atribuir el uso: se ignora
    index = {name: next(iter(modules)) for name, modules in owners.items() if len(modules) == 1}

    for path, text in sources.items():
        module = module_of(path)
        if module is None:
            continue
        rules = CONFIG[module]
        relative = path.relative_to(REPO)
        for framework in IMPORT.findall(text):
            if framework not in rules['frameworks']:
                problems.append(f'{relative}: importa {framework}, que no está permitido en {module}')
        code = STRINGS_AND_COMMENTS.sub(' ', text)
        for name in sorted(set(IDENTIFIER.findall(code))):
            owner = index.get(name)
            if owner and owner != module and owner not in rules['uses']:
                problems.append(f'{relative}: usa {name} de {owner}, que no está en los usos de {module}')

    if problems:
        print('\n'.join(problems))
        print(f'\n{len(problems)} problema(s). Corrige el código o amplía Tools/module-access.json documentando el motivo.', file=sys.stderr)
        return 1
    print(f'Límites correctos: {len(files)} archivos en {len(CONFIG)} módulos.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
