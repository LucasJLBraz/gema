# Design: plano alimentar, mercado, lembretes e backup

**Data:** 2026-12-28
**Status:** aprovado (revisado contra a `main` pós-PRs #22 e #23)
**Destino:** `docs/superpowers/specs/2026-12-28-plano-alimentar-design.md`

## 1. Objetivo

Permitir que o usuário importe o plano do nutricionista e use o GEMA para:

1. ver o que comer agora e em seguida;
2. escolher entre as opções permitidas e registrar com um toque;
3. gerar a lista de mercado da semana;
4. receber lembretes nos horários do plano;
5. guardar e restaurar todo o histórico.

O app continua offline. Nada nesta spec depende de servidor, login ou Gemini.

### Fora do escopo

- Conector ou MCP para um assistente escrever direto no app.
- Editar o plano dentro do app (muda-se o JSON e importa-se uma nova revisão).
- Ler o PDF do nutricionista dentro do app.
- Vincular ao plano uma refeição já registrada antes.
- Marcar refeição como "pulada", preços de mercado.
- Widgets de home screen do Android (o usuário usa minimalist phone launcher; priorizar notificações/lembretes acionáveis com deep-link).
- Alterar a meta de kcal do usuário a partir do plano.

## 2. Antes de começar

1. Base: `main` pós-merge dos PRs #22 (duplicar refeição + `lib/core/utils/text_normalization.dart`) e #23 (onboarding). Reaproveitar `normalizeText` e o padrão de `duplicateMeal`.
2. Seguir o `CLAUDE.md`: `flutter analyze --fatal-infos`, `dart format` e `flutter test` limpos, tokens de `GemaColors`/`GemaTextStyles`, `dart run build_runner build --delete-conflicting-outputs` após mudar qualquer `@collection` ou `@riverpod`.
3. A CI usa Flutter `3.44.6`, `dart format --output=none --set-exit-if-changed`, `flutter analyze --fatal-infos` e confere se os `*.g.dart` estão atualizados.

### Privacidade (obrigatório)

O repositório é público. O plano real do usuário é dado de saúde e **nunca** pode ser commitado, nem como asset, fixture, print ou trecho de log. Testes usam apenas plano sintético (seção 4.3). Adicionar ao `.gitignore`:

```
gema-plano-*.json
gema_backup_*.json
```

### Estado atual relevante

| Achado | Onde | Consequência |
|---|---|---|
| `DataExportService` existe, mas nenhuma tela o chama | `lib/core/export/data_export_service.dart` | Hoje o usuário não consegue exportar; `exportCsv` recebe `BuildContext` não usado e precisa de escape completo. Resolver na Fase 2 |
| O JSON exportado omite metas, água, XP, produtos, componentes e faixas min/max | idem | Não serve como backup |
| `_maybeFireMealReminder` só é chamado pela tarefa que roda perto da meia-noite, mas exige 12h ou 19h | `lib/core/background/background_tasks.dart` | O lembrete atual praticamente nunca dispara. Remover na Fase 4 |
| Não há pedido da permissão de notificações, receivers de agendamento, `proguard-rules.pro` nem `keep.xml` | manifesto, `build.gradle.kts` e código Dart | Necessário na Fase 4 |
| `todayMealsProvider`, `todayWaterMlProvider` e `HistoryScreen` fixam "hoje" na criação; `capturedAtBetween` é inclusivo no limite superior | `meal_provider.dart`, `water_provider.dart`, `history_screen.dart` | Com o app aberto na virada do dia, a lista fica no dia anterior e `00:00:00` entra em dois dias. Corrigir na Fase 1 |
| Tile e detalhe leem os componentes de `aiRawJson`, não de `MealComponent`; `_StatusChip` trata `aiConfidence == null` em `done` como "Baixa confiança" | `meal_list_tile.dart`, `meal_detail_sheet.dart` | Refeições do plano precisam de fallback seguro pelos links e chip próprio no detalhe |
| `createMeal` marca `MealSource.barcode` como `queued` em vez de `done` | `meal_provider.dart` | Corrigir ao ajustar `createMeal` na Fase 1 |
| `MainShell` ignora `child` e instancia telas fixas | `main_shell.dart` | Ajustar na Fase 1 para aceitar query param `/plan?slot=<id>` (usado na Fase 4) |
| Modelo Gemini fixo em `gemini-3.1-flash-lite` via `?key=` na URL está quebrando no free tier atualizado; `settings_screen.dart` ainda mostra `hintText: 'AIza...'` | `gemini_service.dart`, `settings_screen.dart` | Migrar na Fase 1 para `gemini-3.5-flash-lite` (free tier ~15 RPM / ~500 RPD, `thinking_level` minimal → menor latência), enviar chave via header `x-goog-api-key`, adicionar fallback automático em 404 (`gemini-flash-lite-latest`, `gemini-3.1-flash-lite`) e atualizar `hintText` em Configurações |
| Testes Isar paralelos na CI sofrem SIGBUS (-7) por download concorrente de `libisar.so` | `test/widget/*_test.dart`, `.github/workflows/ci.yml` | Centralizar inicialização do Isar Core em helper seguro + pré-aquecer na CI na Fase 1 |

## 3. Fases

Um PR por fase, nesta ordem. Cada fase deve ser utilizável sozinha.

| Fase | Entrega |
|---|---|
| 1 | Importar plano, tela Plano, card na Home, registro por toque |
| 2 | Exportar CSV, fazer backup e restaurar |
| 3 | Lista de mercado |
| 4 | Lembretes por horário |

## 4. Contrato do JSON do plano

### 4.1 Conceitos

```
Plano
 ├─ foods        catálogo: macros por 100 g + dados de compra
 ├─ slots        refeições do dia, com horário
 │   └─ variants formas alternativas da refeição (ex.: prato tradicional OU lanche)
 │       └─ groups   escolhas (ex.: Carboidrato, Proteína)
 │           └─ options  opção com medida caseira e itens em gramas
 └─ guidelines   orientações em texto
```

- **Variants** são exclusivas: o usuário segue uma por vez.
- **Groups** usam `min` e `max`. Fixo ou obrigatório: `min: 1, max: 1`. Opcional: `min: 0, max: 1`.
- Um grupo com uma única opção obrigatória é um item fixo e aparece sem seletor.
- Uma opção pode ter vários itens (ex.: frango com requeijão).

### 4.2 Campos

**Raiz**

| Campo | Tipo | Regra |
|---|---|---|
| `format` | string | exatamente `gema.meal_plan` |
| `schema_version` | int | `1`; valor maior gera erro "atualize o app" |
| `plan_id` | string | slug `[a-z0-9_-]+` |
| `revision` | int | ≥ 1 |
| `name` | string | não vazio |
| `foods` | mapa id → food | não vazio |
| `slots` | lista | 1 a 10, com horários estritamente crescentes |
| `guidelines` | lista | opcional; `{title, items[]}` |

**Food**

| Campo | Regra |
|---|---|
| `name` | não vazio |
| `food_group` | um dos valores de `allowedFoodGroups` (`lib/core/nutrition/food_tags.dart`), alinhado a `grupo_alimentar` em `gemini_service.dart` |
| `prep` | um dos valores de `allowedPrepMethods` (`lib/core/nutrition/food_tags.dart`), alinhado a `metodo_preparo` em `gemini_service.dart` |
| `per_100g` | `{kcal, protein_g, carb_g, fat_g}`, números finitos ≥ 0 |
| `source` | texto com a origem dos valores |
| `note` | opcional |
| `purchase.aisle` | `padaria`, `hortifruti`, `acougue`, `laticinios`, `mercearia` ou `outros` |
| `purchase.unit` | string ou `null` |
| `purchase.grams_per_unit` | número > 0; obrigatório se `unit` não for `null` |
| `purchase.raw_factor` | número > 0; gramas a comprar por grama consumida |
| `purchase.ad_libitum` | opcional; `true` faz o mercado omitir a quantidade |

**Slot:** `id`, `label`, `time` (`HH:mm`), `emoji`, `variants[]`, `notes[]`.
**Variant:** `id`, `label`, `groups[]`.
**Group:** `id`, `label`, `min`, `max`, `default[]` (ids de opções), `options[]`.
**Option:** `id`, `label`, `measure` (medida caseira), `items[]` de `{food, grams}`, `grams_estimated` opcional.

**Validação**

- Ids únicos dentro do respectivo pai.
- Todo `items[].food` existe em `foods`; `grams` > 0.
- `0 ≤ min ≤ max ≤ 1`. Seleção múltipla fica para uma versão futura do schema.
- `default` só contém ids do grupo, e a quantidade respeita `min` e `max`.
- Campos desconhecidos são ignorados, para compatibilidade futura.
- Erros informam o caminho e o problema em português. Exemplo: `slots[2].variants[0].groups[1].default: opção "xyz" não existe`. Reunir todos os erros, sem parar no primeiro.
- Limite de 1 MB por arquivo.

### 4.3 Fixture sintética para testes

Salvar em `test/fixtures/meal_plan_sample.json`:

```json
{
  "format": "gema.meal_plan",
  "schema_version": 1,
  "plan_id": "exemplo",
  "revision": 1,
  "name": "Plano de exemplo",
  "foods": {
    "pao": {
      "name": "Pão francês", "food_group": "graos_cereais", "prep": "assado",
      "per_100g": {"kcal": 300, "protein_g": 8, "carb_g": 58, "fat_g": 3},
      "source": "exemplo",
      "purchase": {"aisle": "padaria", "unit": "unidade", "grams_per_unit": 50, "raw_factor": 1}
    },
    "ovo": {
      "name": "Ovo", "food_group": "proteina_animal", "prep": "cozido",
      "per_100g": {"kcal": 146, "protein_g": 13, "carb_g": 1, "fat_g": 10},
      "source": "exemplo",
      "purchase": {"aisle": "laticinios", "unit": "unidade", "grams_per_unit": 50, "raw_factor": 1}
    },
    "frango": {
      "name": "Frango", "food_group": "proteina_animal", "prep": "grelhado",
      "per_100g": {"kcal": 160, "protein_g": 32, "carb_g": 0, "fat_g": 2.5},
      "source": "exemplo",
      "purchase": {"aisle": "acougue", "unit": null, "grams_per_unit": null, "raw_factor": 1.5}
    },
    "salada": {
      "name": "Folhas", "food_group": "vegetal", "prep": "cru",
      "per_100g": {"kcal": 15, "protein_g": 1, "carb_g": 3, "fat_g": 0},
      "source": "exemplo",
      "purchase": {"aisle": "hortifruti", "unit": null, "grams_per_unit": null, "raw_factor": 1, "ad_libitum": true}
    }
  },
  "slots": [
    {
      "id": "cafe", "label": "Café da manhã", "time": "08:00", "emoji": "☕", "notes": [],
      "variants": [{"id": "padrao", "label": "Padrão", "groups": [
        {"id": "carbo", "label": "Carboidrato", "min": 1, "max": 1, "default": ["pao"], "options": [
          {"id": "pao", "label": "Pão francês", "measure": "1 unidade (50 g)", "items": [{"food": "pao", "grams": 50}]}
        ]},
        {"id": "proteina", "label": "Proteína", "min": 1, "max": 1, "default": ["ovos"], "options": [
          {"id": "ovos", "label": "Ovos", "measure": "2 ovos (100 g)", "items": [{"food": "ovo", "grams": 100}]},
          {"id": "frango", "label": "Frango", "measure": "2 colheres (30 g)", "items": [{"food": "frango", "grams": 30}]}
        ]}
      ]}]
    },
    {
      "id": "jantar", "label": "Jantar", "time": "18:00", "emoji": "🍽️", "notes": [],
      "variants": [
        {"id": "prato", "label": "Prato", "groups": [
          {"id": "carne", "label": "Carne", "min": 1, "max": 1, "default": ["frango"], "options": [
            {"id": "frango", "label": "Frango", "measure": "120 g", "items": [{"food": "frango", "grams": 120}]}
          ]},
          {"id": "salada", "label": "Salada", "min": 1, "max": 1, "default": ["salada"], "options": [
            {"id": "salada", "label": "Folhas", "measure": "à vontade", "grams_estimated": true, "items": [{"food": "salada", "grams": 80}]}
          ]}
        ]},
        {"id": "lanche", "label": "Lanche", "groups": [
          {"id": "carbo", "label": "Carboidrato", "min": 1, "max": 1, "default": ["pao"], "options": [
            {"id": "pao", "label": "Pão francês", "measure": "1 unidade (50 g)", "items": [{"food": "pao", "grams": 50}]}
          ]}
        ]}
      ]
    }
  ],
  "guidelines": [{"title": "Água", "items": ["Beber ao longo do dia."]}]
}
```

## 5. Fase 1: plano e registro

### 5.1 Modelo de dados

Nova coleção em `lib/features/plan/models/meal_plan.dart`:

```dart
@collection
class MealPlan {
  Id id = Isar.autoIncrement;

  @Index(unique: true, composite: [CompositeIndex('revision')])
  late String planId;
  late int revision;

  late String name;
  late int schemaVersion;
  late String sourceJson;      // documento validado, imutável
  late DateTime importedAt;

  @Index()
  late bool isActive;          // no máximo um true
}
```

O plano é guardado como documento e convertido em classes Dart puras e imutáveis (`PlanDoc`, `PlanFood`, `PlanSlot`, `PlanVariant`, `PlanGroup`, `PlanOption`). Não normalizar em várias coleções: o plano nunca é editado em partes.

Campos novos em `Meal`, todos anuláveis para não afetar registros antigos:

```dart
String? planRef;            // "<planId>@<revision>"
String? planSlotId;
String? planVariantId;
String? planSelectionJson;  // {"carbo":["pao"],"proteina":["ovos"]}
bool? planFollowed;         // true = opção do plano; false = comeu outra coisa
```

Acrescentar `plan` a `MealSource`. O enum é salvo por nome, então registros antigos continuam válidos. Atualizar todos os `switch` exaustivos (`meal_list_tile.dart` e `meal_detail_sheet.dart`) com emoji `📋` e rótulo `Plano`.

Extrair a lista de schemas em `lib/core/db/database.dart` para uma constante pública `gemaSchemas` e registrar `MealPlanSchema`.

### 5.2 Importação

Entrada: **Configurações → Plano alimentar → Importar**, e o estado vazio da aba Plano.

1. Bottom sheet com **Colar JSON** (lê a área de transferência) e **Escolher arquivo** (`file_selector`; conferir a versão compatível com o SDK).
2. Validar. Com erros, listar todos e não gravar nada.
3. Sem erros, mostrar prévia: nome, revisão, refeições com horários e total de opções.
4. **Ativar plano** grava e troca o plano ativo em uma única `writeTxn`.

| Situação | Resultado |
|---|---|
| Mesmo `plan_id` e `revision`, mesmo conteúdo | Reativa e informa que já estava importado |
| Mesmo `plan_id` e `revision`, conteúdo diferente | Erro: "aumente o campo revision" |
| Revisão ou plano novo | Ativa o novo e desativa o anterior, sem apagar |

"Mesmo conteúdo" compara os JSON decodificados, não o texto. Refeições já registradas não mudam ao trocar de plano.

### 5.3 Dia atual

Criar `currentDayProvider`, que emite a data local, atualiza na virada do dia e revalida quando o app volta ao primeiro plano. `todayMealsProvider`, `todayWaterMlProvider`, `HistoryScreen` e os providers do plano passam a depender dele. Corrigir `capturedAtBetween(start, end, includeUpper: false)` em `todayMealsProvider` e `mealsForDayProvider`.

### 5.4 Status das refeições

Função pura, em `lib/features/plan/logic/`, recebendo `now`:

- **Registrada:** existe `Meal` do dia com aquele `planSlotId` e status diferente de `error`. Pertence ao dia de `capturedAt` no horário local.
- **Janela do slot:** começa 30 min antes do horário dele e termina 30 min antes do slot seguinte. A do último termina à meia-noite.
- **Agora:** não registrada e dentro da janela.
- **Próxima:** não registrada e janela futura.
- **Não registrada:** a janela passou. Texto neutro, sem vermelho, alerta ou perda de XP.

O destaque da Home é a refeição "Agora"; se não houver, a primeira "Próxima". Sem nenhuma das duas, mostrar "Plano de hoje encerrado".

### 5.5 Seleção inicial

Para cada slot, nesta ordem:

1. seleção da última refeição registrada naquele slot com `planFollowed == true` (ordenada por `capturedAt DESC, id DESC`), se variant e opções ainda existirem no plano ativo;
2. primeira variant com os `default` do JSON.

Validar grupo a grupo: se uma opção deixou de existir, ou se um grupo com `min: 1` foi registrado vazio (`[]`, via "Não comi este item"), usar o `default` apenas naquele grupo para não perpetuar uma omissão pontual.

### 5.6 Registro

Novo método em `MealQueueNotifier`:

```dart
Future<int> logPlanMeal({
  required PlanDoc plan,
  required String slotId,
  required String variantId,
  required Map<String, List<String>> selection,
  required DateTime eatenAt,
});
```

- Somar kcal e macros em `double` (`grams * per_100g / 100`) e arredondar só no fim.
- `kcalMin = kcalMax = kcalPoint`, e o mesmo para macros. Não usar o -20%/+40% de `createMeal`: não há base para essa faixa em porção prescrita.
- `status = done`, `source = plan`, `planFollowed = true`. Não há chamada de IA, como em `duplicateMeal`.
- `userNote` = até dois rótulos principais unidos por " + ". `aiEmoji` = emoji do slot. `aiRawJson` = `null`.
- Um `MealComponent` por item, com `estimatedMassG`, `grupoAlimentar` e `metodoPreparo` vindos do plano e `normalizedTag` via `normalizeText`.
- Tudo em uma única `writeTxn`.
- Se o slot já tiver registro no dia, pedir confirmação: "Já há um registro nesta refeição. Adicionar outro?". Proteger o botão contra toque duplo.

Ajustes relacionados:

- `updateKcalPoint`: para `source == plan`, manter min e max iguais ao novo valor.
- `createMeal`: corrigir `MealSource.barcode` para gravar `status = MealStatus.done` (em vez de `queued`), e aceitar parâmetros opcionais `capturedAt`, `planRef`, `planSlotId` e `planFollowed`.
- Tile e detalhe:
  - se `aiRawJson` for nulo, carregar os componentes de `meal.components` de forma segura (no `MealListTile`, só chamar `loadSync()` se `meal.components.isAttached`, ou ler `toList()` quando já carregado);
  - no `MealDetailSheet`, `_StatusChip` deve exibir `📋 Plano` para `MealSource.plan` (em vez de cair em "Baixa confiança" quando `aiConfidence == null`), exibir `~` nas kcal do plano e informar que óleo e temperos não estão incluídos.
- `deleteMeal` já serve para desfazer e devolve o slot ao estado anterior.

**Comi outra coisa:** oferece Foto, Descrever, Quick Add e Barcode. Passar `planSlotId`, `planRef`, `eatenAt` (horário escolhido no sheet) e `returnTo` (para que `ConfirmMealScreen` retorne a `/plan` quando iniciado de lá) por cada fluxo até `createMeal`, gravando `planRef`, `planSlotId` e `planFollowed = false`. As calorias seguem o fluxo já existente.

### 5.7 Interface

**Home.** Card "Próxima refeição" logo após o card de progresso, só quando houver plano ativo:

```
┌──────────────────────────────────────┐
│ AGORA · 08:00                        │
│ ☕ Café da manhã          ~296 kcal  │
│ Pão francês · 1 unidade (50 g)       │
│ Ovos mexidos · 2 ovos (100 g)        │
│ [ ✓ Comi ]               [ Trocar ]  │
└──────────────────────────────────────┘
```

- **Comi** registra a seleção mostrada, com o horário atual, e exibe snackbar com **Desfazer**.
- **Trocar** abre o sheet da refeição.
- Sem plano ativo, a Home fica igual à atual.

**Aba Plano** (`/plan`), entre Home e Histórico. Atualizar `_tabs`, `screens` e `destinations` em `main_shell.dart` na mesma ordem, além do router (lendo query param opcional `?slot=<slotId>` para abrir já focado na refeição, preparando a Fase 4). Na Fase 1, tem os segmentos **Hoje** e **Orientações**; a Fase 3 acrescenta **Mercado**.

- **Hoje:** refeições em ordem, com horário, status, seleção e kcal. No topo, "3 de 5 registradas" e o total estimado do plano ao lado da meta atual, sem alterar a meta.
- **Orientações:** seções de `guidelines` e o nome do plano com a revisão.

**Sheet da refeição**

- Seletor de variant só quando houver mais de uma.
- Chips por grupo, com medida caseira sempre visível. Item fixo aparece como linha.
- Itens fixos e opcionais podem ser desmarcados no registro ("não comi o feijão"). Grupos com várias opções e `min: 1` exigem escolha, com ação secundária "Não comi este item". O registro precisa de pelo menos um item.
- Total de kcal e macros recalculado a cada toque.
- Campo **Horário**, por padrão agora, editável para qualquer momento de hoje até agora.
- `grams_estimated` ou food com `note` mostra ícone de informação com a explicação.
- Ações: **Registrar** e **Comi outra coisa**.

Usar "~" antes das kcal do plano e informar, no sheet e no detalhe, que óleo e temperos não estão incluídos.

### 5.8 Testes

- **Unit:** parser com fixture válida; cada regra de validação; vários erros reunidos; versão futura recusada; cálculo de macros; arredondamento só no fim; status nos limites da janela, na virada do dia e com tudo registrado; seleção inicial com opção removida e com grupo `min: 1` previamente vazio (`[]`).
- **Isar:** importar, reimportar, trocar revisão; `logPlanMeal` com componentes; desfazer; registro antigo de `Meal` legível com os campos novos nulos; `capturedAtBetween` não inclui `00:00:00` do dia seguinte.
- **Widget:** Home sem plano; card com plano; toque em Comi e Desfazer; troca de variant; "Comi outra coisa"; `MealDetailSheet` com `MealSource.plan` (sem badge de baixa confiança e com componentes via links).
- **Gemini:** atualizar `productionModel` para `gemini-3.5-flash-lite`, usar header `x-goog-api-key`, fallback automático em 404 para `gemini-flash-lite-latest` e `gemini-3.1-flash-lite`, e atualizar `test/unit/gemini_prompt_test.dart` + `settings_screen.dart` (`hintText`).

## 6. Fase 2: exportar, fazer backup e restaurar

Nova seção **Dados** em Configurações: **Exportar CSV**, **Fazer backup** e **Restaurar backup**.

### CSV

- Refatorar `DataExportService.exportCsv` (remover o parâmetro `BuildContext` não usado) e aplicar escape RFC 4180 para vírgulas, aspas e quebras de linha.

### Backup

- Arquivo `gema_backup_<AAAAMMDD-HHmm>.json`, compartilhado por `share_plus`.
- Envelope: `{format: "gema.backup", backup_version: 1, exported_at, app_version, collections, links}`. Usar constante de versão do app alinhada a `pubspec.yaml` (sem adicionar dependência nativa desnecessária).
- Incluir **todas** as coleções de `gemaSchemas`, com todos os campos e ids, e os vínculos `MealComponent → Meal` em `links` (serialização explícita, sem depender de `Isar.exportJson()`).
- Não incluir a chave Gemini nem as fotos. Avisar isso, e que o arquivo contém dados de saúde.
- O teste deve falhar se qualquer coleção de `gemaSchemas` ficar fora do backup.

### Restauração

1. Escolher o arquivo e validar tudo **antes** de escrever, inclusive os links.
2. Mostrar data do backup e contagem de refeições, pesos e planos.
3. Confirmar: "Isto substitui todos os dados atuais". Oferecer backup dos dados atuais antes.
4. Pausar o `QueueProcessor` com drenagem (`pauseAndDrain()` — aguarda ciclo atual terminar e descarta qualquer `_applyResult` pendente durante a pausa).
5. Limpar e importar em uma única `writeTxn`. Se falhar, nada muda.
6. Zerar `photoPath` de fotos que não existem no aparelho. Refeição `queued` ou `processing` sem foto e sem nota vira `error`; as demais em `processing` voltam a `queued`.
7. Retomar `QueueProcessor` e invalidar explicitamente todos os providers (`activeGoalProvider`, `weightEntriesProvider`, `smoothedWeightsProvider`, `totalXpProvider`, `xpLevelProvider`, `todayWaterMlProvider`, `mealQueueNotifierProvider`, `activePlanProvider`, etc.).

Em instalação nova, o usuário passa pelo onboarding antes de restaurar, porque a chave Gemini não vem no backup.

### Testes

Ida e volta com todas as coleções e links; completude contra `gemaSchemas`; arquivo corrompido mantém os dados; `backup_version` maior é recusada; a chave não aparece no arquivo; aspas e quebras de linha no CSV; pausa segura do `QueueProcessor`.

## 7. Fase 3: lista de mercado

### 7.1 Modelo

```dart
@collection
class ShoppingList {
  Id id = Isar.autoIncrement;
  late DateTime createdAt;
  late DateTime startsOn;
  late int days;
  late String planRef;
  late String configJson;      // rodízio escolhido
  List<ShoppingItem> items = [];
}

@embedded
class ShoppingItem {
  String? foodId;              // null = item manual
  String name = '';
  String aisle = 'outros';
  double? grams;
  double? quantity;
  String? unit;
  bool adLibitum = false;
  bool checked = false;
}
```

Só a lista mais recente é exibida. As anteriores ficam guardadas, sem tela própria. Registrar `ShoppingListSchema` em `gemaSchemas` e incluí-la no backup/restauração. Sempre usar `List.of(list.items)` ao modificar itens em listas `@embedded`.

### 7.2 Configuração

- Padrão: 7 dias, a partir de amanhã. Permitir de 1 a 14.
- Por slot com várias variants: quantos dias para cada uma, somando o total de dias. Padrão: tudo na variant da seleção inicial.
- Por grupo: chips de **múltipla escolha** para o rodízio da semana. Padrão: opção da seleção inicial.
- Grupo opcional: número de dias em que será consumido. Padrão: todos se houver `default`; senão, zero.
- Sugerir a configuração da última lista quando ainda for compatível com o plano.

### 7.3 Cálculo

Para cada grupo com `n` dias e `k` opções escolhidas, na ordem do JSON, a opção de índice `i` recebe `n ~/ k + (i < n % k ? 1 : 0)` dias.

1. `consumo[food] += dias * grams`, somando todas as refeições. Alimentos com consumo total `0` são omitidos.
2. Só depois de somar tudo, `compra = consumo * raw_factor`.
3. Com `unit`: `ceil(compra / grams_per_unit)`, com tolerância de `1e-6` para erro de ponto flutuante.
4. Sem `unit`: arredondar para cima em múltiplos de 50 g; a partir de 1.000 g, mostrar em kg.
5. Com `ad_libitum`: mostrar "à vontade", sem quantidade (se consumido em pelo menos 1 dia).

**Exemplo com a fixture**, 7 dias, café com pão e ovos, jantar só na variant Prato:

| Item | Conta | Resultado |
|---|---|---|
| Pão | 7 × 50 g ÷ 50 g | 7 unidades |
| Ovo | 7 × 100 g ÷ 50 g | 14 unidades |
| Frango | 7 × 120 g × 1,5 = 1.260 g | 1,3 kg |
| Folhas | à vontade | sem quantidade |

### 7.4 Interface

- Itens agrupados por corredor, com checkbox grande e marcados no fim do grupo.
- Adicionar item manual e remover item.
- **Compartilhar** como texto.
- **Refazer lista:** pedir confirmação se houver itens marcados e manter os manuais.
- Informar que as quantidades são estimativas e não descontam o que já há em casa.

### 7.5 Testes

Tabela acima; divisão 7 dias por 2 e 3 opções; mesmo food em refeições diferentes; arredondamento após a soma; variants divididas; grupo opcional com zero dia omitido; `checked` persistido após reabrir; ida e volta no backup.

## 8. Fase 4: lembretes (refeições e água)

O usuário utiliza *minimalist phone launcher* e **não** usa widgets de tela inicial; portanto, lembretes acionáveis com deep-link direto são o principal gatilho de retorno ao app.

### 8.1 Lembretes das refeições do plano

- Seção em Configurações: chave geral, chave por refeição e antecedência (0, 10, 15 ou 30 min). Padrão: desligado. Persistir em uma coleção `PlanReminderSetting`, por `slotId`, registrar em `gemaSchemas` e incluí-la no backup/restauração.
- Extrair o serviço de notificações para `lib/core/notifications/` (removendo `_notifications` privado e `_maybeFireMealReminder` de `background_tasks.dart`), inicializar `tz.initializeTimeZones()` no boot e configurar `onDidReceiveNotificationResponse` + `getNotificationAppLaunchDetails()` integrados ao `GoRouter` pós-onboarding.
- Pedir a permissão só quando o usuário ligar os lembretes (de refeição ou água). Se negada, manter desligado e explicar como liberar.
- Agendar avisos **únicos** para os próximos 7 dias com `zonedSchedule` e `AndroidScheduleMode.inexactAllowWhileIdle`. Não pedir permissão de alarme exato.
- Usar avisos únicos, e não repetição diária, para cancelar o de hoje quando a refeição já foi registrada. Limitação aceita: sem abrir o app por 7 dias, os lembretes param.
- Converter o `DateTime` local em instante UTC (`tz.TZDateTime.from(local, tz.UTC)`), o que dispensa descobrir o nome do fuso.
- Ids determinísticos por dia e slot, em faixa exclusiva (ex.: `10000 + dayOffset * 100 + slotIndex`), sem colidir com os ids 1 e 2 atuais nem com os de água.
- Uma única função idempotente `syncPlanReminders()`, que cancela a faixa e reagenda. Chamar ao abrir ou retomar o app, importar plano, mudar configuração, registrar ou desfazer refeição e restaurar backup.
- Texto: título "Almoço · 13:00", corpo com a seleção prevista. O toque abre `/plan?slot=<slotId>` na refeição, inclusive com o app fechado.

### 8.2 Lembretes de água

- Na mesma seção de Lembretes em Configurações: chave de lembretes de água (padrão: desligado), intervalo (`1h`, `2h` ou `3h`, padrão `2h`) e janela ativa (início/fim, padrão `09:00`–`21:00`).
- Persistir em `WaterReminderSetting` (singleton na coleção), registrar em `gemaSchemas` e incluir no backup/restauração.
- Agendar avisos únicos para os próximos 7 dias em faixa de ids exclusiva (ex.: `20000 + dayOffset * 100 + idx`), com `AndroidScheduleMode.inexactAllowWhileIdle`.
- Cancelar os avisos restantes de **hoje** assim que o consumo de água do dia atingir a meta (`2500 ml`), reagendando via `syncWaterReminders()` (chamado junto a `syncPlanReminders()`, ao adicionar/remover água e ao mudar configuração).
- Texto: título "Hora de beber água 💧", corpo mostrando o saldo atual/restante do dia (ex.: "Faltam 1.250 ml para sua meta de hoje"). O toque abre `/home` diretamente, inclusive com o app fechado.

**Android**

- `ScheduledNotificationReceiver` e `ScheduledNotificationBootReceiver` no `AndroidManifest.xml`, conforme o README do `flutter_local_notifications` `^18.0.1`. `RECEIVE_BOOT_COMPLETED` e desugaring já existem.
- Adicionar `android/app/proguard-rules.pro` (regras GSON/`TypeToken` exigidas pelo `flutter_local_notifications`) e `android/app/src/main/res/raw/keep.xml` (preservar `@mipmap/ic_launcher`), referenciando o ProGuard no `release` de `android/app/build.gradle.kts`. Validar com `flutter build apk --release`.

**Testes:** função pura que calcula os avisos de refeição (horário já passado, refeição registrada, virada de mês, antecedência) e de água (intervalo, janela ativa, meta atingida no dia cancela restantes de hoje); ida e volta de `PlanReminderSetting` e `WaterReminderSetting` no backup; build release limpo. Manual em release no aparelho: permissão, disparo com app fechado, reinício do celular e toque na notificação.

## 9. Critérios de aceite

- [ ] Importo o JSON colando ou por arquivo, e um JSON inválido não altera nada.
- [ ] A Home mostra a refeição certa para o horário e registra com um toque.
- [ ] No jantar, consigo alternar entre as duas versões do plano.
- [ ] A escolha anterior volta selecionada na próxima vez.
- [ ] Registrar algo fora do plano ocupa a refeição e fica identificado como tal.
- [ ] Atualizar o app preserva o histórico existente.
- [ ] Backup, reinstalação e restauração devolvem os mesmos dados, exceto fotos e chave.
- [ ] A lista de mercado soma alimentos repetidos entre refeições e mantém os itens marcados.
- [ ] O lembrete chega com o app fechado e não chega se a refeição já foi registrada.
- [ ] Tudo, exceto IA e consulta de produtos, funciona em modo avião.
- [ ] Nenhum dado pessoal foi commitado.

## 10. Riscos

- **Calorias são estimativas.** O plano pode não trazer kcal; os valores do JSON vêm de tabelas e rótulos indicados em `source`.
- **`raw_factor` é aproximado.** Perdas de cozimento e limpeza variam. O ajuste é feito no JSON, com nova revisão.
- **Migração do Isar.** As mudanças só adicionam campos e coleções. Mesmo assim, testar a atualização sobre uma instalação com dados reais, não só instalação limpa. Como a versão atual não oferece exportação na interface, fazer uma cópia do banco antes do teste.
