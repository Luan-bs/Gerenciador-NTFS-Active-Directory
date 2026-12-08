<p align="center">
  <img src="docs/img/icon.jpg" alt="Logo Suite PDF" width="128" />
</p>

<h1 align="center">Gerenciador de ACLs Active Directory</h1>

<p align="center"><b>Desenvolvedor:</b> Luan Bitencourt Sarmento</p>

---

Ferramenta em PowerShell (interface gráfica WPF/XAML) para automatizar a liberação, consulta e auditoria de acessos NTFS integrados ao Active Directory, substituindo o processo manual pelas Configurações de Segurança Avançadas do Windows.

Desenvolvido para a **Terceirize Mais** na atuação como **Suporte de TI, Sistemas e Infraestrutura**, visando padronizar e dar segurança operacional às liberações de acesso em servidores de arquivos corporativos.

A aplicação analisa permissões individuais, grupos do AD (diretos, aninhados e *Primary Group*), herança, escopo e regras de negação (`Deny`), aplicando apenas o necessário sem reduzir acessos preexistentes.

## Pré-requisitos

* **Windows PowerShell 5.1+**
* **RSAT: Ferramentas do Active Directory Domain Services** (módulo `ActiveDirectory`)
* **Execução como Administrador (Elevado):** obrigatório para operações de backup e restauração de ACLs via `icacls` (`SeBackupPrivilege` e `SeRestorePrivilege`).
* **Conta de domínio com permissão de alteração de ACLs** nos diretórios de rede.
* **Arquivo de configuração:** copie `src\config\AppConfig.example.ps1` para `src\config\AppConfig.ps1` e ajuste o `ServidorBasePadrao` para o compartilhamento do seu servidor de arquivos.

---

## Estrutura do Projeto

```text
Gerenciador_AD/
├── Main.ps1                            # Ponto de entrada único (validação de ambiente e inicialização)
├── src/
│   ├── config/
│   │   ├── AppConfig.example.ps1       # Modelo de configuração (copiar para AppConfig.ps1)
│   │   └── AppConfig.ps1               # Versão, servidor base, pasta de deploy e diretórios (ignorado no Git)
│   ├── dev/
│   │   ├── DevCli.ps1                  # Console CLI de diagnóstico para desenvolvimento (-Dev)
│   │   ├── UpdateSystem.ps1            # Deploy seguro para produção (allowlist, preview SHA256 e UTF-8 BOM)
│   │   └── MakeLnk.ps1                 # Gerador de atalho .lnk com elevação automática
│   ├── services/
│   │   ├── ActiveDirectoryService.ps1  # Conexão ao DC, busca de usuários, grupos aninhados e Well-Known SIDs
│   │   ├── DirectoryService.ps1        # Atalhos de servidor, cálculo automático de raiz e cadeia de pastas
│   │   ├── PermissionService.ps1       # Diagnóstico (nível + escopo), simulação, aplicação e análise de estrutura
│   │   ├── BackupService.ps1           # Backup cirúrgico (icacls /save), manifesto JSON e restauração
│   │   ├── AuditService.ps1            # Logs individuais por operação em JSON
│   │   └── ErrorDiagnosticService.ps1  # Diagnóstico amigável de erros e geração de relatório copiável
│   └── ui/
│       ├── GerenciadorAD.xaml          # Interface WPF com 5 abas, loading e modal de diagnóstico de erro
│       └── MainController.ps1          # Controle de eventos, execução assíncrona e estado das telas
├── docs/
│   └── GUIA_COMPLETO.md                # Guia didático passo a passo (conceitos, arquitetura e comandos)
├── backup/
│   └── ACLs/                           # Backups versionados por data/hora e usuário (manifest.json + acl_XX.txt)
├── logs/                               # Um arquivo JSON por operação (YYYYMMDD_HHMMSS_operador_usuario.json)
├── .gitignore
└──  README.md
```

---

## Funcionalidades (Interface Gráfica)
<p align="center">
  <img src="docs/img/system.jpg" alt="Interface Gráfica do Suite PDF" width="850" />
</p>

1. **Nova Liberação:**
   * Busca de usuário no AD (acionada com **ENTER** ou clique), exibindo `Nome | Login | Departamento | Status` e botão **Ver Grupos**.
   * Seleção apenas da **Pasta Destino** (com atalho `\EMPRESA\...` ou caminho completo). A raiz da cadeia é calculada automaticamente na primeira pasta abaixo do servidor (`\\SERVIDOR\compartilhamento\EMPRESA`, etc.), sem alterar a ACL da raiz do compartilhamento.
   * Escolha do **Nível de Permissão** (`Modificar`, `Ler e Executar`, `Listar Conteúdo`) e do **Escopo** (`Esta pasta, subpastas e arquivos` ou `Somente esta pasta`).
   * Simulação antes da aplicação, gerando backup obrigatório via `icacls /save` e gravando log individual com estado **Antes / Depois**.
   * Feedback visual por status na tabela e modal de diagnóstico de erros com causa provável, orientação para a TI e botões **Copiar Relatório** e **Abrir Arquivo de Log**.
