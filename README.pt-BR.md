# Exemplo de Relatórios e Painéis no Salesforce

> Read in English: [README.md](README.md)

Projeto Salesforce DX com pastas de relatórios, relatórios, painéis e os campos personalizados de que eles dependem, além de scripts PowerShell que geram o XML dos relatórios e painéis em lote.

## Problema

A gerência de vendas e o time de finanças não tinham uma visão comum do processo de onboarding de clientes:

- A gerência de vendas não via quantas contas novas estavam paradas em cada etapa do onboarding, quais registros estavam com dados faltando nem quais contas tinham falhado na integração com o ERP.
- O time de finanças não tinha uma lista consolidada das solicitações de análise pendentes, de quem pediu, de quem resolveu e de quantas foram aprovadas ou reprovadas.
- Montar dezenas de relatórios à mão no criador de relatórios, com as mesmas colunas e filtros, era lento e gerava resultados inconsistentes.

## Solução

- **2 pastas de relatórios**: `SalesManager` e `Finance`.
- **21 relatórios** sobre os tipos de relatório padrão `AccountList` e `CaseList`.
- **2 painéis** (`SalesManagerDashboards/SalesManager` e `FinanceDashboards/Finance`) com indicadores, gráficos de barras, rosca e linha, uma tabela e um filtro **Period** comum (hoje, esta semana, este mês, mês passado).
- **Geradores em PowerShell** que declaram cada relatório ou componente de painel em uma linha e gravam o XML em lote, para manter o conjunto consistente e poder reconstruí-lo a qualquer momento.
- **19 campos personalizados** em Account e Case, dois grupos públicos para o compartilhamento das pastas e um conjunto de permissões que dá acesso aos campos.

## Estrutura

```
force-app/main/default/
├── dashboards/        2 pastas de painéis, 2 painéis
├── groups/            FinanceTeam, SalesManagement (compartilhamento das pastas)
├── objects/
│   ├── Account/fields/  17 campos personalizados
│   └── Case/fields/     2 campos personalizados
├── permissionsets/    ReportsDashboardsSampleAccess
└── reports/           2 pastas de relatórios, 21 relatórios
manifest/package.xml   todos os componentes acima
scripts/               geradores em PowerShell
```

### Relatórios da pasta `SalesManager`

| Relatório | Tipo | Finalidade |
| --- | --- | --- |
| `AllSalesAccounts` | Conta | Base completa de contas com colunas de onboarding, compra e integração, agrupada por conta. |
| `AllActiveAccounts` | Conta | Contas com o campo Tax Incentive Active marcado. |
| `AllInactiveAccounts` | Conta | Contas com o campo Tax Incentive Active desmarcado. |
| `AccountsByOwnerAndPurchaseStatus` | Conta | Contas agrupadas por proprietário e status de compra. |
| `AccountsWithIncompleteData` | Conta | Contas com campos de onboarding e de integração ainda em branco. |
| `AccountsWithIntegrationErrors` | Conta | Contas com mensagem de erro da integração com o ERP. |
| `AccountsByOnboardingStage` | Conta | Contas agrupadas pela etapa do onboarding. |
| `AccountsPendingFinanceReview` | Conta | Contas cuja análise de crédito está em curso. |
| `AccountsCreatedByDay` | Conta | Contas agrupadas pela data de criação. |
| `FinanceCasesByAccount` | Caso | Casos marcados como solicitação ao time de finanças, agrupados por conta. |
| `PendingFinanceRequests` | Caso | Casos marcados como solicitação ao time de finanças, com dados da conta, agrupados por conta. |

### Relatórios da pasta `Finance`

| Relatório | Tipo | Finalidade |
| --- | --- | --- |
| `AllAccounts` | Conta | Base completa de contas com colunas de onboarding, compra e integração, agrupada por conta. |
| `AccountsInFinanceReview` | Conta | Contas com análise de crédito em curso ou aprovada parcialmente. |
| `AllFinanceCases` | Caso | Todos os casos de análise de crédito do onboarding, agrupados por conta. |
| `OpenFinanceCases` | Caso | Casos de análise de crédito que ainda não foram fechados. |
| `ApprovedFinanceCases` | Caso | Casos de análise de crédito com status Approved. |
| `RejectedFinanceCases` | Caso | Casos de análise de crédito com status Rejected. |
| `RequestsByUser` | Caso | Quantidade de casos de análise de crédito por solicitante. |
| `ResolvedCasesByUser` | Caso | Quantidade de casos de análise de crédito fechados por proprietário do caso. |
| `FinanceCasesByType` | Caso | Casos de análise de crédito agrupados pelo tipo do caso. |
| `OpenFinanceCasesList` | Caso | Lista simples dos casos de análise de crédito ainda não fechados. |

