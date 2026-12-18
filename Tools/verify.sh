#!/usr/bin/env bash
# Verificación de Freyja. Uso: bash Tools/verify.sh [setup|boundaries|tokens|build|test|all]
set -euo pipefail
cd "$(dirname "$0")/.."

VENV="Tools/.venv"
PYTHON="python3"
[[ -x "$VENV/bin/python" ]] && PYTHON="$VENV/bin/python"

simulator_id() {
    # Primer iPhone disponible, preferiblemente uno ya arrancado; SIMULATOR_ID lo fuerza
    if [[ -n "${SIMULATOR_ID:-}" ]]; then echo "$SIMULATOR_ID"; return; fi
    xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = [d for runtime, items in json.load(sys.stdin)["devices"].items() if "iOS" in runtime for d in items]
phones = [d for d in devices if d["name"].startswith("iPhone")]
phones.sort(key=lambda d: (d["state"] != "Booted", d["name"]))
print(phones[0]["udid"] if phones else "")'
}

xcode() {
    local action="$1" id
    id="$(simulator_id)"
    [[ -n "$id" ]] || { echo "No hay simuladores de iPhone disponibles" >&2; exit 1; }
    xcodebuild -project Freyja.xcodeproj -scheme Freyja -destination "platform=iOS Simulator,id=$id" -quiet "$action"
}

case "${1:-all}" in
    setup)
        python3 -m venv "$VENV"
        "$VENV/bin/pip" install -q -r Tools/design-import/requirements.txt
        echo "Entorno de Python listo en $VENV" ;;
    boundaries) python3 Tools/check_boundaries.py ;;
    tokens)
        if [[ -f "Design/Cámara copia.pxd" && -f "Design/CámaraMenú.pxd" && -f "Design/Ajustes.pxd" && -d "Design/v2" ]]; then
            "$PYTHON" Tools/design-import/generate.py --check
        else
            echo "Falta Design/Cámara copia.pxd, Design/CámaraMenú.pxd, Design/Ajustes.pxd o la carpeta Design/v2: no se puede comprobar que los tokens estén al día" >&2
        fi ;;
    build) xcode build ;;
    test) xcode test ;;
    all)
        bash "$0" boundaries
        bash "$0" tokens
        bash "$0" test ;;
    *) echo "Uso: bash Tools/verify.sh [setup|boundaries|tokens|build|test|all]" >&2; exit 2 ;;
esac
