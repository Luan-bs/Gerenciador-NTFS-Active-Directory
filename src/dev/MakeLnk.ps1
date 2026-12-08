#Requires -Version 5.1
<#
.SYNOPSIS
    Cria um atalho (.lnk) na Área de Trabalho apontando para o Main.ps1 no servidor de produção,
    já configurado para executar como Administrador e sem janela de console visível.
#>
param(
    [string]$PastaServidor
)

$ErrorActionPreference = "Stop"

# Raiz local do projeto (sobe 2 níveis a partir de src\dev\)
$PastaLocal = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))

# Carrega configuração centralizada (AppConfig.ps1)
$appConfigPath = Join-Path $PastaLocal "src\config\AppConfig.ps1"
if (-not (Test-Path -LiteralPath $appConfigPath -PathType Leaf)) {
    Write-Host "ERRO: Arquivo de configuração não encontrado: $appConfigPath" -ForegroundColor Red
    Write-Host "Copie 'src\config\AppConfig.example.ps1' para 'src\config\AppConfig.ps1' e ajuste os caminhos." -ForegroundColor Yellow
    exit 1
}
. $appConfigPath
$config = Get-AppConfig -BaseDir $PastaLocal

if ([string]::IsNullOrWhiteSpace($PastaServidor)) {
    $PastaServidor = $config.PastaDeploy
}

$CaminhoNoServidor = Join-Path $PastaServidor "Main.ps1"
$DestinoAtalho     = "$env:USERPROFILE\Desktop\$($config.AppName).lnk"

$shell    = New-Object -ComObject WScript.Shell
$atalho   = $shell.CreateShortcut($DestinoAtalho)
$atalho.TargetPath       = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$atalho.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File `"$CaminhoNoServidor`""
$atalho.WorkingDirectory = "$env:SystemRoot\System32"
$atalho.IconLocation     = "$env:SystemRoot\System32\shell32.dll,44"
$atalho.Description      = "$($config.AppName) - Permissões NTFS"
$atalho.Save()

# Marca a opção "Executar como Administrador" no arquivo .lnk
$bytes = [System.IO.File]::ReadAllBytes($DestinoAtalho)
$bytes[0x15] = $bytes[0x15] -bor 0x20
[System.IO.File]::WriteAllBytes($DestinoAtalho, $bytes)

Write-Host "Atalho criado com sucesso em: $DestinoAtalho" -ForegroundColor Green
Write-Host "Destino: $CaminhoNoServidor" -ForegroundColor DarkGray