### Painéis

| Painel | Componentes |
| --- | --- |
| `SalesManagerDashboards/SalesManager` | 6 indicadores (quantidade de contas, com incentivo ativo, sem incentivo ativo, registros com dados faltando, falhas de integração, pedidos de análise de crédito), gráfico de barras por proprietário e status de compra, rosca por etapa do onboarding e linha com a evolução diária de novas contas. |
| `FinanceDashboards/Finance` | 6 indicadores (quantidade de contas, contas aguardando análise de crédito, quantidade de casos, casos ainda não fechados, casos com status Approved, casos com status Rejected), barras por solicitante e por proprietário que fechou o caso, rosca por tipo de caso e tabela com os casos ainda não fechados. |

### Scripts

| Script | O que faz |
| --- | --- |
| `scripts/generate-reports.ps1` | Grava as duas pastas e os 21 relatórios a partir de declarações de uma linha (colunas, filtros, agrupamentos, rótulos). |
| `scripts/generate-dashboards.ps1` | Grava as duas pastas e os dois painéis numa grade de 12 colunas, a partir de funções para indicador, gráfico e tabela. |
| `scripts/configure-dashboard-report-groupings.ps1` | Transforma os relatórios usados pelos indicadores em relatórios de resumo agrupados pelo nome da conta. Pode ser executado mais de uma vez. |

Cada script aceita o parâmetro opcional `-TargetOrg <alias>`, que implanta os arquivos gerados com o Salesforce CLI.

## Como implantar

Pré-requisitos: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) e uma org autenticada (`sf org login web --alias <alias>`).

```bash
sf project deploy start --manifest manifest/package.xml --target-org <alias>
sf org assign permset --name ReportsDashboardsSampleAccess --target-org <alias>
```

Para reconstruir o XML antes de implantar (Windows PowerShell 5.1 ou PowerShell 7):

```powershell
.\scripts\generate-reports.ps1
.\scripts\generate-dashboards.ps1
# ou gerar e implantar de uma vez
.\scripts\generate-reports.ps1 -TargetOrg <alias>
.\scripts\generate-dashboards.ps1 -TargetOrg <alias>
```

## Observações

- **Valores de lista de opções do Caso.** Os relatórios de casos filtram os valores `Onboarding Finance Review` e `Onboarding Finance Re-Review` do campo padrão `Type` e os valores `Approved` e `Rejected` do campo `Status`. O projeto não sobrescreve os conjuntos de valores padrão da org; inclua esses valores em Configuração para que os relatórios tragam dados.
- **Painéis dinâmicos.** Os dois painéis rodam como o usuário conectado (`LoggedInUser`), por isso o metadado não guarda proprietário nem usuário de execução. Cada edição tem um limite de painéis dinâmicos; se ele for atingido, troque `dashboardType` para `SpecifiedUser` e defina o usuário de execução em Configuração depois da implantação.
- **Acesso aos campos.** Campos implantados pela Metadata API chegam sem segurança em nível de campo. Atribua o conjunto de permissões `ReportsDashboardsSampleAccess` para que os usuários vejam as colunas. Se a implantação dos relatórios falhar com erro de coluna inválida, implante primeiro os campos e o conjunto de permissões, atribua-o a você e depois implante os relatórios e painéis.
- **Compartilhamento das pastas.** As pastas são compartilhadas com os grupos públicos `FinanceTeam` e `SalesManagement`. Inclua usuários ou papéis nesses grupos depois da implantação.
- **Critério de conta ativa.** `AllActiveAccounts` e `AllInactiveAccounts` separam as contas pela caixa de seleção `TaxIncentiveActive__c`. Se preferir um critério baseado em compras, troque o filtro em `generate-reports.ps1` para `ACCOUNT.DaysSinceLastPurchase__c` e gere de novo.
- **Prefixo das colunas.** A maioria dos relatórios versionados referencia os campos como `Account.Field__c` e `Case.Field__c`; os geradores gravam `ACCOUNT.Field__c` e `CASE.Field__c`. O Salesforce aceita as duas formas.

## Licença

[MIT](LICENSE)
