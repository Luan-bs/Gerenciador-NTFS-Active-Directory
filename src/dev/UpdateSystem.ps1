#Requires -Version 5.1
<#
.SYNOPSIS
    Publica as atualizações do Gerenciador_AD para o servidor de produção.
    - Valida sintaxe PowerShell e garante UTF-8 com BOM antes do envio.
    - Exibe preview por hash (SHA256) do que será criado ou atualizado antes de confirmar.
    - Nunca altera nem apaga as pastas backup\ e logs\ do servidor.
.EXAMPLE
    .\src\dev\UpdateSystem.ps1
.EXAMPLE
    .\src\dev\UpdateSystem.ps1 -Simular
.EXAMPLE
    .\src\dev\UpdateSystem.ps1 -Forcar
#>
param(
    [string]$PastaServidor,
    [switch]$Simular,
    [switch]$Forcar
)

$ErrorActionPreference = "Stop"

# Raiz local do projeto (sobe 2 níveis a partir de src\dev\)
$PastaLocal = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))

# Carrega configuração centralizada (AppConfig.ps1)
$appConfigPath = Join-Path $PastaLocal "src\config\AppConfig.ps1"
if (-not (Test-Path -LiteralPath $appConfigPath -PathType Leaf)) {
    Write-Host "`nERRO: Arquivo de configuração não encontrado: $appConfigPath" -ForegroundColor Red
    Write-Host "Copie 'src\config\AppConfig.example.ps1' para 'src\config\AppConfig.ps1' e ajuste os caminhos." -ForegroundColor Yellow
    exit 1
}
. $appConfigPath
$config = Get-AppConfig -BaseDir $PastaLocal

if ([string]::IsNullOrWhiteSpace($PastaServidor)) {
    $PastaServidor = $config.PastaDeploy
}

# =============================================================================
# ALLOWLIST DE PRODUÇÃO — apenas o que está listado aqui vai para o servidor
# =============================================================================
$arquivosProducao = [System.Collections.Generic.List[string]]@(
    "Main.ps1"
    "README.md"
    "src\config\AppConfig.ps1"
    "src\services\ActiveDirectoryService.ps1"
    "src\services\AuditService.ps1"
    "src\services\BackupService.ps1"
    "src\services\DirectoryService.ps1"
    "src\services\PermissionService.ps1"
    "src\services\ErrorDiagnosticService.ps1"
    "src\ui\GerenciadorAD.xaml"
    "src\ui\MainController.ps1"
    "src\dev\DevCli.ps1"
)

