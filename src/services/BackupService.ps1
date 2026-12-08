# Serviço de backup cirúrgico e restauração de ACLs via icacls

function New-AclBackup {
    param(
        [Parameter(Mandatory)][array]$Simulacao,
        [Parameter(Mandatory)][string]$UsuarioLogin,
        [Parameter(Mandatory)][string]$BackupRoot,
        [hashtable]$ProgressState = $null
    )

    $pastasAlteradas = @($Simulacao | Where-Object { $_.CodigoAcao -in @("ADD_TRAVERSE", "APPLY_TARGET") })
    if ($pastasAlteradas.Count -eq 0) {
        return [PSCustomObject]@{ Sucesso = $true; PastaBackup = $null; Mensagem = "Nenhuma pasta requer alteração." }
    }

    $timestamp   = Get-Date -Format "yyyyMMdd_HHmmss"
    $safeUser    = $UsuarioLogin -replace '[^a-zA-Z0-9._-]', '_'
    $pastaBackup = Join-Path $BackupRoot "${timestamp}_${safeUser}"
    New-Item -Path $pastaBackup -ItemType Directory -Force | Out-Null

    $itensManifesto = [System.Collections.Generic.List[object]]::new()
    $indice = 1
    $total  = $pastasAlteradas.Count

    foreach ($item in $pastasAlteradas) {
        if ($ProgressState) {
            $ProgressState.Detalhe = "Salvando backup ($indice/$total): $(Split-Path -Leaf $item.CaminhoCompleto)"
        }
        $caminho    = $item.CaminhoCompleto
        $pastaPai   = Split-Path -Parent $caminho
        $arquivoAcl = Join-Path $pastaBackup ("acl_{0:D2}.txt" -f $indice)

        $saida = & icacls $caminho /save $arquivoAcl /c 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $arquivoAcl)) {
            [void](Remove-AclBackup -BackupPath $pastaBackup)
            return [PSCustomObject]@{
                Sucesso     = $false
                PastaBackup = $null
                Mensagem    = "Falha no backup de '$caminho': $($saida -join ' ')"
            }
        }

        $itensManifesto.Add([PSCustomObject]@{
            Ordem      = $indice
            Caminho    = $caminho
            PastaPai   = $pastaPai
            ArquivoAcl = (Split-Path -Leaf $arquivoAcl)
            AcaoPrev   = $item.Acao
        })
        $indice++
    }

    $manifesto = [PSCustomObject]@{
        DataHora          = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        Operador          = "$env:USERDOMAIN\$env:USERNAME"
        Estacao           = $env:COMPUTERNAME
        Usuario           = $UsuarioLogin
        Restaurado        = $false
        RestauradoEm      = $null
        RestauradoPor     = $null
        RestauradoEstacao = $null
        Itens             = $itensManifesto
    }

    $manifesto | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $pastaBackup "manifest.json") -Encoding UTF8

    return [PSCustomObject]@{
        Sucesso     = $true
        PastaBackup = $pastaBackup
        Mensagem    = "Backup gerado com sucesso ($($itensManifesto.Count) pasta(s))."
    }
}

