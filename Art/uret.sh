#!/bin/bash
# Codex'e Art/src/prompts/p_<ad>.txt istemiyle Art/src/<ad>.png ürettirir (en fazla 4 paralel).
#   Art/uret.sh eat chew bowl          # köpek pozlarına mevcut köpek resimleri referans olarak eklenir
# Sonra: swiftc -O Art/prepare.swift -o "$TMPDIR/prepare" && "$TMPDIR/prepare" Art/src Resources && ./build.sh
set -uo pipefail
cd "$(dirname "$0")/src"
CODEX="${CODEX:-$(command -v codex || echo /Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex)}"
# köpeğin kimliği için referans: daha önce üretilmiş yan, oturuş ve yatış resimleri
REFS=(-i walk.png -i front.png -i lie.png)

run() {
    local name="$1" refs=()
    grep -q "^The dog:" "prompts/p_$name.txt" && refs=("${REFS[@]}")
    rm -f "$name.png"
    "$CODEX" exec --skip-git-repo-check -s workspace-write ${refs[@]+"${refs[@]}"} - < "prompts/p_$name.txt" > "log_$name.txt" 2>&1
    if [ -f "$name.png" ]; then echo "✓ $name.png"; else echo "✗ $name (log_$name.txt)"; fi
}

for name in "$@"; do
    while [ "$(jobs -rp | wc -l)" -ge 4 ]; do sleep 2; done
    run "$name" &
done
wait