2. **Consultar Usuário:** Inspeção das permissões efetivas de um usuário em uma pasta específica e listagem completa dos seus grupos no AD (diretos e aninhados).
3. **Analisar Estrutura:** Varredura de subpastas destacando herança quebrada, total de regras e presença de regras `Deny`.
4. **Restaurar Backup:** Listagem de backups a partir do `manifest.json`, visualização das pastas afetadas e reversão das ACLs via `icacls /restore` com confirmação.
5. **Histórico:** Consulta aos logs individuais em `logs\` com filtros por usuário, operador e data, exibindo os detalhes de cada pasta (**Antes** e **Depois**), destaque visual de operações com erro e acesso ao modal de diagnóstico pelo botão **Ver / Copiar Erro** (ou clique duplo na linha com erro).

---

## Regras de Negócio

| Regra | Comportamento |
| :--- | :--- |
| **Regra central** | Nunca reduzir o nível de acesso que o usuário já possui (individual ou via grupos AD). |
| **Usuário selecionado** | Alterar somente regras individuais do usuário selecionado. |
| **Pasta destino** | Aplicar a permissão e o escopo escolhidos. Se já possuir `Somente esta pasta` e o técnico escolher `Esta pasta, subpastas e arquivos`, atualiza para o novo escopo. |
| **Pastas intermediárias** | Garantir `ReadAndExecute` com escopo `None` (*Somente esta pasta*) para travessia sem vazar acesso a subpastas irmãs. |
| **Acessos superiores** | Preservar `Modify` ou `FullControl` preexistentes em qualquer nível. |
| **Grupos AD e outros usuários** | Identificar para diagnóstico, mas nunca alterar. |
| **Herança desabilitada** | Inspecionar individualmente e sinalizar na simulação. |
| **Permissões `Deny`** | Identificar, alertar o operador e não alterar automaticamente. |
| **Simulação e Backup** | Obrigatórios antes de qualquer execução de `Set-Acl`. |

---

## Como Executar

### Interface Gráfica (uso padrão)

Abra o **Windows PowerShell como Administrador**:

```powershell
& "C:\caminho\Gerenciador_AD\Main.ps1"
```

### Modo CLI para Desenvolvimento (`-Dev`)

Voltado para diagnóstico técnico de ACLs, SIDs e depuração (somente leitura; não exige elevação para consultas):

**Menu interativo de diagnóstico:**

```powershell
& "C:\caminho\Gerenciador_AD\Main.ps1" -Dev
```

**Diagnóstico direto por linha de comando:**

```powershell
& "C:\caminho\Gerenciador_AD\Main.ps1" -Dev -Usuario "usuario.login" -Destino "\EMPRESA\SETOR\CONTAS"
```

Parâmetros opcionais no modo `-Dev`:
* `-Permissao`: `Modify` (padrão), `ReadAndExecute` ou `ListDirectory`.
* `-Escopo`: `"ContainerInherit, ObjectInherit"` (padrão) ou `"None"`.
* `-VerboseAcl`: exibe a ACL crua (identidade, SID, máscara em hexadecimal e flags de herança) de **todas** as pastas da cadeia; sem essa flag, a ACL crua é exibida automaticamente apenas para pastas que não resultarem em `MANTER`.

### Atalho de Caminho

O arquivo `src\config\AppConfig.ps1` (criado a partir de `AppConfig.example.ps1`) define o `ServidorBasePadrao` (`\\SERVIDOR\compartilhamento`). É possível informar caminhos relativos (ex.: `\EMPRESA\...`) ou caminhos completos (`\\servidor\...` ou `C:\Lab_NTFS\...`).

---

## Segurança, Auditoria e Distribuição

* **Credencial do técnico:** A ferramenta roda sob o contexto de autenticação do próprio técnico logado. Todas as alterações ficam auditadas tanto no *Event Viewer* do servidor de arquivos quanto nos arquivos individuais em `logs\`.
* **Concorrência segura:** Cada operação gera seu próprio arquivo JSON em `logs\`, permitindo uso simultâneo por vários técnicos sem conflito de escrita.
* **Distribuição em rede:** Pode ser hospedada em uma pasta compartilhada restrita à equipe de TI (permissão de *Leitura e Execução* em `Main.ps1` e `src\`, e *Modificação* apenas em `backup\` e `logs\`).
