#!/usr/bin/env bash
# Sonda os endereços públicos. Última linha: estado=ok|bloqueio|fora.
# Uso: sondar.sh <arquivo-de-falhas>
#
# Cada endereço que falha na sonda direta ganha a PRÓPRIA segunda opinião, por outra
# rede. Confirmar só a API deixava a tela ou o redirect caírem sem alerta nenhum.
set -uo pipefail

falhas="${1:?arquivo de falhas}"
ESPERA="${ESPERA:-20}"
URL_API="${URL_API:-https://api.hextrack.com.br/health}"
URL_APP="${URL_APP:-https://app.hextrack.com.br/login}"
# Slug que não existe: o 404 com o texto da aplicação prova rota e banco, sem usar
# link de ninguém.
URL_LINK="${URL_LINK:-https://api.hextrack.com.br/r/uptime-sonda-inexistente}"

corpo="$(mktemp)"
trap 'rm -f "$corpo"' EXIT
: > "$falhas"
estado=ok

sondar() {  # url, http esperado, texto no corpo direto, texto na resposta do relay
  local url="$1" esperado="$2" marca="$3" marca_relay="${4:-$3}" got relay i
  for i in 1 2 3; do
    : > "$corpo"
    got="$(curl -s -o "$corpo" -w '%{http_code}' --max-time 15 "$url")" || true
    [ "$got" = "$esperado" ] && grep -qF "$marca" "$corpo" && return 0
    [ "$i" -lt 3 ] && sleep "$ESPERA"
  done
  echo "Sonda direta falhou: $url respondeu $got"

  # O relay devolve 200 mesmo com o alvo quebrado: vale o corpo, e o aviso de erro
  # dele. O 404 esperado do redirect também chega com aviso. x-no-cache impede que
  # uma cópia guardada faça um servidor morto parecer vivo.
  marca="$marca_relay"
  for i in 1 2; do
    relay="$(curl -s --max-time 30 -H 'x-no-cache: true' "https://r.jina.ai/$url" || true)"
    case "$relay" in
      *"Target URL returned error"*)
        [[ "$relay" == *"Target URL returned error $esperado"* && "$relay" == *"$marca"* ]] ||
          { [ "$i" -lt 2 ] && sleep "$ESPERA"; continue; } ;;
      *"$marca"*) ;;
      *) [ "$i" -lt 2 ] && sleep "$ESPERA"; continue ;;
    esac
    echo "  alcançado por outra rede: bloqueio deste runner"
    [ "$estado" = ok ] && estado=bloqueio
    return 0
  done

  echo "- $url respondeu $got (esperado $esperado)" >> "$falhas"
  estado=fora
}

sondar "$URL_API" 200 '"status":"ok"'
# O relay entrega o texto renderizado, a sonda direta o HTML: marcadores diferentes.
# O do relay tem espaço para não casar com a própria URL que ele ecoa.
sondar "$URL_APP" 200 '<title>HexTrack</title>' 'HEX Track'
sondar "$URL_LINK" 404 'Link não encontrado'

echo "estado=$estado"
