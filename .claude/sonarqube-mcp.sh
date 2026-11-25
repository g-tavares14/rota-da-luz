#!/bin/sh
# Sobe o SonarQube MCP Server oficial (sonarsource/sonarqube-mcp) para o
# Claude Code, ligado ao projeto g-tavares14_rota-da-luz no SonarQube Cloud.
# É chamado pelo .mcp.json da raiz; precisa do Docker rodando.
#
# O token de usuário (sonarcloud.io → My Account → Security) fica no Chaveiro
# do macOS, nunca no repositório. Para guardar ou trocar:
#   security add-generic-password -U -a "$USER" -s sonarqube-mcp-token -w
# Também dá para passar pela variável de ambiente SONARQUBE_TOKEN.
set -eu

raiz="$(cd "$(dirname "$0")/.." && pwd)"

token="${SONARQUBE_TOKEN:-}"
if [ -z "$token" ] && command -v security >/dev/null 2>&1; then
  token="$(security find-generic-password -s sonarqube-mcp-token -w 2>/dev/null || true)"
fi
if [ -z "$token" ]; then
  echo "SonarQube MCP: token não encontrado. Guarde com:" >&2
  echo "  security add-generic-password -U -a \"\$USER\" -s sonarqube-mcp-token -w" >&2
  exit 1
fi
export SONARQUBE_TOKEN="$token"

# analysis: analisa arquivos com as regras do projeto (Go, TS/JS, Kotlin, XML...)
# issues, quality-gates, rules, security-hotspots: consulta o que a nuvem achou
# O projeto é montado só para leitura, para o servidor ler os arquivos pelo
# caminho sem o conteúdo passar pela conversa.
exec docker run --init -i --rm \
  -e SONARQUBE_TOKEN \
  -e SONARQUBE_ORG=g-tavares14 \
  -e SONARQUBE_PROJECT_KEY=g-tavares14_rota-da-luz \
  -e SONARQUBE_TOOLSETS=analysis,issues,quality-gates,rules,security-hotspots \
  -e SONARQUBE_FORCE_LOCAL_ANALYSIS=true \
  -v "$raiz:/app/mcp-workspace:ro" \
  sonarsource/sonarqube-mcp:1.33.0.5260
