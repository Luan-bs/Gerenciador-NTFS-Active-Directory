# Configurações globais do Gerenciador_AD (Modelo de Exemplo)
# Copie este arquivo para "AppConfig.ps1" e ajuste o ServidorBasePadrao para o seu ambiente.

$script:AppConfig = [PSCustomObject]@{
    AppName            = "Gerenciador_AD"
    AppTitle           = "Gerenciador de Acessos - Active Directory"
    AppVersion         = "2.0.0"
    ServidorBasePadrao = "\\SERVIDOR\compartilhamento"
    PastaDeploy        = "\\SERVIDOR\compartilhamento\TI\INFRAESTRUTURA\HELPDESK\Gerenciador_AD"
}

function Get-AppConfig {
    param([string]$BaseDir)

    $backupRoot = Join-Path $BaseDir "backup\ACLs"
    $logsRoot   = Join-Path $BaseDir "logs"

    foreach ($dir in @($backupRoot, $logsRoot)) {
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -Path $dir -ItemType Directory -Force | Out-Null
        }
    }

    return [PSCustomObject]@{
        AppName            = $script:AppConfig.AppName
        AppTitle           = $script:AppConfig.AppTitle
        AppVersion         = $script:AppConfig.AppVersion
        ServidorBasePadrao = $script:AppConfig.ServidorBasePadrao
        PastaDeploy        = $script:AppConfig.PastaDeploy
        BaseDir            = $BaseDir
        BackupRoot         = $backupRoot
        LogsRoot           = $logsRoot
        XamlPath           = Join-Path $BaseDir "src\ui\GerenciadorAD.xaml"
    }
}
