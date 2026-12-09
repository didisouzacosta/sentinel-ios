# Changelog

Todas as mudanças relevantes do SentinelKit. O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/)
e as versões seguem o [SemVer](https://semver.org/lang/pt-BR/). Até a 1.0, uma versão menor (0.x) pode quebrar a API.

## [Unreleased]

## [0.2.1] - 2026-12-09

### Corrigido

- macOS: o app parava de processar eventos (a janela congelava, sem crash e sem uso de CPU) depois de certas ações,
  como visto no CleanerXcode 1.1.1 ao tocar em "Clean". A causa era o gancho em `-[NSApplication reportException:]`:
  bastava trocar a implementação do método, mesmo sem o gancho ser chamado. O SDK não troca mais nenhum método do
  AppKit.

### Removido

- macOS: o gancho em `-[NSApplication reportException:]` (e o `ObjCMethodHook`). `NSApplicationCrashOnExceptions`
  continua registrado como valor padrão, então o AppKit ainda derruba o app numa exceção do loop de eventos, mas esse
  crash não é mais gravado na hora: chega pelo MetricKit numa abertura seguinte, com a pilha da thread que caiu e,
  quando o diagnóstico traz `objectiveCexceptionReason`, o nome e a mensagem da exceção; sem a pilha da `NSException`,
  breadcrumbs e parâmetros personalizados. As exceções fora do loop de eventos continuam gravadas na hora pelo handler
  de `NSException`.

## [0.2.0] - 2026-12-08

### Adicionado

- macOS 13+ como plataforma (`.macOS(.v13)`):
  - ciclo de vida do AppKit: a fila é enviada quando o app deixa de ser o ativo (`willResignActive`), disparada quando
    volta (`didBecomeActive`) e enviada ao fechar (`willTerminate`), esperando até 2 s;
  - `NSApplicationCrashOnExceptions` registrado como valor padrão (`register(defaults:)`), que o app pode desligar,
    e um gancho em `-[NSApplication reportException:]` que grava como crash as exceções que o AppKit pega no loop de
    eventos;
  - o handler de `NSException` é posto de volta depois que o app abre, se o `NSApplication` o trocou pelo do AppKit;
  - MetricKit no macOS (`#if canImport(MetricKit)`);
  - fila em `Caches/<bundle id>/SentinelKit/`, para que dois apps não dividam a fila;
  - `device.model` com o identificador do Mac (`hw.model`).
- `Options.beforeSend`: recebe cada evento antes de ir para a fila (erros, mensagens, MetricKit e a `NSException` no
  momento do crash) e devolve o evento alterado ou `nil` para descartar. Para isso `Event`, `ExceptionValue`,
  `Mechanism`, `StackFrame` e `Breadcrumb` passaram a ser públicos, com inicializadores.
- `tags:` e `extras:` em `Sentinel.capture(_:tags:extras:)` e `Sentinel.capture(message:level:tags:extras:)`, só para
  aquele evento. Os padrões vazios mantêm as chamadas da 0.1.0 compilando.
- App de exemplo também no macOS 14+, com o botão "Crash: NSException in background" e um `beforeSend` que troca a
  pasta do usuário por `~`.
- `debug_meta.images` também nos erros capturados e nas exceções `NSException` (antes só nos crashes do MetricKit):
  cada binário citado pelos frames vai com UUID (`debug_id`), endereço de carga (`image_addr`), tamanho
  (`image_size`), arquitetura (`arch`) e caminho (`code_file`, relativo à pasta do app, como `MeuApp.app/MeuApp`, para
  não enviar o caminho de instalação), para que um servidor Sentinel com o dSYM daquela build possa casar os binários.

### Corrigido

- Uma exceção que chega ao SDK por dois caminhos no mesmo crash é gravada uma vez só.

## [0.1.0] - 2026-11-25

Primeira versão.

### Adicionado

- `Sentinel.start(dsn:configure:)`, com `environment`, `release`, `dist` e a política de consentimento em `Options`.
- Captura de erros (`Sentinel.capture(_:)`) e mensagens (`Sentinel.capture(message:level:)`), com stack trace
  resolvido no aparelho e contextos de app, sistema e aparelho.
- `Sentinel.flush()` para esperar o envio da fila (por exemplo, antes de encerrar uma tarefa).
- Breadcrumbs (até 50) e parâmetros personalizados enviados como tags (`Sentinel.setCustom(_:_:)`).
- Consentimento exigido por padrão (`grantConsent()` / `revokeConsent()`), salvo entre aberturas; revogar apaga a fila.
- Fila offline em disco com no máximo 10 eventos, reciclando o mais antigo, enviada ao abrir o app, quando a rede
  volta, no ciclo de vida do app (com tempo extra de segundo plano) e após cada captura; backoff de 30 s até 1 h e
  respeito ao `Retry-After`.
- Crashes por `NSException` não tratada (gravados no momento do crash e enviados na abertura seguinte) e crashes
  nativos pelo MetricKit, com `debug_meta` e deduplicação entre os dois.
- Seguro para extensões de app (widgets, Notification Service): nenhuma API indisponível em extensões.
- `PrivacyInfo.xcprivacy` com dados de diagnóstico não ligados à identidade, sem rastreamento.
- App de exemplo em `Example/` e teste opcional contra um servidor real (`swift test --filter LiveServer`).

[Unreleased]: https://github.com/didisouzacosta/sentinel-ios/compare/0.2.1...HEAD
[0.2.1]: https://github.com/didisouzacosta/sentinel-ios/compare/0.2.0...0.2.1
[0.2.0]: https://github.com/didisouzacosta/sentinel-ios/compare/0.1.0...0.2.0
[0.1.0]: https://github.com/didisouzacosta/sentinel-ios/releases/tag/0.1.0
