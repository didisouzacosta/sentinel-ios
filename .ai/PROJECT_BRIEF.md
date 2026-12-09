# SentinelKit — Brief do produto

## Identidade do produto

- Nome: SentinelKit (repositório `sentinel-ios`).
- Plataforma: biblioteca Swift Package Manager para iOS 15+ e macOS 13+ (o macOS é plataforma real desde a 0.2.0).
- Problema que resolve: enviar erros, mensagens e crashes de apps iOS e macOS para o [Sentinel Lab](https://sentinel.adrianosouzacosta.com.br) com o mínimo de código e de dependências.
- Público principal: desenvolvedores iOS e macOS (e agentes de IA) integrando um app ao Sentinel Lab.
- Proposta de valor: uma linha para iniciar e uma para capturar. Só Swift, sem Objective-C, sem dependências, tudo testado.

## Experiência principal

### Fluxos

- Fluxo de entrada: o app chama `Sentinel.start(dsn:)` uma vez, no início.
- Fluxo principal: o app chama `Sentinel.capture(error)` ou `Sentinel.capture(message:level:)`, com `tags:` e `extras:` opcionais só daquele evento. O SDK monta o evento com contexto e breadcrumbs, passa pelo `Options.beforeSend` do app (que pode alterar ou descartar), empacota num envelope e envia para `POST /api/{id}/envelope/` do Sentinel.
- Fluxos alternativos:
  - sem rede: o envelope fica em disco e é reenviado depois;
  - crash: o relato é gravado e enviado na abertura seguinte (`NSException`) ou entregue pelo MetricKit (crashes nativos e, no macOS, a `NSException` que o AppKit pega no loop de eventos).

### Estados

- **Não iniciado:** chamadas de captura são ignoradas sem travar o app.
- **Iniciado:** captura e envio normais.
- **Sem rede ou 5xx/503:** guarda em disco e tenta de novo sozinho com espera crescente (30 s até 1 h), além das tentativas na abertura, na volta da rede e no ciclo de vida.
- **429:** respeita o `Retry-After` antes de enviar outra vez.
- **400, 401 ou 413:** descarta o envelope, porque reenviar não ajudaria, e registra o código no log do sistema.
- **DSN inválido:** `start` não lança erro (a API é síncrona); o SDK fica desligado e registra o motivo no log do sistema. Decisões de consentimento continuam valendo.

## Recursos e limites

- Recursos disponíveis:
  - S1: modelo do evento, DSN, codificação do envelope e transporte;
  - S2: fachada `Sentinel` (`start`, `capture`, `addBreadcrumb`, `setCustom`, `grantConsent`, `revokeConsent` e `flush`), fila ordenada de comandos, contextos de app, sistema e aparelho, stack trace resolvido no aparelho, fila offline de 10, envio em segundo plano com backoff, retomada quando a rede volta e no ciclo de vida do app, e `PrivacyInfo.xcprivacy`.
  - S3: crashes por `NSException` (handler gravando em disco de forma síncrona, com breadcrumbs, encadeando o handler anterior) e pelo MetricKit (`MXCrashDiagnostic` com `debug_meta` e UUIDs), deduplicados dentro da janela do payload;
  - S4: tempo extra de segundo plano para o envio ao sair do app (`LifecycleObserver` + `BackgroundTime`, com `UIApplication` resolvido em tempo de execução para o SDK continuar utilizável em extensões), app de exemplo em `Example/` com testes do view model, teste opcional contra um servidor real (`LiveServer`) e versão 0.1.0.
  - Fase 2 do plano do CleanerXcode (0.2.0, 08/12/2026): macOS 13+ como plataforma real (ciclo de vida do AppKit com `willResignActive`, `didBecomeActive` e `willTerminate`; `NSApplicationCrashOnExceptions` registrado como padrão; gancho em `-[NSApplication reportException:]`, removido depois por travar o loop de eventos; handler de `NSException` reposto depois que o app abre; MetricKit; fila por bundle id; `device.model` por `hw.model`), `Options.beforeSend` com `Event` público, `tags:`/`extras:` por captura e app de exemplo também no macOS 14+;
  - Fase 7: `debug_meta.images` também nos erros capturados e nas exceções `NSException`. Para cada binário citado pelos frames (só esses, um por endereço de carga), o SDK lê do cabeçalho Mach-O em memória o UUID (`debug_id`), o tamanho do `__TEXT` (`image_size`) e a arquitetura (`arch`), e envia o endereço de carga (`image_addr`) e o caminho (`code_file`). Os crashes do MetricKit não mudaram.
- Limites conhecidos do servidor, que o SDK respeita:
  - `message` em texto simples;
  - `timestamp` em ISO-8601, porque fora de ±24h o servidor troca pela hora de chegada;
  - uma única `event` por envelope;
  - JSON dos eventos até 5 MiB;
  - só `gzip` como compressão;
  - breadcrumbs em array, no máximo 50;
  - frames acima de 100 são cortados no meio.
- O servidor ainda não simboliza frames. O SDK envia `function`, `package` e `filename` resolvidos no aparelho, além de `instruction_addr`, `image_addr` e `debug_meta`: nos erros e nas exceções, UUID, endereço de carga, tamanho e arquitetura de cada binário; nos crashes do MetricKit, UUID e endereço de carga. Isso serve para que um servidor Sentinel com o dSYM daquela build possa casar os binários.

## Privacidade (GDPR) e uso offline

Regras definidas pelo dono em 25/11/2026:

- **Consentimento por padrão:**
  - `Options.consent` começa em `.required`: o SDK não envia nada até o app chamar `Sentinel.grantConsent()`, depois de informar o usuário;
  - enquanto não houver decisão, os eventos ficam só no aparelho, dentro do limite da fila, e saem quando o consentimento chegar;
  - `Sentinel.revokeConsent()` apaga o que está guardado e para a captura;
  - a decisão fica salva e vale nas próximas aberturas;
  - apps com outra base legal (interesse legítimo) usam `.notRequired`.
- **Nada que identifique a pessoa é coletado automaticamente:**
  - o evento não tem campo de usuário;
  - nada de nome do aparelho, IP, IDFA ou IDFV;
  - o servidor também remove `user.ip_address`.
- **Dados de identificação só de propósito:** o app pode mandar o que quiser, como parâmetro personalizado (`Sentinel.setCustom("plan", "pro")`, enviado como tag). A documentação recomenda não usar e-mail ou nome.
- **Breadcrumbs e mensagens são texto do app:** o README orienta a não colocar dados pessoais neles.
- **Manifesto de privacidade da Apple:**
  - o pacote inclui `PrivacyInfo.xcprivacy` declarando dados de crash e outros diagnósticos, não ligados à identidade e sem rastreamento;
  - inclui também o motivo da única "required reason API" usada: `UserDefaults` (`CA92.1`).
- **Declarações para a Apple** (análise de 25/11/2026, a pedido do dono):
  - o SDK não precisa de permissão, chave no `Info.plist`, Background Modes, entitlements nem App Intents; no macOS, um app com App Sandbox precisa de `com.apple.security.network.client` para enviar;
  - a única "required reason API" usada é `UserDefaults` (`CA92.1`). O SDK não usa data de arquivo, espaço em disco, tempo desde o boot nem `mach_absolute_time`, e `sysctl` lê só `kern.osversion`, `hw.machine` e, no macOS, `hw.model`. No macOS o SDK também registra `NSApplicationCrashOnExceptions` com `UserDefaults.register(defaults:)` (domínio de registro, não gravado em disco), coberto pelo mesmo `CA92.1`;
  - o app declara na ficha da App Store "Crash Data" e "Other Diagnostic Data" (não ligados), ou ligados se usar `setCustom` com identificador;
  - em desenvolvimento com DSN `http://`: `NSAllowsLocalNetworking`, e `NSLocalNetworkUsageDescription` em aparelho físico;
  - regra: qualquer API nova do SDK que esteja na lista da Apple precisa entrar no `PrivacyInfo.xcprivacy` na mesma mudança.
- **Offline:**
  - a fila em disco guarda no máximo **10 envelopes**; ao passar disso, recicla o mais antigo;
  - é enviada ao abrir o app, quando a rede volta (`NWPathMonitor`), depois de cada captura e no ciclo de vida (no macOS, ao deixar de ser o app ativo e ao fechar, esperando até 2 s);
  - cada envelope aceito pelo servidor é apagado.

## Dados e persistência

- Modelos: `Event`, `ExceptionValue`, `Mechanism`, `StackFrame`, `Breadcrumb` (públicos desde a 0.2.0, para o `beforeSend`; contextos, `debug_meta`, id e SDK continuam internos), `Contexts`, `DebugImage`, `SDKInfo`, `Envelope`. Não há modelo de usuário, de propósito.
- Fonte primária dos dados: o próprio app, no momento da captura.
- Armazenamento local (S2): um arquivo por envelope em `Caches/SentinelKit/` no iOS e em `Caches/<bundle id>/SentinelKit/` no macOS (no máximo 10, reciclando o mais antigo), apagado depois de aceito pelo servidor. A decisão de consentimento fica em `UserDefaults`, porque não é segredo.
- Serviços externos: somente o endpoint de ingestão do Sentinel definido pelo DSN.
- O DSN é a chave **pública** do projeto: pode ficar no código ou no Info.plist. Tokens `wst_` nunca entram no app.

## Validação

- Validações concluídas (S1, 25/11/2026):
  - `swift test` com 33 testes, incluindo os de `URLSession` real via `URLProtocol` de stub;
  - `xcodebuild test` no simulador iPhone 17 com iOS 27.2: TEST SUCCEEDED;
  - `scripts/lint-swift.sh` sem nenhuma violação, e `swift build` sem avisos;
  - a fixture `handled-error.envelope` foi aceita pelo Sentinel local (`wrangler dev`): 200, issue "PaymentError: Card declined" com culprit `CheckoutViewModel.swift in CheckoutViewModel.pay() at line 42`.
- Validações concluídas (S2, 25/11/2026):
  - `swift test` e `xcodebuild test` (iPhone 17, iOS 27.2) com 75 testes em 15 suítes, incluindo os de concorrência (revogar durante um envio, flush que não trava a fila, consentimento antes do `start`);
  - lint sem nenhuma violação, e build sem avisos no Mac e no simulador;
  - `plutil -lint` do `PrivacyInfo.xcprivacy` sem erros.
- Validações concluídas (S3, 25/11/2026):
  - `swift test` e `xcodebuild test` (iPhone 17, iOS 27.2) com 100 testes em 18 suítes, todos com relógio fixo onde há comparação de datas;
  - testes do escritor de crash (gravação síncrona, limite de 10, consentimento revogado, marcador com hora e expiração) e do handler (grava e chama o handler anterior);
  - testes do motor com MetricKit: consentimento revogado, consentimento ainda não decidido, deduplicação em um payload posterior;
  - testes do parser do MetricKit com payloads de exemplo montados a partir da estrutura documentada pela Apple (falha de segmentação, trap do Swift, exceção Objective-C e abort duplicado).
- Validações concluídas (S4, 25/11/2026), no simulador iPhone 17 (iOS 27.2) contra o `wrangler dev` local:
  - app de exemplo iniciando pelo DSN salvo no `init()`;
  - consentimento: com `.required` e nada decidido, erro e mensagem ficaram na fila em disco (2 envelopes) e nada chegou ao servidor; ao conceder, os dois chegaram e a fila esvaziou;
  - o erro chegou com a tag `plan=pro`, o breadcrumb, contextos de app, sistema e aparelho, 51 frames com o do app marcado como `in_app`, culprit `PlaygroundViewModel.captureError()` e sem campo de usuário;
  - `NSException` real: o handler gravou o envelope e o marcador antes de o app cair; na abertura seguinte a issue `NSRangeException` chegou como `fatal`, `mechanism` `NSException` não tratado, com breadcrumb, tag, release e environment;
  - revogar apagou a fila e o marcador, a captura seguinte não foi gravada nem enviada, e a decisão ficou salva em `UserDefaults`;
  - ao ir para a tela inicial, o log do UIKit mostrou a tarefa `SentinelKit.flush` criada e encerrada ~150 ms depois, com o envio concluído;
  - o SDK inteiro compila com `-application-extension` (seguro para widgets e extensões);
  - testes novos: `BackgroundTime` (fim único, expiração, sem tempo concedido) e `LifecycleObserver` (tempo pedido antes do envio e liberado só depois, pedidos sobrepostos, volta ao primeiro plano); 5 testes do view model do app de exemplo;
  - `swift test --filter LiveServer` com `URLSession` real: evento aceito e encontrado pela `/api/0`;
  - no sentinel-lab, `sentinelkit-contract.test.ts` ingere a fixture do contrato e confere título, nível, plataforma e culprit.
- Validações concluídas (Fase 7, 27/11/2026):
  - `swift test` com 129 testes em 22 suítes (a suíte `LiveServer` foi pulada, sem `SENTINEL_DSN`), e `xcodebuild test` do pacote no simulador iPhone 17 (iOS 27.2) com os mesmos 129 testes: TEST SUCCEEDED;
  - testes novos: formato do UUID e tamanhos errados; cabeçalhos sintéticos (com e sem `__TEXT`, sem `LC_UUID`, `ncmds` exagerado, seis formas malformadas que devolvem nil sem travar); arquiteturas; cabeçalho real de uma imagem carregada conferido com `getsegmentdata` e a lista do dyld; imagens de uma stack real (uma por endereço, na ordem dos frames); `code_file` relativo ao container; `debug_meta` num erro capturado (modelo, JSON e corpo enviado) e no envelope gravado pelo `CrashWriter`; chaves `image_size`/`arch` omitidas quando desconhecidas; nenhum `debug_meta` em mensagens ou sem frames. Os testes do parser do MetricKit passaram sem mudança;
  - app de exemplo: 5 testes do view model (`xcodebuild test`), TEST SUCCEEDED;
  - `scripts/lint-swift.sh` sem violações, `swift build` sem avisos e `swiftc -typecheck -application-extension` sem erros;
  - no simulador iPhone 17 (iOS 27.2), app de exemplo em Debug com dSYM, consentimento não decidido (nada enviado): o erro capturado ficou na fila com 9 imagens, entre elas `SentinelExample.app/SentinelExample` com `debug_id` `c96f925a-a426-3d92-828d-b8ae77a24190`, igual ao `dwarfdump --uuid` do dSYM e do binário (arm64), `image_size` 720896 e `arch` `arm64`; o frame `PlaygroundViewModel.captureError()` é `in_app`, tem o `image_addr` dessa imagem e o `instruction_addr` dentro de `[image_addr, image_addr + image_size)`; nenhum `code_file` com o container do app ou `/Users/`;
  - `NSException` real no mesmo simulador: o envelope `NSRangeException` (`fatal`) gravado pelo handler trouxe 10 imagens, com a do app idêntica e o frame `PlaygroundViewModel.crashWithException()` dentro do intervalo;
  - envio real à produção (projeto `symbolication-test`), feito pelo principal com a mesma build Debug com dSYM no simulador iPhone 17: app reinstalado e aberto com o DSN do projeto, "Capture error", depois "Grant consent", e a fila esvaziou. Evento `0b2f2a7197644ee7ade56a2479296836`. O `check_debug_files` do MCP do Sentinel listou 9 imagens: `c96f925a-a426-3d92-828d-b8ae77a24190` (`SentinelExample.app/SentinelExample`, arm64) com `needed: true` e as 8 do sistema com `needed: false`; as 9 aparecem como ausentes porque nenhum dSYM foi enviado.
- Validações concluídas (Fase 2, macOS, 08/12/2026, macOS 27.0.1, Mac16,10, Xcode 27.2):
  - `swift test` no Mac com 159 testes em 26 suítes (a `LiveServer` pulada, sem `SENTINEL_DSN`) e `xcodebuild test` do pacote no simulador iPhone 17 (iOS 27.2) com 152 testes em 25 suítes (as de AppKit só existem no Mac): TEST SUCCEEDED;
  - testes novos: API pública do evento sem `@testable`, `tags`/`extras` com limites, `beforeSend` alterando e descartando erros, mensagens, MetricKit e o crash gravado (descartado, o marcador fica), handler instalado uma vez e reposto só sobre o do AppKit, gravação sem encadear, um crash por processo, `NSApplicationCrashOnExceptions` registrado e desligável, gancho rodando antes do método original, `willTerminate` esperando o envio e respeitando o prazo, fila por bundle id e `hw.model`;
  - app de exemplo: 7 testes (view model e `HomePathScrubber`) no Mac e no simulador iPhone 17, sem avisos;
  - `swiftc -typecheck -application-extension` sem erros para iOS 15 (simulador) e macOS 13;
  - (comportamento anterior à remoção do gancho, 09/12/2026) Mac de verdade, app de exemplo (Debug) com DSN inalcançável e consentimento não decidido: "Capture message" gravou `tags` `screen=playground` e `extra` `home_folder` como `~` (o `beforeSend` do exemplo trocou a pasta do usuário); "Crash: NSException in background" e "Crash: NSException" (clique real, pelo loop de eventos do AppKit e o gancho) gravaram cada um **um** envelope `NSRangeException`, `fatal`, `mechanism` `NSException` não tratado, com o frame do botão `in_app`, `os` macOS 27.0.1, `device.model` `Mac16,10` e nenhum caminho com a pasta do usuário. A primeira rodada, antes da correção, gravou dois envelopes para um crash em segundo plano (o handler do AppKit reporta a exceção de novo por `reportException:`);
  - no sentinel-lab, `sentinelkit-contract.test.ts` passou (1 teste) com a fixture idêntica à do SDK; a fixture continua no formato da 0.1.0 e o servidor guarda `extra` como veio (`Record<string, unknown>`, sem limite próprio).
- Validações concluídas (correção pós-0.2.0, remoção do gancho, 09/12/2026, macOS 27, Xcode 27, Swift 6.4.2):
  - teste novo: `AppKitExceptions.install()` registra `NSApplicationCrashOnExceptions` e deixa a implementação de `-[NSApplication reportException:]` igual e dentro do AppKit (falhou antes da remoção: a IMP passou a apontar para fora do AppKit);
  - `swift test` com 156 testes em 26 suítes (a `LiveServer` pulada) e `xcodebuild test` do pacote no simulador iPhone 17 (iOS 27.2) com 152 testes em 25 suítes: TEST SUCCEEDED; app de exemplo no Mac com 7 testes: TEST SUCCEEDED;
  - `scripts/lint-swift.sh` sem violações, build sem avisos e `swiftc -typecheck -application-extension` sem erros para iOS 15 e macOS 13;
  - validação do dono no CleanerXcode, 09/12/2026: v1.1.1 em Release, assinado com Apple Development e hardened runtime, bundle id real e DSN real, com os `Sources/` desta correção copiados para a cópia local do SentinelKit (não resolvidos pelo SPM): tocar em "Clean" limpou normalmente. A bisseção que isolou o gancho está na decisão "correção pós-0.2.0" em "Pendências e decisões" (rodadas: todas as peças de `observeSystem` desligadas (núcleo de captura e envio ligado) limpou; `ExceptionCrashHandler` + `AppKitExceptions` travou; só `ExceptionCrashHandler` limpou; só o gancho, sem o default, travou sem nunca ser chamado; tudo menos o gancho limpou).
- Validações pendentes:
  - correção pós-0.2.0: no app de exemplo num Mac de verdade, a janela continua respondendo às outras ações antes do clique; e um clique real (mouse, não `AXPress`) em "Crash: NSException" derruba o app pelo AppKit sem gravar envelope em `~/Library/Caches/<bundle id>/SentinelKit/`, e esse crash só chega pelo MetricKit (sujeito à pendência do MetricKit no Mac abaixo);
  - Fase 2: entrega de `MXCrashDiagnostic` pelo MetricKit num app de Mac distribuído fora da Mac App Store (Developer ID, assinado e notarizado). Só foi comprovado que o código compila e assina o `MXMetricManager` no macOS; um crash nativo (`fatalError`) no Mac ainda não foi visto chegar. Conferir também se o diagnóstico do crash pelo loop de eventos (SIGTRAP dentro de `reportException:`) chega e traz `objectiveCexceptionReason`: sem o gancho, esse é o único caminho dessas exceções, e sem `objectiveCexceptionReason` o evento vem só com o sinal, sem nome e mensagem da exceção;
  - Fase 2: envio real ao Sentinel a partir do Mac (o envio pelo `Transport` é o mesmo do iOS, mas não foi feito no Mac);
  - Fase 7: simbolização no servidor com o dSYM enviado (o envio do evento e a detecção da imagem necessária já foram vistos em produção; o casamento com um dSYM enviado não); o `debug_meta` em aparelho físico (no simulador as bibliotecas do sistema vêm de dentro do runtime, com caminhos longos);
  - um relatório real do MetricKit: só em iPhone físico (ou *Simulate MetricKit Payloads* no Xcode com aparelho conectado). Os payloads de teste seguem a estrutura documentada, mas não vieram de um aparelho. Conferir na S4: a ordem dos frames (raiz = frame que caiu) e o `image_addr` (endereço − `offsetIntoBinaryTextSegment`) contra o endereço de carga no `.ips` do mesmo crash; e se a janela `timeStampBegin`…`timeStampEnd` de um diagnóstico entregue logo na abertura seguinte contém a hora do crash (senão a deduplicação falha e a exceção aparece duas vezes — nunca some);
  - retomada pelo `NWPathMonitor` com a rede caindo e voltando de verdade (coberta só por testes com rede falsa);
  - envio em segundo plano com o servidor demorando mais que o tempo concedido (a expiração encerra a tarefa; o envelope fica em disco para a próxima abertura);
  - rodar os testes num runtime iOS 15, que não está instalado (hoje o mínimo é garantido só pelo compilador);
  - envio real contra produção (sentinel.adrianosouzacosta.com.br), depois da publicação da 0.1.0.
- Condições: crashes nativos pelo MetricKit só chegam em dispositivo físico (iPhone ou Mac), então o simulador não comprova esse caminho.

## Mapa de fontes

- `Sources/SentinelKit/Public/`: `Sentinel` (fachada), `Options`, `ConsentPolicy`, `Level`. Públicos também, desde a 0.2.0, os modelos que o `beforeSend` recebe: `Event`, `ExceptionValue`, `Mechanism`, `StackFrame` e `Breadcrumb` (em `Model/`).
- `Sources/SentinelKit/Platform/`: `SentinelHub` (fila ordenada de comandos e observação de rede e ciclo de vida), `ConnectivityMonitor` (`NWPathMonitor`), `LifecycleObserver` e `LifecycleEvents` (envio ao ir para o segundo plano e ao voltar), `BackgroundTime`, `BackgroundTaskRunning`, `BackgroundTaskID`, `UIKitBackgroundTasks` (tempo extra de segundo plano; só no iOS) e `NoBackgroundTime` (macOS), `AppKitExceptions` (macOS: registra `NSApplicationCrashOnExceptions`; não troca métodos do AppKit), `SentinelCommand` e `Log`.
- `Sources/SentinelKit/Capture/`: `SentinelClient` (motor, aplica o `beforeSend`), `EventBuilder`, `EventAttributes` (tags e extras de uma captura), `Scope`, `ErrorDescriptor`, `StackTraceBuilder`, `ResolvedStackTrace` (frames e imagens de uma stack), `MachOImage` (UUID, tamanho do `__TEXT` e arquitetura lidos do cabeçalho em memória), `SymbolDemangler`, `ContextProvider` e `AppInfo`.
- `Sources/SentinelKit/Storage/`: `EventStore` (fila de 10 em `Caches/SentinelKit/`, ou `Caches/<bundle id>/SentinelKit/` no macOS), `ConsentStore` e `UserDefaultsConsentStore`.
- `Sources/SentinelKit/Delivery/`: `DeliveryState` (rate limit e backoff de 30 s até 1 h).
- `Sources/SentinelKit/Envelope/`: `DSN`, `Envelope`, `EnvelopeEncoder`.
- `Sources/SentinelKit/Model/`: tipos do evento e contextos.
- `Sources/SentinelKit/Transport/`: `HTTPClient`, `URLSessionHTTPClient`, `Transport`, `TransportResult`, `RetryAfter`.
- `Sources/SentinelKit/Crash/`: `ExceptionCrashHandler`, `CrashWriter`, `CrashSnapshot`, `CrashSnapshotStore` (a única ponte com lock, documentada; guarda também o handler anterior e o "um crash por processo"), `MetricKitCrashParser`, `MetricKitPayload`, `MetricKitDelivery`, `MetricKitParseResult` e `MachException`.
- `Sources/SentinelKit/Platform/MetricKitCrashSource.swift` (assinante do `MXMetricManager`, onde houver MetricKit: iOS e macOS).
- `Sources/SentinelKit/Resources/PrivacyInfo.xcprivacy`.
- `Example/`: app SwiftUI de exemplo (iOS 17+ e macOS 14+, MVVM com `@Observable`; no Mac, assinatura local `-`; `HomePathScrubber` é o `beforeSend` que troca a pasta do usuário por `~`), gerado pelo XcodeGen a partir de `project.yml` com pastas sincronizadas; o `.xcodeproj` gerado também é versionado. O view model fala com o SDK por `SentinelService` (`LiveSentinelService` no app, `PreviewSentinelService` nas previews) e guarda o DSN por `DSNStorage`; os testes ficam em `Example/Tests`.
- `Tests/SentinelKitTests/Integration/LiveServerTests.swift`: teste opcional contra um servidor real, ligado por `SENTINEL_DSN`.

## Pendências e decisões

- Decisão: o formato de envio é o envelope do Sentry porque o servidor do Sentinel já o entende. Não há código nem serviço do Sentry no SDK.
- Decisão: nenhum handler de sinal próprio. Crashes nativos vêm pelo MetricKit.
- Risco: um crash entregue pelo MetricKit mais de 24h depois chega com a hora de recebimento.
- Decisão (revisão da S1): a API pública é só a fachada `Sentinel` e o que ela expõe. Na S1, só `Level` é público.
- Resolvido na S2: um único `SentinelClient` (e portanto um único `Transport` e uma única `URLSession`) por app, criado no `start`.
- Decisão (S2): nenhum comando espera a rede. A captura só grava em disco; `flush`, consentimento e retomada só disparam o envio.
- Decisão (S2, revisão): o consentimento é lido de forma síncrona no `start` e conferido antes de cada envelope; revogar cancela o envio em andamento. Decisões tomadas antes do `start` são salvas, e revogar limpa a fila mesmo sem o SDK iniciado.
- Decisão (S3, revisada): o handler grava um marcador com a hora do crash. O primeiro diagnóstico do MetricKit que pareça uma exceção (com `objectiveCexceptionReason` ou `EXC_CRASH`/`SIGABRT`) dentro da janela do payload é tratado como cópia e ignorado, e o marcador é removido. Sem marcador, o MetricKit reporta a exceção com `exceptionName` e `composedMessage`. O marcador expira em 7 dias e é apagado ao revogar o consentimento.
- Decisão (S3): crashes do MetricKit usam sempre `bundle@versão+build` da build que caiu, mesmo quando o app define `options.release`, porque o valor personalizado descreve a build atual. Sistema e modelo do aparelho também vêm do diagnóstico.
- Decisão (S3): `mechanism.type` é `mach` quando o diagnóstico traz tipo de exceção Mach e `signal` quando só traz o sinal (como no plano).
- Decisão (S3): o `CrashSnapshotStore` usa `NSLock` com `@unchecked Sendable` porque o handler é uma função C síncrona que não pode esperar um actor; é a única exceção e a invariante está documentada no tipo.
- Decisão (Fase 7, D1): o UUID, o tamanho do `__TEXT` e a arquitetura saem do cabeçalho Mach-O no endereço de carga que o `dladdr` devolve (`dli_fbase`), lido uma vez por stack e com toda leitura limitada por `sizeofcmds` e `cmdsize`; não há tabela do dyld, callback de carga de imagem nem cache global. Cabeçalho ilegível: o frame mantém o `image_addr` e a imagem fica de fora.
- Decisão (Fase 7, D3, a confirmar pelo dono no PR): o `code_file` das imagens dentro do container do app (a pasta que contém o `.app`) vai relativo a ele (`SentinelExample.app/SentinelExample`), porque o caminho completo traz o UUID da instalação e, no simulador, o nome do usuário; as demais vão com o caminho completo. O servidor só exibe o `code_file` (o casamento usa o `debug_id`). Limites: numa extensão o `Bundle.main` é o `.appex`, então frameworks do app fora dele vão com o caminho completo. Reverter é passar `appContainerPath: nil` em `StackTraceBuilder.app`.
- Decisão (S4): o app de exemplo exige iOS 17 (para `@Observable` e previews modernas); o SDK continua em iOS 15.
- Decisão (S4, desvio do plano): o teste contra servidor real ficou numa suíte `LiveServer` do próprio alvo de testes, ligada por `SENTINEL_DSN`, e não num alvo separado; ele passa pelo `Transport` com `URLSession` real. A fachada com disco e rede reais foi comprovada pelo teste ponta a ponta no simulador.
- Decisão (S4, revisão): cada ida ao segundo plano pede o próprio tempo extra, de forma síncrona dentro da notificação; a expiração encerra a tarefa mas não cancela o envio (o envelope continua em disco).
- Achados (Fase 2, app AppKit de teste, macOS 27, 08/12/2026): (1) criar o `NSApplication` troca qualquer `NSUncaughtExceptionHandler` anterior pelo do AppKit; (2) uma exceção no loop de eventos é pega pelo AppKit e passa por `-[NSApplication reportException:]`: sem `NSApplicationCrashOnExceptions` o app segue, com a chave o app cai com SIGTRAP dentro desse método e o handler de exceções **não** é chamado; (3) fora do loop de eventos a exceção chega ao handler, se ele foi instalado depois do `NSApplication`. Também: o handler do AppKit, quando chamado depois do nosso, reporta a exceção de novo por `reportException:`.
- Decisão (Fase 2, desvio do plano, a confirmar pelo dono no PR): o plano supunha que registrar `NSApplicationCrashOnExceptions` bastava. Pelo achado (2), o SDK também põe um gancho em `-[NSApplication reportException:]` (`method_setImplementation`, o mesmo caminho do `enableUncaughtNSExceptionReporting` do Sentry), que grava o crash quando a chave está ligada e chama o original, e repõe o handler no `didFinishLaunching` se o AppKit o trocou (achado 1). Um handler instalado por outro código depois é mantido.
- Decisão (Fase 2): só o primeiro crash de um processo é gravado (`CrashSnapshotStore.claimCrash()`), porque a mesma exceção podia chegar pelo handler e pelo gancho. Mantido depois da remoção do gancho.
- Decisão (correção pós-0.2.0, 09/12/2026, substitui o gancho da Fase 2): o gancho em `-[NSApplication reportException:]` foi removido junto com o `ObjCMethodHook`. No CleanerXcode 1.1.1 (macOS, SentinelKit 0.2.0) a janela congelava ao tocar em "Clean" (thread principal ociosa em `nextEventMatchingMask`, sem crash nem CPU); a bisseção em builds Release assinadas mostrou que bastava o `method_setImplementation` em `reportException:`, mesmo sem o gancho ser chamado, e que com tudo ligado exceto o gancho o app funcionava. `NSApplicationCrashOnExceptions` continua registrado e o `ExceptionCrashHandler` não mudou. Perda aceita: a exceção do loop de eventos não é mais gravada na hora com a pilha da `NSException`, breadcrumbs e parâmetros personalizados; chega pelo MetricKit na abertura seguinte, com a pilha da thread que caiu e, quando houver `objectiveCexceptionReason`, nome e mensagem. Sem marcador do handler, esse diagnóstico não é descartado pela deduplicação.
- Decisão (Fase 2): o `beforeSend` roda antes da fila em disco (erros, mensagens, MetricKit) e no `CrashWriter` no momento do crash, então nada fica no disco sem passar por ele. Descartar um crash grava o marcador de deduplicação mesmo assim, para a cópia do MetricKit não voltar.
- Decisão (Fase 2): os limites de `extras` (50 chaves, chave até 200, valor até 8000) são do SDK: o servidor guarda `extra` como veio. Tags por evento seguem os limites do `setCustom`.
- Decisão (Fase 2): no macOS a fila fica em `Caches/<bundle id>/SentinelKit/`, porque sem sandbox `Caches/` é do usuário e dois apps com o SDK dividiriam a fila, enviando envelopes um do outro com o DSN errado. O iOS não mudou.
- Próximo passo: publicar a 0.1.0 (tag e release no GitHub) e trocar o guia do Connect no sentinel-lab para "Up to Next Major" a partir de 0.1.0. Depois: portes para Android e React Native.