function Remove-AclBackup {
    param(
        [string]$BackupPath
    )

    if ([string]::IsNullOrWhiteSpace($BackupPath)) { return $false }
    if (-not (Test-Path -LiteralPath $BackupPath -PathType Container)) { return $false }

    try {
        Remove-Item -LiteralPath $BackupPath -Recurse -Force -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Get-AclBackups {
    param([Parameter(Mandatory)][string]$BackupRoot)

    if (-not (Test-Path -LiteralPath $BackupRoot)) { return @() }

    $pastas = @(Get-ChildItem -LiteralPath $BackupRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    $lista  = [System.Collections.Generic.List[object]]::new()

    foreach ($dir in $pastas) {
        $manifestPath = Join-Path $dir.FullName "manifest.json"
        if (-not (Test-Path -LiteralPath $manifestPath)) { continue }

        try {
            $m = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $itens = @($m.Itens)
            $jaRestaurado = [bool]($m.PSObject.Properties['Restaurado'] -and $m.Restaurado)
            $restauradoInfo = if ($jaRestaurado) {
                "$($m.RestauradoEm) ($($m.RestauradoPor))"
            } else {
                "-"
            }
            $lista.Add([PSCustomObject]@{
                PastaBackup    = $dir.FullName
                NomePasta      = $dir.Name
                DataHora       = $m.DataHora
                Operador       = $m.Operador
                Usuario        = $m.Usuario
                TotalPastas    = $itens.Count
                Restaurado     = $jaRestaurado
                Status         = if ($jaRestaurado) { "Restaurado" } else { "Disponível" }
                RestauradoInfo = $restauradoInfo
                Itens          = $itens
            })
        } catch { }
    }

    return @($lista)
}

function Restore-AclBackup {
    param(
        [Parameter(Mandatory)][string]$BackupPath,
        [hashtable]$ProgressState = $null
    )

    $manifestPath = Join-Path $BackupPath "manifest.json"
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        return [PSCustomObject]@{
            Sucesso          = $false
            TotalRestauradas = 0
            TotalErros       = 1
            Mensagem         = "Arquivo manifest.json não encontrado em $BackupPath."
            Detalhes         = @()
        }
    }

    $manifesto = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $detalhes  = [System.Collections.Generic.List[object]]::new()
    $erros     = 0
    $ok        = 0
    $itens     = @($manifesto.Itens)
    $idx       = 0
    $total     = $itens.Count

    foreach ($it in $itens) {
        $idx++
        if ($ProgressState) {
            $ProgressState.Detalhe = "Restaurando ($idx/$total): $(Split-Path -Leaf $it.Caminho)"
        }
        $arquivoAcl = Join-Path $BackupPath $it.ArquivoAcl
        if (-not (Test-Path -LiteralPath $arquivoAcl)) {
            $erros++
            $detalhes.Add([PSCustomObject]@{
                Caminho = $it.Caminho
                Status  = "ERRO"
                Detalhe = "Arquivo de backup não encontrado: $($it.ArquivoAcl)"
            })
            continue
        }

        $saida = & icacls $it.PastaPai /restore $arquivoAcl /c 2>&1
        if ($LASTEXITCODE -ne 0) {
            $erros++
            $detalhes.Add([PSCustomObject]@{
                Caminho = $it.Caminho
                Status  = "ERRO"
                Detalhe = ($saida -join ' ')
            })
        } else {
            $ok++
            $detalhes.Add([PSCustomObject]@{
                Caminho = $it.Caminho
                Status  = "RESTAURADO"
                Detalhe = "ACL revertida com sucesso"
            })
        }
    }

    if ($erros -eq 0) {
        # Atualiza o manifest.json marcando este backup como já restaurado
        $agora = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $opAtual = "$env:USERDOMAIN\$env:USERNAME"
        foreach ($prop in @(
            @{ Name = 'Restaurado';        Value = $true },
            @{ Name = 'RestauradoEm';      Value = $agora },
            @{ Name = 'RestauradoPor';     Value = $opAtual },
            @{ Name = 'RestauradoEstacao'; Value = $env:COMPUTERNAME }
        )) {
            if ($manifesto.PSObject.Properties[$prop.Name]) {
                $manifesto.($prop.Name) = $prop.Value
            } else {
                $manifesto | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $prop.Value
            }
        }
        $manifesto | ConvertTo-Json -Depth 5 | Set-Content -Path $manifestPath -Encoding UTF8
    }

    return [PSCustomObject]@{
        Sucesso          = ($erros -eq 0)
        TotalRestauradas = $ok
        TotalErros       = $erros
        Mensagem         = if ($erros -eq 0) { "Restauração concluída ($ok pasta(s))." } else { "Finalizada com $erros erro(s) e $ok restaurada(s)." }
        Detalhes         = $detalhes
    }
}
