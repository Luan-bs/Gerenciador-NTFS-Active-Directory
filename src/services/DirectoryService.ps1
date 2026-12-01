# Serviço de resolução de caminhos, raiz automática e cadeia de diretórios

function Test-ValidDirectory {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    try {
        return (Test-Path -LiteralPath $Path -PathType Container -ErrorAction Stop)
    } catch {
        return $false
    }
}

function Resolve-DirectoryInput {
    param(
        [string]$Entrada,
        [string]$ServidorBase = $script:AppConfig.ServidorBasePadrao
    )

    $limpo = $Entrada.Trim().TrimEnd('\')

    if ([string]::IsNullOrWhiteSpace($limpo)) {
        return $ServidorBase.TrimEnd('\')
    }

    # Caminho UNC completo (\\servidor\...) ou drive local (C:\...)
    if ($limpo -match '^\\\\' -or $limpo -match '^[a-zA-Z]:\\') {
        return $limpo
    }

    # Atalho relativo (\EMPRESA\... ou SETOR\...)
    return Join-Path $ServidorBase.TrimEnd('\') ($limpo.TrimStart('\'))
}

function Get-AutoRootPath {
    param(
        [Parameter(Mandatory)][string]$TargetPath,
        [string]$ServidorBase = $script:AppConfig.ServidorBasePadrao
    )

    $target = $TargetPath.TrimEnd('\')
    $base   = $ServidorBase.TrimEnd('\')

    # Caso padrão: caminho dentro do servidor de arquivos configurado
    # A raiz da cadeia começa na 1ª pasta abaixo do share (ex.: \\SERVIDOR\compartilhamento\EMPRESA),
    # preservando a ACL raiz do compartilhamento (\servidor).
    if ($target.StartsWith($base, [System.StringComparison]::OrdinalIgnoreCase)) {
        if ($target.Length -eq $base.Length) {
            return $base
        }
        $relativo = $target.Substring($base.Length).TrimStart('\')
        $primeiroSegmento = ($relativo -split '\\')[0]
        if (-not [string]::IsNullOrWhiteSpace($primeiroSegmento)) {
            return Join-Path $base $primeiroSegmento
        }
        return $base
    }

    # Outro caminho UNC (\\servidor\share\pasta1\...)
    if ($target -match '^\\\\([^\\]+)\\([^\\]+)(?:\\([^\\]+))?') {
        $shareRoot = "\\$($Matches[1])\$($Matches[2])"
        if ($Matches[3]) {
            return Join-Path $shareRoot $Matches[3]
        }
        return $shareRoot
    }

    # Drive local (ex.: C:\Lab_NTFS\PastaA\PastaB -> C:\Lab_NTFS)
    if ($target -match '^([a-zA-Z]:)\\([^\\]+)') {
        return "$($Matches[1])\$($Matches[2])"
    }

    return $target
}

function Get-DirectoryChain {
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$TargetPath
    )

    $root   = $RootPath.TrimEnd('\')
    $target = $TargetPath.TrimEnd('\')

    if (-not $target.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "A pasta destino precisa estar dentro da raiz calculada ($root)."
    }

    $cadeia = [System.Collections.Generic.List[string]]::new()
    $cadeia.Add($root)

    if ($target.Length -gt $root.Length) {
        $relativo = $target.Substring($root.Length).TrimStart('\')
        $atual = $root
        foreach ($parte in ($relativo -split '\\')) {
            if (-not [string]::IsNullOrWhiteSpace($parte)) {
                $atual = Join-Path $atual $parte
                $cadeia.Add($atual)
            }
        }
    }

    return $cadeia
}
