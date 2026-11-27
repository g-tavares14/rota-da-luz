#!/bin/bash
# Roda as mesmas checagens do CI só nas partes do projeto que mudaram nesta
# branch (em relação à origin/main, contando o que ainda não foi commitado).
#
# É o hook "Stop" do Claude Code (.claude/settings.json): quando o Claude
# termina uma tarefa, isto roda e, se algo falhar, o Claude recebe o erro e
# precisa corrigir antes de encerrar. Também dá para rodar à mão:
#   bash .claude/hooks/checar.sh
#
# Saída 0 = tudo certo (ou nada a checar); saída 2 = algo falhou.
set -u
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

raiz="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$raiz" || exit 0

# O Claude Code manda um JSON no stdin; à mão, não há stdin.
entrada=""
[[ -t 0 ]] || entrada="$(cat)"
segunda_tentativa=false
case "$entrada" in *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) segunda_tentativa=true ;; esac

base="$(git merge-base HEAD origin/main 2>/dev/null || git rev-parse HEAD)"
mudou="$( { git diff --name-only "$base"; git ls-files --others --exclude-standard; } | sort -u)"
[[ -z "$mudou" ]] && exit 0

# Impressão digital do estado atual, para não checar de novo o que já passou.
estado_dir="$(git rev-parse --git-dir)/checagem"
mkdir -p "$estado_dir"
digital="$( {
  git diff "$base"
  git ls-files --others --exclude-standard -z | xargs -0 shasum -a 256 2>/dev/null
} | shasum -a 256 | cut -d' ' -f1)"
[[ "$(cat "$estado_dir/ok" 2>/dev/null)" = "$digital" ]] && exit 0

# Se o Claude já foi barrado e não mudou nada desde então, deixa encerrar
# (ele deve explicar ao usuário o que ficou pendente) em vez de travar em loop.
if $segunda_tentativa && [[ "$(cat "$estado_dir/falhou" 2>/dev/null)" = "$digital" ]]; then
  exit 0
fi

falhas=""
rodar() { # rodar <rótulo> <pasta> <comando...>
  local rotulo="$1" pasta="$2"
  shift 2
  local saida
  if ! saida="$(cd "$raiz/$pasta" && "$@" 2>&1)"; then
    falhas+=$'\n'"✗ $rotulo ($pasta: $*)"$'\n'"$(printf '%s\n' "$saida" | tail -n 40)"$'\n'
    return 1
  fi
}
precisa() { # precisa <ferramenta> <como instalar>
  command -v "$1" >/dev/null 2>&1 && return 0
  falhas+=$'\n'"✗ '$1' não está instalado. Instale com: $2"$'\n'
  return 1
}

if grep -q '^api/' <<<"$mudou" && precisa go "brew install go" && precisa golangci-lint "brew install golangci-lint"; then
  rodar "Formatação Go" api sh -c 'arquivos="$(gofmt -l .)"; [ -z "$arquivos" ] || { echo "$arquivos"; exit 1; }'
  rodar "golangci-lint" api golangci-lint run ./...
  rodar "Testes da API" api go test ./...
fi

if grep -q '^painel/' <<<"$mudou" && precisa npm "brew install node"; then
  if [[ ! -d painel/node_modules ]] || [[ painel/package-lock.json -nt painel/node_modules ]]; then
    rodar "npm ci" painel npm ci --ignore-scripts --no-audit --no-fund
  fi
  rodar "Prettier" painel npm run --silent checar-formato
  rodar "Tipos" painel npm run --silent tipos
  rodar "Oxlint" painel npm run --silent lint
  rodar "Testes do painel" painel npm test --silent
fi

if grep -q '^app/' <<<"$mudou" && precisa flutter "brew install --cask flutter"; then
  rodar "flutter pub get" app flutter pub get --enforce-lockfile
  rodar "Formatação Dart" app dart format --output=none --set-exit-if-changed lib test
  rodar "flutter analyze" app flutter analyze
  rodar "Testes do app" app flutter test
fi

if grep -q '^docs/decisoes/' <<<"$mudou" && precisa python3 "brew install python"; then
  rodar "Registro de decisões" . python3 .github/scripts/checar_registro.py
fi

if [[ -n "$falhas" ]]; then
  echo "$digital" >"$estado_dir/falhou"
  {
    echo "As checagens do projeto falharam nas partes alteradas. Corrija antes de encerrar."
    echo "Se não der para corrigir agora, explique ao usuário o que ficou pendente."
    printf '%s' "$falhas"
  } >&2
  exit 2
fi

echo "$digital" >"$estado_dir/ok"
exit 0
