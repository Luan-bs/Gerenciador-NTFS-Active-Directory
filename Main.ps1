#Requires -Version 5.1
<#
.SYNOPSIS
    Ponto de entrada único do Gerenciador_AD.
.EXAMPLE
    .\Main.ps1
    Abre a interface gráfica WPF (uso padrão do HelpDesk).
.EXAMPLE
    .\Main.ps1 -Dev
    Abre o console CLI de diagnóstico para desenvolvimento.
.EXAMPLE
    .\Main.ps1 -Dev -Usuario "joao.silva" -Destino "\EMPRESA\SETOR\CONTAS"
    Executa diagnóstico direto de simulação e ACLs no terminal.
#>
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

$BaseDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# 1. Verificação de privilégios administrativos (obrigatório na GUI; aviso no modo -Dev)
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if (-not $isAdmin) {
    if ($Dev) {
        Write-Host "[AVISO] Rodando em modo DEV sem elevação de Administrador (somente diagnóstico)." -ForegroundColor Yellow
    } else {
        Add-Type -AssemblyName PresentationFramework
        [System.Windows.MessageBox]::Show(
            "Execute o Gerenciador_AD como Administrador (necessário para backup e restauração de ACLs).",
            "Permissão Insuficiente", "OK", "Error"
        ) | Out-Null
        exit 1
    }
}

# 2. Carregar camadas da aplicação
. "$BaseDir\src\config\AppConfig.ps1"
. "$BaseDir\src\services\ActiveDirectoryService.ps1"
. "$BaseDir\src\services\DirectoryService.ps1"
. "$BaseDir\src\services\PermissionService.ps1"
. "$BaseDir\src\services\BackupService.ps1"
. "$BaseDir\src\services\AuditService.ps1"
. "$BaseDir\src\services\ErrorDiagnosticService.ps1"

$config = Get-AppConfig -BaseDir $BaseDir

# 3. Validar conexão com Active Directory
$adCheck = Test-ADEnvironment
if (-not $adCheck.Sucesso) {
    if ($Dev) {
        Write-Host "ERRO AD: $($adCheck.Erro)" -ForegroundColor Red
    } else {
        Add-Type -AssemblyName PresentationFramework
        [System.Windows.MessageBox]::Show(
            "Falha ao conectar no Active Directory:`n$($adCheck.Erro)",
            "Erro AD", "OK", "Error"
        ) | Out-Null
    }
    exit 1
}

# 4. Modo DEV CLI ou Interface Gráfica WPF
if ($Dev) {
    . "$BaseDir\src\dev\DevCli.ps1"
    Start-DevCli `
        -Config $config `
        -ADCheck $adCheck `
        -Usuario $Usuario `
        -Destino $Destino `
        -Permissao $Permissao `
        -Escopo $Escopo `
        -VerboseAcl:$VerboseAcl
    exit 0
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
. "$BaseDir\src\ui\MainController.ps1"
Start-MainController -Config $config -ADCheck $adCheck
