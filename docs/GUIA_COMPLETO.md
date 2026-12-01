# Guia Completo do Projeto: Gerenciador_AD (Permissões NTFS + Active Directory)

> **Para quem é este documento?**
> * **Para quem quer aprender o projeto do zero:** explicado passo a passo, como uma receita, detalhando cada tecnologia, conceito e comando utilizado.
> * **Para a equipe da empresa (TI / HelpDesk / Infra):** documentação técnica de arquitetura, regras de negócio, segurança, auditoria e deploy.
> * **Para portfólio técnico:** visão clara do problema resolvido, decisões de engenharia e boas práticas aplicadas em ambiente corporativo Windows.

---

## Sumário

1. [Visão Geral: O Problema e a Solução](#1-visão-geral-o-problema-e-a-solução)
2. [Os Ingredientes: Conceitos Fundamentais](#2-os-ingredientes-conceitos-fundamentais)
   - [O que é PowerShell?](#21-o-que-é-powershell)
   - [O que é WPF e XAML?](#22-o-que-é-wpf-e-xaml)
   - [O que é Active Directory (AD)?](#23-o-que-é-active-directory-ad)
   - [O que é NTFS, ACL, Herança e Escopo?](#24-o-que-é-ntfs-acl-herança-e-escopo)
   - [O que é JSON e `icacls`?](#25-o-que-é-json-e-icacls)
3. [Arquitetura do Projeto (O Mapa da Cozinha)](#3-arquitetura-do-projeto-o-mapa-da-cozinha)
4. [Modo de Preparo: Como o Sistema Funciona Passo a Passo](#4-modo-de-preparo-como-o-sistema-funciona-passo-a-passo)
   - [Passo 1: A Ignição (`Main.ps1` e `AppConfig.ps1`)](#passo-1-a-ignição-mainps1-e-appconfigps1)
   - [Passo 2: Mapeando a Identidade no AD (`ActiveDirectoryService.ps1`)](#passo-2-mapeando-a-identidade-no-ad-activedirectoryserviceps1)
   - [Passo 3: Caminhos, Atalhos e Raiz Automática (`DirectoryService.ps1`)](#passo-3-caminhos-atalhos-e-raiz-automática-directoryserviceps1)
   - [Passo 4: O Cérebro das Permissões (`PermissionService.ps1`)](#passo-4-o-cérebro-das-permissões-permissionserviceps1)
   - [Passo 5: Rede de Segurança — Backup e Restauração (`BackupService.ps1`)](#passo-5-rede-de-segurança--backup-e-restauração-backupserviceps1)
   - [Passo 6: Auditoria e Concorrência Segura (`AuditService.ps1`)](#passo-6-auditoria-e-concorrência-segura-auditserviceps1)
   - [Passo 7: Interface Gráfica e Multithreading (`GerenciadorAD.xaml` e `MainController.ps1`)](#passo-7-interface-gráfica-e-multithreading-gerenciadoradxaml-e-maincontrollerps1)
   - [Passo 8: Ferramentas de Engenharia, Debug e Deploy (`src/dev/`)](#passo-8-ferramentas-de-engenharia-debug-e-deploy-srcdev)
5. [Cola de Referência: Comandos Mais Importantes](#5-cola-de-referência-comandos-mais-importantes)
6. [Roteiro Prático para Estudar e Testar](#6-roteiro-prático-para-estudar-e-testar)

---

## 1. Visão Geral: O Problema e a Solução

### O Problema no Dia a Dia Corporativo
Em empresas que utilizam servidores de arquivos Windows (File Server) integrados ao Active Directory, liberar acesso de um colaborador a uma pasta profunda — como `\\servidor\EMPRESA\SETOR\ANO\CONTAS` — manualmente pelas *Configurações de Segurança Avançadas* do Windows traz vários riscos e gargalos:

1. **Processo lento e repetitivo:** é preciso liberar permissão de passagem (*Somente esta pasta*) em cada pasta intermediária e a permissão final na pasta destino.
2. **Risco de vazamento de acesso:** esquecer de mudar o escopo de uma pasta intermediária para *Somente esta pasta* faz a permissão vazar para todas as subpastas irmãs.
3. **Risco de sobrescrever acessos existentes:** dar permissão de leitura onde o usuário já tinha acesso de modificação (por um grupo do AD, por exemplo) ou quebrar heranças sem perceber.
4. **Falta de rollback e rastreabilidade:** se algo der errado, desfazer manualmente é demorado e difícil de auditar.

### A Solução: `Gerenciador_AD`
O **Gerenciador_AD** é uma aplicação desktop nativa para Windows, construída em **PowerShell 5.1 + WPF/XAML**, que automatiza todo o ciclo de gestão de acessos NTFS com foco em **segurança operacional**:

* **Diagnóstico completo de identidade:** considera permissões individuais, grupos diretos, **grupos aninhados** (*nested groups*), *Primary Group* e *Well-Known SIDs*.
* **Simulação obrigatória:** mostra exatamente o que será mantido ou alterado em cada nível da árvore antes de tocar em qualquer pasta.
* **Regra de ouro:** **nunca reduz** uma permissão superior já existente e **nunca altera** grupos do AD ou regras `Deny` automaticamente.
* **Backup cirúrgico automático:** antes de aplicar qualquer mudança, salva as ACLs exatas das pastas afetadas via `icacls /save` com manifesto JSON, permitindo **reversão em 1 clique**.
* **Auditoria concorrente:** grava um log JSON individual por operação (*Antes / Depois*, operador, estação, data/hora), permitindo que vários técnicos usem a ferramenta simultaneamente na rede.
* **Zero dependências de instalação:** roda diretamente a partir de um compartilhamento de rede usando recursos nativos do Windows + RSAT.

---

## 2. Conceitos Fundamentais:

Antes de entrar no código, vamos entender cada tecnologia que compõe o projeto.

### 2.1. O que é PowerShell?
O **PowerShell** é a linguagem de automação e shell oficial da Microsoft para Windows, construída sobre a plataforma **.NET Framework**.

* **Diferença para o antigo CMD (Prompt de Comando):** o CMD trabalha apenas com **texto puro**. O PowerShell trabalha com **objetos .NET** estruturados (com propriedades e métodos). Quando você busca um usuário ou lê uma pasta, o PowerShell devolve um objeto completo que você pode inspecionar, filtrar e manipular com precisão.
* **Padrão `Verbo-Substantivo` (Cmdlets):** os comandos nativos seguem sempre essa estrutura intuitiva, como `Get-Acl` (obter ACL), `Set-Acl` (aplicar ACL), `Get-ADUser` (obter usuário do AD), `New-Item` (criar item).
* **Pipeline (`|`):** permite passar o resultado (objetos) de um comando diretamente para o próximo. Exemplo:
  ```powershell
  Get-ChildItem | Where-Object { $_.Name -like "*.json" } | Sort-Object Name -Descending
  ```
* **Acesso direto ao .NET:** como roda em cima do .NET, o PowerShell pode instanciar qualquer classe do Windows — desde interfaces gráficas (`PresentationFramework`) até estruturas de alta performance (`HashSet`, `List`, `Runspaces`).

---

### 2.2. O que é WPF e XAML?
Para criar a interface gráfica (janelas, abas, botões, tabelas e tela de carregamento), o projeto usa **WPF** com **XAML**:

* **WPF (Windows Presentation Foundation):** é o motor gráfico moderno do .NET para criar aplicativos desktop Windows. Ele cuida de renderizar botões, grids, cores, fontes, eventos de clique e responsividade.
* **XAML (eXtensible Application Markup Language):** é uma linguagem de marcação baseada em XML (muito parecida com o **HTML** da web) usada para **descrever o visual da tela**.
  * No projeto, o arquivo `src\ui\GerenciadorAD.xaml` desenha toda a interface (as 5 abas, campos de texto, `DataGrid` e `LoadingOverlay`).
  * O arquivo `src\ui\MainController.ps1` carrega esse `.xaml` na memória e dá "vida" aos botões e tabelas.
* **Por que separar XAML e PowerShell?** Mantém o código organizado (princípio de separação de responsabilidades): para mudar uma cor, tamanho de coluna ou texto de botão, você mexe apenas no `.xaml`, sem risco de quebrar a lógica de permissões.

---

### 2.3. O que é Active Directory (AD)?
O **Active Directory (AD)** é o serviço de diretório central da Microsoft usado por empresas para gerenciar **identidades e acessos** em uma rede corporativa (Domínio).

Principais conceitos do AD usados no projeto:

| Conceito | O que é? | Como aparece no projeto |
| :--- | :--- | :--- |
| **Domain Controller (DC)** | O servidor que guarda o banco de dados do AD e autentica usuários. | Descoberto automaticamente via `Get-ADDomainController -Discover`. |
| **RSAT (Módulo `ActiveDirectory`)** | Pacote de ferramentas administrativas da Microsoft que habilita os comandos `Get-ADUser`, `Get-ADGroup`, etc. | Verificado na inicialização em `Test-ADEnvironment`. |
| **SamAccountName** | O login curto do usuário na rede (ex.: `joao.silva`). | Usado nas buscas e para montar a conta `DOMINIO\joao.silva`. |
| **SID (Security Identifier)** | O "CPF interno" único e imutável de cada usuário ou grupo no Windows (ex.: `S-1-5-21-...-1104`). | As ACLs do Windows guardam SIDs por baixo dos panos. O sistema compara tudo por SID para evitar erros de tradução de nome. |
| **Grupos Aninhados (*Nested Groups*)** | Quando o Usuário A está no Grupo X, e o Grupo X está dentro do Grupo Y. O Usuário A herda as permissões do Grupo Y! | Resolvido com uma única consulta LDAP recursiva (`1.2.840.113556.1.4.1941`). |
| **Primary Group** | Todo usuário do AD tem um grupo primário (geralmente *Domain Users*, ID `513`). Por padrão, o AD **não** lista o grupo primário na propriedade `memberOf`. | Calculado manualmente concatenando `$domain.DomainSID.Value + "-" + $ADUser.PrimaryGroupID`. |
| **Well-Known SIDs** | SIDs universais que todo usuário autenticado no domínio recebe automaticamente do Windows: `S-1-5-11` (*Authenticated Users*), `S-1-1-0` (*Everyone*) e `S-1-5-32-545` (*BUILTIN\Users*). | Incluídos no conjunto de SIDs do usuário para que o diagnóstico de acesso efetivo seja 100% fiel ao que o Windows enxerga. |

---

### 2.4. O que é NTFS, ACL, Herança e Escopo?
* **NTFS (New Technology File System):** é o sistema de arquivos padrão do Windows. Um dos seus maiores recursos é o controle granular de segurança por pasta e arquivo.
* **ACL (Access Control List):** é a "lista de segurança" anexada a cada pasta ou arquivo. Ela contém várias regras individuais chamadas **ACEs** (*Access Control Entries*).
* **Allow vs. Deny:** cada regra pode **Permitir** (`Allow`) ou **Negar** (`Deny`). No Windows, **`Deny` sempre vence `Allow`**. Por isso o sistema detecta regras `Deny`, alerta o operador em vermelho e não tenta sobrescrevê-las automaticamente.
* **Níveis de Permissão (Hierarquia no projeto):**
  1. `ListDirectory` (*Listar Conteúdo*) — Rank 1
  2. `ReadAndExecute` (*Ler e Executar*) — Rank 2
  3. `Modify` (*Modificar*: ler, criar, editar e excluir) — Rank 3
  4. `FullControl` (*Controle Total*: inclui alterar permissões e proprietário) — Rank 4
* **Herança (*Inheritance*) e Escopo:**
  * Por padrão, uma subpasta **herda** as permissões da pasta pai.
  * Quando um administrador desativa essa herança na pasta, chamamos de **Herança Quebrada / Protegida** (`AreAccessRulesProtected = $true`).
  * **Escopo (`InheritanceFlags`):** define até onde uma regra se propaga:
    * `ContainerInherit, ObjectInherit` = **"Esta pasta, subpastas e arquivos"** (a regra desce para tudo dentro da pasta).
    * `None` = **"Somente esta pasta"** (a regra vale apenas naquela pasta específica, sem vazar para subpastas).
* **O conceito de Travessia (*Traverse*):**
  Imagine que o usuário precisa acessar `EMPRESA1\FINANCEIRO\Contas`, mas não tem acesso à pasta `EMPRESA1` nem à `FINANCEIRO`. Para conseguir abrir `Contas`, o Windows precisa que ele consiga "atravessar" `EMPRESA1` e `FINANCEIRO`.
  * A solução segura: dar `ReadAndExecute` com escopo `None` (**Somente esta pasta**) nas pastas intermediárias (`EMPRESA1` e `FINANCEIRO`), e dar a permissão desejada (ex.: `Modify` com subpastas) apenas na pasta destino (`Contas`). Assim, ele consegue chegar lá sem ver o conteúdo das outras pastas irmãs!

---

### 2.5. O que é JSON e `icacls`?
* **JSON (JavaScript Object Notation):** formato de texto leve e estruturado (chave/valor) usado universalmente para guardar dados. No projeto, usamos JSON para:
  * `backup\ACLs\<timestamp>_<usuario>\manifest.json` (índice de cada backup e status de restauração).
  * `logs\<timestamp>_<operador>_<usuario>.json` (auditoria completa de cada operação).
* **`icacls`:** utilitário oficial em linha de comando do Windows para gerenciar ACLs. Enquanto o PowerShell (`Get-Acl`/`Set-Acl`) é excelente para analisar e adicionar regras pontuais, o `icacls /save` e `icacls /restore` são o padrão-ouro para **backup e restauração exata** de ACLs (preservando metadados de proteção de herança e SDDL sem efeitos colaterais).

---

## 3. Arquitetura do Projeto

O projeto segue uma **arquitetura em camadas**, separando entrada, configuração, regras de negócio (serviços), interface gráfica e ferramentas de engenharia:

```text
Gerenciador_NTFS/
├── Main.ps1                            # Ponto de entrada único (elevação, carregamento, roteamento GUI vs CLI)
├── src/
│   ├── config/
│   │   └── AppConfig.ps1               # Configurações globais (versão, servidor base padrão, pastas de dados)
│   ├── services/                       # Camada de Negócio (funções puras e reutilizáveis pela GUI e pela CLI)
│   │   ├── ActiveDirectoryService.ps1  # Conexão DC, busca de usuários, grupos aninhados e SIDs
│   │   ├── DirectoryService.ps1        # Atalhos de caminho, cálculo da raiz automática e cadeia de pastas
│   │   ├── PermissionService.ps1       # Diagnóstico de ACL, simulação, aplicação e análise de estrutura
│   │   ├── BackupService.ps1           # Backup cirúrgico (icacls /save), manifest.json e restauração
│   │   └── AuditService.ps1            # Logs individuais por operação em JSON
│   ├── ui/                             # Camada de Apresentação (Desktop WPF)
│   │   ├── GerenciadorAD.xaml          # Desenho visual da janela, 5 abas, grids e overlay de loading
│   │   └── MainController.ps1          # Eventos, estado da sessão e motor assíncrono (Runspaces)
│   └── dev/                            # Ferramentas de Desenvolvimento, Diagnóstico e Deploy
│       ├── DevCli.ps1                  # Console de diagnóstico técnico (Main.ps1 -Dev)
│       ├── UpdateSystem.ps1            # Script de deploy seguro para o servidor de produção
│       └── MakeLnk.ps1                 # Gerador de atalho .lnk com elevação automática
├── backup/ACLs/                        # Backups versionados (manifest.json + acl_01.txt, acl_02.txt...)
├── logs/                               # Logs de auditoria (1 arquivo JSON por operação)
└── docs/
    └── GUIA_COMPLETO.md                # Este documento
```

### Fluxo Ponta a Ponta da Aplicação

```mermaid
flowchart TD
    A["Main.ps1 (Ponto de Entrada)"] --> B{"Privilégio Admin<br/>+ Conexão AD OK?"}
    B -- Não --> X["Exibe Erro e Encerra"]
    B -- Sim --> C{"Flag -Dev?"}
    C -- Sim --> D["DevCli.ps1 (Terminal de Diagnóstico)"]
    C -- Não --> E["MainController.ps1 + GerenciadorAD.xaml"]

    E --> F["Runspace Assíncrono + LoadingOverlay"]
    F --> G["ActiveDirectoryService<br/>(Usuário + Grupos Aninhados + SIDs)"]
    F --> H["DirectoryService<br/>(Atalho -> Raiz Automática -> Cadeia)"]
    G & H --> I["PermissionService<br/>(Simulação por Rank, Escopo e Deny)"]
    I --> J["Operador revisa e confirma"]
    J --> K["BackupService<br/>(icacls /save + manifest.json)"]
    K -- "Sucesso obrigatório" --> L["PermissionService<br/>(Set-Acl + Verificação Depois)"]
    L --> M["AuditService<br/>(Grava JSON individual em logs/)"]
```

---

## 4. Modo de Preparo: Como o Sistema Funciona Passo a Passo

Agora vamos abrir cada arquivo da "receita" e entender **exatamente** como ele funciona e quais comandos são usados.

---

### Passo 1: A Ignição (`Main.ps1` e `AppConfig.ps1`)

Quando o técnico clica no atalho ou executa `.\Main.ps1`, 4 coisas acontecem em sequência:

#### 1.1. Requisitos e Parâmetros (`Main.ps1`)
```powershell
#Requires -Version 5.1
param(
    [switch]$Dev,
    [string]$Usuario,
    [string]$Destino,
    [ValidateSet("Modify", "ReadAndExecute", "ListDirectory")]
    [string]$Permissao = "Modify",
    [ValidateSet("ContainerInherit, ObjectInherit", "None")]
    [string]$Escopo = "ContainerInherit, ObjectInherit",
    [switch]$VerboseAcl
)
```
* `#Requires -Version 5.1`: impede que o script rode em versões antigas do PowerShell que não suportam os recursos usados.
* `param(...)`: define os argumentos de linha de comando. `[switch]` é uma flag booleana (`-Dev`, `-VerboseAcl`), e `[ValidateSet(...)]` trava os valores aceitos, evitando erros de digitação.
* `$BaseDir = Split-Path -Parent $MyInvocation.MyCommand.Path`: descobre automaticamente a pasta onde o `Main.ps1` está salvo — assim o projeto funciona em qualquer máquina ou pasta de rede sem caminhos fixos (*hardcoded*).

#### 1.2. Verificação de Administrador
```powershell
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
```
* Usa classes de segurança do .NET para perguntar ao Windows: *"o processo atual está rodando elevado como Administrador?"*.
* **Por que isso é obrigatório na GUI?** Porque o `icacls /save` e `icacls /restore` exigem os privilégios `SeBackupPrivilege` e `SeRestorePrivilege`. Sem elevação, o backup falharia. No modo `-Dev` (que é somente leitura), ele apenas exibe um aviso amarelo e continua.

#### 1.3. Carregamento de Camadas (*Dot-Sourcing*)
```powershell
. "$BaseDir\src\config\AppConfig.ps1"
. "$BaseDir\src\services\ActiveDirectoryService.ps1"
...
```
* O ponto (`.`) antes do caminho chama-se **dot-sourcing**. Em PowerShell, rodar um script normalmente executa-o em um escopo isolado (suas funções somem ao terminar). Com o `.`, todas as funções daquele arquivo passam a existir na memória do `Main.ps1`.
* Em seguida, `Get-AppConfig -BaseDir $BaseDir` (de `AppConfig.ps1`) retorna um objeto `[PSCustomObject]` com a versão (`2.0.0`), o `ServidorBasePadrao` (`\\servidor\compartilhamento`), e já cria automaticamente as pastas `backup\ACLs` e `logs` caso ainda não existam (`New-Item -ItemType Directory -Force`).

#### 1.4. Roteamento: CLI ou GUI
* Valida o AD com `Test-ADEnvironment`. Se falhar, mostra um `MessageBox` (ou erro no terminal em `-Dev`) e encerra com `exit 1`.
* Se `-Dev` foi passado, carrega `DevCli.ps1`. Caso contrário, carrega as bibliotecas gráficas do .NET:
  ```powershell
  Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
  ```
  e chama `Start-MainController` para abrir a janela WPF.

---

### Passo 2: Mapeando a Identidade no AD (`ActiveDirectoryService.ps1`)

Este serviço resolve três tarefas críticas:

#### 2.1. Validar o ambiente (`Test-ADEnvironment`)
* `Get-Module -ListAvailable -Name ActiveDirectory`: checa se o RSAT está instalado.
* `Import-Module ActiveDirectory -ErrorAction Stop`: carrega o módulo. O `-ErrorAction Stop` é essencial no PowerShell para garantir que qualquer erro caia dentro do bloco `catch`.
* `Get-ADDomainController -Discover`: localiza um Domain Controller ativo na rede e captura seu `HostName` e o `NetBIOSName` do domínio.

#### 2.2. Pesquisar usuários (`Search-ADUsers`)
```powershell
$limpo = $Termo.Trim().Replace("'", "''")
$filtro = "SamAccountName -like '*$limpo*' -or Name -like '*$limpo*'"
$usuarios = @(Get-ADUser -Filter $filtro -Properties DisplayName, Enabled, PrimaryGroupID, Department | Sort-Object Name)
```
* `Replace("'", "''")`: sanitiza aspas simples para evitar quebra do filtro (uma proteção similar a evitar SQL Injection).
* `@(...)`: garante que o retorno seja sempre um **array** (mesmo que encontre apenas 0 ou 1 usuário — uma boa prática clássica no PowerShell).
* Monta objetos limpos com `TextoExibicao` já formatado (`Nome | Login | Departamento | Status`) para popular o `ComboBox` da tela.

#### 2.3. Construir o Contexto Completo de SIDs (`Get-ADUserIdentityContext`)
Esta é uma das funções mais inteligentes do projeto. Para saber qual acesso um usuário **realmente tem** em uma pasta, não basta olhar o nome dele — é preciso saber **todos os SIDs** que representam ele no token de segurança do Windows:

```powershell
$domain = Get-ADDomain
$primaryGroupSID = "$($domain.DomainSID.Value)-$($ADUser.PrimaryGroupID)"
$grupos = @(Get-ADGroup -LDAPFilter "(member:1.2.840.113556.1.4.1941:=$($ADUser.DistinguishedName))" | Sort-Object Name)
```
* **A mágica do OID `1.2.840.113556.1.4.1941`:** esse número é uma regra oficial da Microsoft chamada `LDAP_MATCHING_RULE_IN_CHAIN`. Ela pede para o próprio Domain Controller resolver toda a árvore de **grupos aninhados** (grupo dentro de grupo dentro de grupo) em uma única consulta rápida!
* **Primary Group:** soma o SID do domínio com o `PrimaryGroupID` (ex.: `513` = *Domain Users*), que o LDAP normal não retorna em `member`.
* **`HashSet[string]`:** todos os SIDs (do usuário, do grupo primário, de todos os grupos aninhados e dos 3 *Well-Known SIDs* `S-1-5-11`, `S-1-1-0`, `S-1-5-32-545`) são guardados em um `[System.Collections.Generic.HashSet[string]]`.
  * **Por que `HashSet` e não um array comum?** Porque verificar `$sidSet.Contains($sid)` em um `HashSet` tem tempo constante ($O(1)$), tornando a leitura de ACLs com centenas de regras praticamente instantânea.

---

### Passo 3: Caminhos, Atalhos e Raiz Automática (`DirectoryService.ps1`)

Para agilizar o trabalho do HelpDesk e evitar alterações perigosas na raiz do servidor:

1. **`Resolve-DirectoryInput`:**
   * Usa expressões regulares (`-match '^\\\\'` para caminhos UNC de rede ou `'^[a-zA-Z]:\\'` para drives locais).
   * Se o operador digitar apenas `\EMPRESA\SETOR\CONTAS`, a função junta automaticamente com o `ServidorBasePadrao` usando `Join-Path`, virando `\\servidor\EMPRESA\SETOR\CONTAS`.
2. **`Get-AutoRootPath` (Raiz Automática):**
   * Calcula onde começa a cadeia de permissões: **na primeira pasta abaixo do compartilhamento** (ex.: `\\servidor\EMPRESA`).
   * **Por quê?** Assim o operador só precisa informar a pasta destino, e a ferramenta **nunca mexe** na ACL raiz do compartilhamento (`\\servidor`), evitando impacto global na empresa.
3. **`Get-DirectoryChain`:**
   * Quebra o caminho relativo por `\` (`-split '\\'`) e devolve a lista ordenada de todas as pastas da raiz automática até o destino:
     1. `\\servidor\EMPRESA` *(Caminho)*
     2. `\\servidor\EMPRESA\SETOR` *(Caminho)*
     3. `\\servidor\EMPRESA\SETOR\CONTAS` *(Destino)*

---

### Passo 4: O Cérebro das Permissões (`PermissionService.ps1`)

Aqui vivem as regras de negócio que tornam a ferramenta segura.

#### 4.1. Sistema de Ranks
As permissões são convertidas em números para facilitar comparações ("o que o usuário já tem é maior ou igual ao que foi pedido?"):
* `4` = `FullControl` (*Controle Total*)
* `3` = `Modify` (*Modificar*)
* `2` = `ReadAndExecute` (*Ler e Executar*)
* `1` = `ListDirectory` (*Listar Conteúdo*)
* `0` = Sem acesso

#### 4.2. Diagnóstico Preciso por SID (`Get-FolderUserPermissions`)
```powershell
$acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
$regrasAcl = $acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])
```
* **Detalhe importante (`-LiteralPath`):** sempre usamos `-LiteralPath` em vez de `-Path` porque nomes de pastas corporativas podem conter colchetes `[2026]` ou caracteres especiais que `-Path` interpreta como curingas.
* **Por que ler como `[SecurityIdentifier]`?** O padrão `$acl.Access` tenta traduzir cada SID para `DOMINIO\Nome` pela rede. Em threads em segundo plano ou com contas órfãs (ex-funcionários), essa tradução pode falhar. Lendo direto como `SecurityIdentifier`, comparamos SID com SID diretamente no `HashSet` do usuário — 100% confiável e muito mais rápido!
* **Operador bitwise `-band` (AND bit a bit):**
  ```powershell
  if (($rights -band $flagModify) -eq $flagModify) { $rank = 3 }
  ```
  No NTFS, `FileSystemRights` é uma máscara de bits (uma permissão como `Modify` é a soma de vários bits menores: ler, gravar, excluir, etc.). Usar `-band` garante que detectamos `Modify` mesmo quando a pasta tem flags extras combinadas (como `Synchronize`).
* **Dois rankings separados:** a função calcula separadamente:
  * `MaxRankEstaPasta`: maior acesso que se aplica **nesta pasta** (`PropagationFlags -ne InheritOnly`).
  * `MaxRankComHeranca`: maior acesso que se aplica **nesta pasta E desce para subpastas e arquivos** (`ContainerInherit` + `ObjectInherit`).

#### 4.3. Motor de Decisão da Simulação (`Invoke-PermissionSimulation`)
Para cada pasta da cadeia, o sistema decide um `CodigoAcao`:

| Situação Encontrada | `CodigoAcao` | O que o sistema faz? |
| :--- | :--- | :--- |
| Erro ao ler ACL (sem acesso/rede) | `ERRO` | Sinaliza erro; não altera. |
| Existe regra `Deny` aplicável ao usuário | `ALERTA_DENY` | Alerta em destaque; **nunca altera automaticamente**. |
| **Pasta Intermediária** já tem `Rank >= 2` (`ReadAndExecute`+) | `MANTER` | Preserva como está. |
| **Pasta Intermediária** tem `Rank < 2` | `ADD_TRAVERSE` | Programa adicionar `ReadAndExecute` com escopo `None` (*Somente esta pasta*). |
| **Pasta Destino** já tem acesso >= desejado no escopo desejado | `MANTER` | Preserva (nunca reduz permissão!). |
| **Pasta Destino** já tem acesso na pasta, mas escopo é `None` e técnico pediu *Com subpastas* | `APPLY_TARGET` (`SubstituirNone = $true`) | Promove o escopo: remove apenas a regra explícita individual `None` do usuário e aplica a nova regra com herança. |
| **Pasta Destino** precisa do novo acesso | `APPLY_TARGET` | Programa adicionar a permissão e escopo escolhidos. |

#### 4.4. Aplicação Real (`Invoke-ApplyPermissions`)
Somente para os itens marcados como `ADD_TRAVERSE` ou `APPLY_TARGET`:
1. Lê a ACL atual com `Get-Acl -LiteralPath`.
2. Se `SubstituirNone` for verdadeiro, remove **apenas** a regra explícita (`IsInherited -eq $false`), `Allow`, escopo `None` que pertença ao `UserSID` do usuário selecionado (preservando todos os grupos e regras herdadas).
3. Cria a nova regra .NET:
   ```powershell
   $novaRegra = New-Object System.Security.AccessControl.FileSystemAccessRule(
       $UserContext.ContaCompleta,
       $item.PermissaoAplicar,
       $item.EscopoAplicar,
       "None",
       "Allow"
   )
   $acl.AddAccessRule($novaRegra)
   Set-Acl -LiteralPath $item.CaminhoCompleto -AclObject $acl -ErrorAction Stop
   ```
4. Reexecuta `Get-FolderUserPermissions` logo após o `Set-Acl` para registrar no log o estado real **"Depois"**!

---

### Passo 5: Rede de Segurança — Backup e Restauração (`BackupService.ps1`)

Antes de executar **qualquer** `Set-Acl`, o controlador chama `New-AclBackup`. Se o backup falhar por qualquer motivo, a aplicação é **abortada imediatamente**.

#### 5.1. Backup Cirúrgico (`New-AclBackup`)
* Filtra apenas as pastas que realmente sofrerão alteração (`ADD_TRAVERSE` ou `APPLY_TARGET`).
* Cria uma pasta única em `backup\ACLs\YYYYMMDD_HHMMSS_usuario\`.
* Para cada pasta, executa:
  ```powershell
  $saida = & icacls $caminho /save $arquivoAcl /c 2>&1
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $arquivoAcl)) { ... }
  ```
  * `&`: operador de chamada para executar programas externos (`icacls.exe`).
  * `/save`: salva o descritor de segurança (SDDL) exato da pasta em um arquivo texto (`acl_01.txt`, `acl_02.txt`...).
  * `/c`: continua mesmo em avisos menores, retornando o resultado em `$LASTEXITCODE`.
  * `2>&1`: redireciona mensagens de erro (`stderr`) para a mesma variável `$saida`, para podermos exibir o erro real ao técnico se algo falhar.
* Grava `manifest.json` com data/hora, operador, estação, usuário alvo, lista ordenada de pastas, **pasta pai** de cada item e `Restaurado = $false`.

#### 5.2. Restauração (`Restore-AclBackup`)
```powershell
$saida = & icacls $it.PastaPai /restore $arquivoAcl /c 2>&1
```
* **Pulo do gato do `icacls /restore`:** quando o `icacls /save` salva a ACL de `C:\A\B\Pasta`, ele grava dentro do arquivo apenas o nome relativo `Pasta`. Por isso, na hora de restaurar, o comando `/restore` precisa receber a **pasta pai** (`C:\A\B`), e não o caminho completo da pasta! O `manifest.json` já guarda `$it.PastaPai` pronto para isso.
* Ao concluir com 0 erros, atualiza o `manifest.json` marcando `Restaurado = $true`, `RestauradoEm`, `RestauradoPor` e `RestauradoEstacao` — bloqueando o botão de restaurar na interface para evitar reversões duplicadas acidentais.

---

### Passo 6: Auditoria e Concorrência Segura (`AuditService.ps1`)

* **Por que um arquivo JSON por operação e não um único `historico.json`?**
  Porque vários técnicos do HelpDesk podem rodar o sistema ao mesmo tempo a partir da rede. Se todos tentassem ler/escrever o mesmo arquivo simultaneamente, haveria erro de arquivo bloqueado (*file lock*) ou perda de dados.
* Com arquivos individuais (`YYYYMMDD_HHMMSS_operador_usuario.json`), cada operação grava seu próprio arquivo com `ConvertTo-Json -Depth 6 | Set-Content -Encoding UTF8`.
* Registra automaticamente quem executou usando variáveis de ambiente do Windows:
  * `$env:USERDOMAIN\$env:USERNAME` (Operador)
  * `$env:COMPUTERNAME` (Estação de trabalho)
* Na aba **Histórico**, `Get-OperationLogs` lê todos os `.json` da pasta `logs\`, converte de volta para objetos com `ConvertFrom-Json` e ordena do mais recente para o mais antigo.

---

### Passo 7: Interface Gráfica e Multithreading (`GerenciadorAD.xaml` e `MainController.ps1`)

#### 7.1. Carregando o XAML e Conectando Controles
```powershell
[xml]$xaml = Get-Content -LiteralPath $Config.XamlPath -Raw -Encoding UTF8
$reader    = New-Object System.Xml.XmlNodeReader $xaml
$window    = [Windows.Markup.XamlReader]::Load($reader)

$BtnSimular = $window.FindName("BtnSimular")
```
* Lê o arquivo `.xaml` como XML, transforma em uma janela WPF real via `XamlReader::Load` e captura cada controle pelo atributo `Name="..."` definido no XAML usando `$window.FindName(...)`.
* **Data Binding nas tabelas (`DataGrid`):** no XAML, cada coluna aponta para uma propriedade do objeto PowerShell:
  ```xml
  <DataGridTextColumn Header="Acesso Atual" Binding="{Binding AcessoAtual}" Width="1.4*"/>
  ```
  No PowerShell, basta atribuir `$GridSimulacao.ItemsSource = $state.SimulacaoAtual` e o WPF preenche todas as linhas e colunas automaticamente!

#### 7.2. O Segredo da Tela que Nunca Trava (Runspaces Assíncronos)
Um problema clássico de interfaces feitas em PowerShell é a janela "congelar" (*Não está respondendo*) durante consultas ao AD ou aplicação de `Set-Acl` em pastas grandes. O `MainController.ps1` resolve isso com uma arquitetura assíncrona profissional:

1. **`$progress = [hashtable]::Synchronized(@{ Detalhe = $DetalheInicial })`:** cria uma tabela hash *thread-safe* compartilhada entre a thread da interface e a thread de trabalho.
2. **`[powershell]::Create()` + `$ps.BeginInvoke()`:** abre um **Runspace** (uma instância PowerShell paralela em segundo plano) que carrega os serviços e executa a tarefa pesada (`Search-ADUsers`, `Invoke-PermissionSimulation`, `New-AclBackup`, `Invoke-ApplyPermissions` etc.) sem bloquear a tela.
3. **`LoadingOverlay` + `DispatcherTimer`:** enquanto o Runspace trabalha, um overlay semitransparente com barra de progresso indeterminada aparece sobre a janela, e um `DispatcherTimer` roda a cada **100 milissegundos** na thread da UI para:
   * Ler `$job.Progress.Detalhe` e atualizar o texto ao vivo (ex.: *"Aplicando ACL (2/4): Contas..."*).
   * Quando `$job.Handle.IsCompleted` vira `$true`, chama `$job.PowerShell.EndInvoke($job.Handle)`, fecha o overlay, libera memória (`Dispose()`) e executa o callback `$job.OnComplete` para atualizar a tabela na tela.

---

### Passo 8: Ferramentas de Engenharia, Debug e Deploy (`src/dev/`)

Um projeto maduro não tem apenas o código de produção — ele também tem ferramentas para diagnosticar, publicar e distribuir:

#### 8.1. Modo CLI de Diagnóstico (`DevCli.ps1`)
Acionado via `.\Main.ps1 -Dev`, permite testar a camada de serviços diretamente no terminal sem abrir a janela WPF:
* Mostra todos os SIDs resolvidos do usuário.
* Imprime a **ACL crua** de cada pasta, destacando em **verde** as regras que deram *Match* com o usuário, junto com a máscara de bits em hexadecimal (`0x{0:X8}`), flags de herança e propagação.

#### 8.2. Pipeline de Deploy Seguro (`UpdateSystem.ps1`)
Script automatizado para publicar novas versões no servidor de arquivos sem risco de quebrar produção:
1. **Padroniza UTF-8 com BOM:** o Windows PowerShell 5.1 pode corromper acentos (`ç`, `ã`, `é`) em arquivos UTF-8 sem BOM. O script garante que todos os `.ps1` e `.xaml` estejam salvos com `UTF8Encoding($true)`.
2. **Validação estática de sintaxe:** usa o compilador interno do PowerShell (`[System.Management.Automation.Language.Parser]::ParseFile`) em todos os scripts. Se houver qualquer erro de sintaxe, **aborta o deploy antes de copiar qualquer arquivo**.
3. **Sincronização segura com `robocopy`:** usa `/MIR` na pasta `src\` excluindo os scripts locais de deploy (`/XF UpdateSystem.ps1 MakeLnk.ps1`), e **nunca toca** nas pastas `backup\` e `logs\` do servidor. Suporta `-Simular` (`/L`) para dry-run.

#### 8.3. Gerador de Atalho com Elevação (`MakeLnk.ps1`)
Cria um atalho `.lnk` na Área de Trabalho apontando para o servidor:
* Usa `powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "..."`:
  * `-STA`: *Single-Threaded Apartment* (obrigatório para janelas WPF).
  * `-WindowStyle Hidden`: oculta a janela azul do terminal atrás da interface gráfica.
  * `-NoProfile -ExecutionPolicy Bypass`: inicia mais rápido e evita bloqueios de política local.
* **Detalhe binário avançado:**
  ```powershell
  $bytes = [System.IO.File]::ReadAllBytes($DestinoAtalho)
  $bytes[0x15] = $bytes[0x15] -bor 0x20
  [System.IO.File]::WriteAllBytes($DestinoAtalho, $bytes)
  ```
  Altera o bit `0x20` no offset `0x15` do cabeçalho binário do arquivo `.lnk` (flag `RunAsUser` da especificação Shell Link da Microsoft), marcando automaticamente a caixinha **"Executar como Administrador"** nas propriedades do atalho!

---

## 5. Cola de Referência: Comandos Mais Importantes

| Comando / Recurso | Categoria | O que faz no projeto | Onde é usado |
| :--- | :--- | :--- | :--- |
| `. "$BaseDir\..."` | PowerShell | *Dot-sourcing*: importa funções de outro arquivo `.ps1` para o escopo atual. | `Main.ps1`, `MainController.ps1` |
| `[PSCustomObject]@{...}` | PowerShell | Cria objetos estruturados leves (usados em logs, grids e retornos de funções). | Todo o projeto |
| `Add-Type -AssemblyName` | .NET / WPF | Carrega DLLs do .NET (`PresentationFramework`, `Windows.Forms`) na sessão. | `Main.ps1` |
| `Get-ADDomainController -Discover` | Active Directory | Localiza automaticamente um Controlador de Domínio ativo. | `ActiveDirectoryService.ps1` |
| `Get-ADUser -Filter` | Active Directory | Busca usuários por parte do nome ou login (`SamAccountName`). | `ActiveDirectoryService.ps1` |
| `Get-ADGroup -LDAPFilter "(member:1.2.840.113556.1.4.1941:=...)"` | Active Directory | Busca recursiva de todos os grupos diretos e aninhados do usuário. | `ActiveDirectoryService.ps1` |
| `Get-Acl -LiteralPath` | NTFS | Lê a ACL (regras de segurança e proteção de herança) de uma pasta. | `PermissionService.ps1` |
| `$acl.GetAccessRules($true,$true,[SecurityIdentifier])` | .NET / NTFS | Extrai regras da ACL diretamente por SID, sem depender de tradução de rede. | `PermissionService.ps1` |
| `-band` | PowerShell | Operador AND bit a bit para validar flags compostas (`Modify`, `ContainerInherit`). | `PermissionService.ps1` |
| `New-Object FileSystemAccessRule` | .NET / NTFS | Cria uma nova regra de permissão NTFS (`Conta`, `Direito`, `Herança`, `Propagação`, `Allow`). | `PermissionService.ps1` |
| `Set-Acl -LiteralPath` | NTFS | Grava a ACL modificada de volta no sistema de arquivos. | `PermissionService.ps1` |
| `icacls <pasta> /save <arq> /c` | Windows CLI | Salva backup exato (SDDL) da ACL de uma pasta antes da alteração. | `BackupService.ps1` |
| `icacls <pastaPai> /restore <arq> /c` | Windows CLI | Restaura a ACL original a partir do backup salvo. | `BackupService.ps1` |
| `ConvertTo-Json` / `ConvertFrom-Json` | PowerShell | Serializa e desserializa objetos para `manifest.json` e logs em `logs\`. | `BackupService.ps1`, `AuditService.ps1` |
| `[Windows.Markup.XamlReader]::Load` | WPF / XAML | Transforma o arquivo `.xaml` em uma janela interativa do Windows. | `MainController.ps1` |
| `[powershell]::Create()` + `BeginInvoke()` | Multithreading | Executa tarefas pesadas em Runspace paralelo sem congelar a interface. | `MainController.ps1` |
| `DispatcherTimer` | WPF | Dispara a cada 100ms na thread da UI para atualizar o progresso e finalizar o job. | `MainController.ps1` |
| `[Language.Parser]::ParseFile` | PowerShell AST | Valida sintaxe de scripts `.ps1` antes do deploy. | `UpdateSystem.ps1` |
| `robocopy /MIR /XF` | Windows CLI | Sincroniza o código com o servidor de produção preservando `backup\` e `logs\`. | `UpdateSystem.ps1` |

---

## 6. Roteiro Prático para Estudar e Testar

Se você quiser dominar o projeto na prática, siga esta ordem de estudo:

1. **Rode o modo diagnóstico no terminal (sem alterar nada):**
   ```powershell
   .\Main.ps1 -Dev
   ```
   Use a opção `[3]` para ver os SIDs e grupos aninhados do seu próprio usuário, e a opção `[2]` para ver a ACL crua (com hexadecimal e flags) de uma pasta qualquer.
2. **Simule uma liberação direta pela linha de comando:**
   ```powershell
   .\Main.ps1 -Dev -Usuario "seu.login" -Destino "\EMPRESA1\..." -VerboseAcl
   ```
   Observe como o sistema calcula a raiz automática, classifica cada pasta como `Caminho` ou `Destino` e decide entre `MANTER`, `ADD_TRAVERSE` ou `APPLY_TARGET`.
3. **Crie um laboratório local seguro (`C:\Lab_NTFS`):**
   Crie uma árvore de pastas local como `C:\Lab_NTFS\Setor\Projeto\Financeiro`, rode o `.\Main.ps1` como Administrador e teste todo o fluxo completo na interface gráfica:
   * Simular -> Aplicar -> Inspecionar o arquivo gerado em `backup\ACLs\` -> Inspecionar o JSON gerado em `logs\` -> Restaurar o backup na Aba 4 -> Conferir o resultado!
4. **Leia o código na ordem natural de execução:**
   `Main.ps1` → `AppConfig.ps1` → `ActiveDirectoryService.ps1` → `DirectoryService.ps1` → `PermissionService.ps1` → `BackupService.ps1` → `AuditService.ps1` → `GerenciadorAD.xaml` → `MainController.ps1`.