# Inclui automaticamente todos os documentos Markdown em docs\
$docsLocal = Join-Path $PastaLocal "docs"
if (Test-Path -LiteralPath $docsLocal -PathType Container) {
    foreach ($doc in @(Get-ChildItem -LiteralPath $docsLocal -Recurse -Filter "*.md" -File | Sort-Object FullName)) {
        $relDoc = $doc.FullName.Substring($PastaLocal.Length).TrimStart('\')
        $arquivosProducao.Add($relDoc)
    }
}

Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host "  DEPLOY / ATUALIZAÇÃO - Gerenciador_AD" -ForegroundColor White
Write-Host "  Origem:  $PastaLocal" -ForegroundColor DarkGray
Write-Host "  Destino: $PastaServidor" -ForegroundColor DarkGray
if ($Simular) { Write-Host "  MODO:    SIMULAÇÃO (nenhum arquivo será copiado)" -ForegroundColor Yellow }
Write-Host "=======================================================" -ForegroundColor Cyan

# 1. Validar destino acessível
if (-not (Test-Path -LiteralPath $PastaServidor -PathType Container)) {
    Write-Host "`nERRO: Pasta do servidor não encontrada ou inacessível:`n  $PastaServidor" -ForegroundColor Red
    exit 1
}

# 2. Garantir existência, UTF-8 com BOM e sintaxe válida de todos os arquivos da allowlist
Write-Host "`n[1/3] Validando arquivos de produção, sintaxe e encoding (UTF-8 BOM)..." -ForegroundColor Cyan
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$validados = 0

foreach ($rel in $arquivosProducao) {
    $caminhoLocal = Join-Path $PastaLocal $rel
    if (-not (Test-Path -LiteralPath $caminhoLocal -PathType Leaf)) {
        Write-Host "  ERRO: Arquivo listado para produção não encontrado localmente: $rel" -ForegroundColor Red
        exit 1
    }

    $ext = [System.IO.Path]::GetExtension($caminhoLocal)
    if ($ext -in @(".ps1", ".xaml")) {
        $txt = [System.IO.File]::ReadAllText($caminhoLocal, [System.Text.Encoding]::UTF8)
        [System.IO.File]::WriteAllText($caminhoLocal, $txt, $utf8Bom)

        if ($ext -ieq ".ps1") {
            $tokens = $null; $errs = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($caminhoLocal, [ref]$tokens, [ref]$errs)
            if ($errs.Count -gt 0) {
                Write-Host "  ERRO DE SINTAXE em ${rel}: $($errs[0].Message)" -ForegroundColor Red
                Write-Host "Deploy abortado antes de copiar para o servidor." -ForegroundColor Red
                exit 1
            }
        }
        $validados++
    }
}
Write-Host "  OK: $($arquivosProducao.Count) arquivo(s) na allowlist ($validados script/XAML validado(s) com UTF-8 BOM)." -ForegroundColor Green

# 3. Comparar arquivos locais vs servidor (Preview por SHA256)
Write-Host "`n[2/3] Analisando diferenças com o servidor..." -ForegroundColor Cyan

$mudancas = [System.Collections.Generic.List[object]]::new()
$iguais   = 0

foreach ($rel in $arquivosProducao) {
    $orig = Join-Path $PastaLocal $rel
    $dest = Join-Path $PastaServidor $rel

    if (-not (Test-Path -LiteralPath $dest -PathType Leaf)) {
        $mudancas.Add([PSCustomObject]@{ Acao = "NOVO"; Arquivo = $rel; Origem = $orig; Destino = $dest })
    } else {
        $hOrig = (Get-FileHash -LiteralPath $orig -Algorithm SHA256).Hash
        $hDest = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
        if ($hOrig -ne $hDest) {
            $mudancas.Add([PSCustomObject]@{ Acao = "ATUALIZAR"; Arquivo = $rel; Origem = $orig; Destino = $dest })
        } else {
            $iguais++
        }
    }
}

if ($mudancas.Count -eq 0) {
    Write-Host "  Nenhuma alteração pendente ($iguais arquivo(s) já idêntico(s) no servidor)." -ForegroundColor Green
    exit 0
}

Write-Host "`n  Resumo das alterações ($($mudancas.Count) pendente(s), $iguais sem alteração):" -ForegroundColor White
foreach ($m in $mudancas) {
    $cor = if ($m.Acao -eq "NOVO") { "Green" } else { "Yellow" }
    Write-Host ("    [{0,-9}] {1}" -f $m.Acao, $m.Arquivo) -ForegroundColor $cor
}
Write-Host "  Observação: apenas arquivos da allowlist são copiados; backup\ e logs\ permanecem intactas." -ForegroundColor DarkGray

if ($Simular) {
    Write-Host "`n[SIMULAÇÃO] Nenhuma alteração foi aplicada no servidor." -ForegroundColor Yellow
    exit 0
}

if (-not $Forcar) {
    $resp = Read-Host "`nDeseja aplicar essas $($mudancas.Count) alteração(ões) no servidor? [s/N]"
    if ($resp -notmatch '^[sS]$') {
        Write-Host "Deploy cancelado pelo operador." -ForegroundColor Yellow
        exit 0
    }
}

# 4. Copiar apenas os arquivos pendentes da allowlist
Write-Host "`n[3/3] Publicando alterações no servidor..." -ForegroundColor Cyan
foreach ($m in $mudancas) {
    $dirDestino = Split-Path -Parent $m.Destino
    if (-not (Test-Path -LiteralPath $dirDestino -PathType Container)) {
        New-Item -Path $dirDestino -ItemType Directory -Force | Out-Null
    }
    Copy-Item -LiteralPath $m.Origem -Destination $m.Destino -Force
    Write-Host ("  [{0,-9}] {1}" -f $m.Acao, $m.Arquivo) -ForegroundColor Green
}

# Garantir que as pastas de dados existam no servidor (sem modificar conteúdo)
foreach ($sub in @("backup\ACLs", "logs")) {
    $p = Join-Path $PastaServidor $sub
    if (-not (Test-Path -LiteralPath $p -PathType Container)) {
        New-Item -Path $p -ItemType Directory -Force | Out-Null
    }
}

Write-Host "`nAtualização concluída com sucesso! ($($mudancas.Count) arquivo(s) publicado(s))" -ForegroundColor Green
Write-Host "As pastas backup\ e logs\ do servidor permaneceram intactas." -ForegroundColor DarkGray
