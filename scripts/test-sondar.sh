#!/usr/bin/env bash
# Roda sem rede: um curl falso responde conforme CENARIO.
set -uo pipefail
unset URL_API URL_APP URL_LINK
aqui="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/curl" <<'FAKE'
#!/usr/bin/env bash
saida=''; url=''
while [ $# -gt 0 ]; do
  case "$1" in
    -o) saida="$2"; shift ;;
    -w|--max-time|-H) shift ;;
    http*) url="$1" ;;
  esac
  shift
done
case "$url" in
  https://r.jina.ai/*) via=relay; alvo="${url#https://r.jina.ai/}" ;;
  *) via=direto; alvo="$url" ;;
esac
case "$alvo" in
  */health) nome=api; code=200; body='{"status":"ok"}' ;;
  */login)  nome=app; code=200; body='<title>HexTrack</title>'
            [ "$via" = relay ] && body='URL Source: https://app.hextrack.com.br/login
HEX Track' ;;
  */r/*)    nome=link; code=404; body='{"detail":"Link não encontrado"}' ;;
esac
echo " $CENARIO " | grep -q " $via:$nome:caiu " && { code=000; body=''; }
echo " $CENARIO " | grep -q " $via:$nome:erro500 " && {
  code=500; body='Internal Server Error'
  [ "$via" = relay ] && body="Warning: Target URL returned error 500
$body HEX Track {\"status\":\"ok\"}"
}
if [ "$via" = relay ]; then
  printf '%s\n' "$body"
else
  printf '%s' "$body" > "${saida:-/dev/null}"; printf '%s' "$code"
  [ "$code" = 000 ] && exit 28
fi
exit 0
FAKE
chmod +x "$tmp/curl"

falhou=0
checar() {  # nome, cenario, estado esperado
  got="$(CENARIO="$2" PATH="$tmp:$PATH" ESPERA=0 bash "$aqui/sondar.sh" "$tmp/falhas" 2>/dev/null | tail -1)"
  if [ "$got" = "estado=$3" ]; then echo "  ok   $1"; else echo "  FALHOU $1: esperado $3, obtido '$got'"; falhou=1; fi
}

checar "tudo no ar" "" ok
checar "runner bloqueado, relay alcança tudo" "direto:api:caiu direto:app:caiu direto:link:caiu" bloqueio
checar "VPS morta" "direto:api:caiu direto:app:caiu direto:link:caiu relay:api:caiu relay:app:caiu relay:link:caiu" fora
checar "só a tela caiu, API viva" "direto:app:erro500 relay:app:erro500" fora
checar "só o redirect caiu" "direto:link:erro500 relay:link:erro500" fora
checar "API 500 não vira bloqueio mesmo com marcador no corpo" "direto:api:erro500 relay:api:erro500" fora

CENARIO="direto:app:erro500 relay:app:erro500" PATH="$tmp:$PATH" ESPERA=0 bash "$aqui/sondar.sh" "$tmp/falhas" >/dev/null 2>&1
if grep -q '/login respondeu 500' "$tmp/falhas" && ! grep -q '/health' "$tmp/falhas"; then
  echo "  ok   alerta lista só o que caiu"
else
  echo "  FALHOU detalhe das falhas: $(cat "$tmp/falhas")"; falhou=1
fi
checar "relay da tela só com a URL não conta como alcançado" "direto:app:caiu relay:app:caiu" fora
exit "$falhou"
