# Serviço de auditoria: um arquivo JSON por operação em logs\

function Write-OperationLog {
    param(
        [Parameter(Mandatory)]$UserContext,
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$TargetPath,
        [Parameter(Mandatory)][string]$PermissaoSolicitada,
        [Parameter(Mandatory)][string]$EscopoSolicitado,
        [Parameter(Mandatory)][array]$Resultados,
        [string]$PastaBackup,
        [Parameter(Mandatory)][string]$LogsRoot,
        [string]$AppVersion = $script:AppConfig.AppVersion
    )

    if (-not (Test-Path -LiteralPath $LogsRoot)) {
        New-Item -Path $LogsRoot -ItemType Directory -Force | Out-Null
    }

    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $safeOp    = $env:USERNAME -replace '[^a-zA-Z0-9._-]', '_'
    $safeUser  = $UserContext.User.SamAccountName -replace '[^a-zA-Z0-9._-]', '_'
    $logFile   = Join-Path $LogsRoot "${timestamp}_${safeOp}_${safeUser}.json"

    $totalAlteradas = @($Resultados | Where-Object { $_.Status -eq "SUCESSO" }).Count
    $totalErros     = @($Resultados | Where-Object { $_.Status -eq "ERRO" }).Count

    $registro = [PSCustomObject]@{
        Versao              = $AppVersion
        DataHora            = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        Operador            = "$env:USERDOMAIN\$env:USERNAME"
        Estacao             = $env:COMPUTERNAME
        Usuario             = $UserContext.ContaCompleta
        UsuarioLogin        = $UserContext.User.SamAccountName
        RaizAutomatica      = $RootPath
        Destino             = $TargetPath
        PermissaoSolicitada = $PermissaoSolicitada
        EscopoSolicitado    = $EscopoSolicitado
        Backup              = $PastaBackup
        TotalAlteradas      = $totalAlteradas
        TotalErros          = $totalErros
        Detalhes            = $Resultados
    }

    $registro | ConvertTo-Json -Depth 6 | Set-Content -Path $logFile -Encoding UTF8
    return $logFile
}

function Get-OperationLogs {
    param([Parameter(Mandatory)][string]$LogsRoot)

    if (-not (Test-Path -LiteralPath $LogsRoot)) { return @() }

    $arquivos = @(Get-ChildItem -LiteralPath $LogsRoot -Filter "*.json" -File -ErrorAction SilentlyContinue |
                  Where-Object { $_.Name -ne "historico.json" } |
                  Sort-Object Name -Descending)

    $lista = [System.Collections.Generic.List[object]]::new()

    foreach ($arq in $arquivos) {
        try {
            $conteudo = Get-Content -LiteralPath $arq.FullName -Raw -Encoding UTF8
            if ([string]::IsNullOrWhiteSpace($conteudo)) { continue }
            $obj = $conteudo | ConvertFrom-Json
            if ($obj -and $obj.DataHora) {
                $obj | Add-Member -NotePropertyName "LogPath" -NotePropertyValue $arq.FullName -Force
                $obj | Add-Member -NotePropertyName "TemErros" -NotePropertyValue ([int]$obj.TotalErros -gt 0) -Force
                $lista.Add($obj)
            }
        } catch { }
    }

    return @($lista | Sort-Object DataHora -Descending)
}
