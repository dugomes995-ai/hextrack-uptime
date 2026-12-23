# hextrack-uptime

Checagem externa de disponibilidade do HexTrack.

## Por que este repo existe

O HexTrack tem um watchdog rodando dentro da própria VPS. Ele cobre o caso "a VPS está
viva mas a aplicação caiu", que foi o incidente de 04/08/2026. Ele **não** cobre a VPS
inteira morrer: nesse cenário ninguém roda o cron e o silêncio é total.

Este repo roda a checagem na infra do GitHub, de fora da Hostinger. Sobrevive à VPS sumir.

## Como funciona

A cada 5 minutos (o GitHub atrasa agendamentos, na prática pode passar de 10), sonda três
endereços públicos:

| Endereço | Esperado | O que prova |
|---|---|---|
| `api.hextrack.com.br/health` | 200 | API de pé |
| `app.hextrack.com.br/login` | 200 | tela de pé |
| `api.hextrack.com.br/r/uptime-sonda-inexistente` | 404 da aplicação | rota de link e **leitura** do banco (não prova escrita) |

Cada sonda tenta 3 vezes. O que falhar ganha uma **segunda opinião própria** por outra rede
(`r.jina.ai`), porque a borda da hospedagem às vezes bloqueia o IP do runner com o serviço
no ar. Só conta como fora o que as duas rotas não alcançam.

- **Fora em 2 execuções seguidas** → abre uma issue `uptime-down` e a execução **falha**. O
  GitHub manda e-mail pelos dois caminhos, uma vez por queda. Se outro endereço cair com o alerta aberto, comenta e falha de novo.
- **Voltou** → comenta e fecha a issue sozinho.

A regra de sondagem está em [`scripts/sondar.sh`](scripts/sondar.sh); o teste, sem rede, em
[`scripts/test-sondar.sh`](scripts/test-sondar.sh) e roda antes de cada sondagem.

### Simular uma queda

Num ramo à parte, no `env` do workflow: apontar `URL_API` para
`https://the-internet.herokuapp.com/status_codes/500`, pôr `ROTULO: uptime-teste` e
`PREFIXO: '[TESTE] '`. Rodar duas vezes (`gh workflow run uptime.yml --ref <ramo>`). O rótulo
próprio impede que o teste esconda um alerta de verdade.

## Por que é público e por que não tem segredo

Repo público tem minuto de Actions ilimitado, então a checagem não consome a cota do repo
privado do produto. E o alerta sai por issue justamente para **não precisar de credencial
nenhuma** aqui dentro. Só existem URLs que já são públicas, sem nome de cliente.

## STATUS.md

Registro de heartbeat, um por dia. Serve para duas coisas: histórico simples e manter o
agendamento vivo (o GitHub desativa workflow agendado em repo sem atividade por 60 dias).
