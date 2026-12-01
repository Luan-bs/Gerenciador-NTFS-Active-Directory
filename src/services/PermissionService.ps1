# Serviço de análise, simulação e aplicação de permissões NTFS

function Get-PermissionRank {
    param([string]$PermissionName)
    switch ($PermissionName) {
        "FullControl"    { return 4 }
        "Modify"         { return 3 }
        "ReadAndExecute" { return 2 }
        "ListDirectory"  { return 1 }
        default          { return 0 }
    }
}

function Get-PermissionDisplayName {
    param([string]$PermissionName)
    switch ($PermissionName) {
        "FullControl"    { return "Controle Total" }
        "Modify"         { return "Modificar" }
        "ReadAndExecute" { return "Ler e Executar" }
        "ListDirectory"  { return "Listar Conteúdo" }
        default          { return "Sem acesso" }
    }
}

function Get-ScopeDisplayName {
    param([string]$ScopeFlags)
    if ($ScopeFlags -eq "ContainerInherit, ObjectInherit") {
        return "Esta pasta, subpastas e arquivos"
    }
    return "Somente esta pasta"
}

function Get-RankName {
    param([int]$Rank)
    switch ($Rank) {
        4 { return "FullControl" }
        3 { return "Modify" }
        2 { return "ReadAndExecute" }
        1 { return "ListDirectory" }
        default { return "Nenhum" }
    }
}

function Get-FolderUserPermissions {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)]$UserContext
    )

    $flagFull   = [System.Security.AccessControl.FileSystemRights]::FullControl
    $flagModify = [System.Security.AccessControl.FileSystemRights]::Modify
    $flagRead   = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute
    $flagList   = [System.Security.AccessControl.FileSystemRights]::ListDirectory

    $flagCI = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit
    $flagOI = [System.Security.AccessControl.InheritanceFlags]::ObjectInherit

    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
    } catch {
        return [PSCustomObject]@{
            Pasta             = $Path
            Erro              = $_.Exception.Message
            HerancaProtegida  = $null
            TemDeny           = $false
            MaxRankEstaPasta  = 0
            MaxRankComHeranca = 0
            ResumoAcesso      = "Erro ao ler ACL"
            Regras            = @()
        }
    }

    $temDeny           = $false
    $maxRankEstaPasta  = 0
    $maxRankComHeranca = 0
    $regras            = [System.Collections.Generic.List[object]]::new()

    # Lê diretamente os SIDs da ACL (evita falhas de tradução NTAccount -> SID em threads/rede)
    $regrasAcl = $acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])

    foreach ($regra in $regrasAcl) {
        $sid = $regra.IdentityReference.Value

        if ($UserContext.TodosSIDs.Contains($sid)) {
            $origem = if ($sid -eq $UserContext.UserSID) {
                "Individual"
            } elseif ($sid -in @("S-1-5-11", "S-1-1-0", "S-1-5-32-545")) {
                "Grupo Sistema"
            } else {
                "Grupo AD"
            }

            if ($regra.AccessControlType -eq 'Deny') {
                $temDeny = $true
            } else {
                $rights = $regra.FileSystemRights
                $rank   = 0
                if (($rights -band $flagFull) -eq $flagFull) {
                    $rank = 4
                } elseif (($rights -band $flagModify) -eq $flagModify) {
                    $rank = 3
                } elseif (($rights -band $flagRead) -eq $flagRead) {
                    $rank = 2
                } elseif (($rights -band $flagList) -eq $flagList) {
                    $rank = 1
                }

                $aplicaEstaPasta = ($regra.PropagationFlags -ne [System.Security.AccessControl.PropagationFlags]::InheritOnly)
                $temHerancaFull  = (($regra.InheritanceFlags -band $flagCI) -eq $flagCI) -and
                                   (($regra.InheritanceFlags -band $flagOI) -eq $flagOI)

                if ($aplicaEstaPasta -and $rank -gt $maxRankEstaPasta) {
                    $maxRankEstaPasta = $rank
                }
                if ($aplicaEstaPasta -and $temHerancaFull -and $rank -gt $maxRankComHeranca) {
                    $maxRankComHeranca = $rank
                }
            }

            $escopoTexto = if (($regra.InheritanceFlags -band $flagCI) -eq $flagCI -and ($regra.InheritanceFlags -band $flagOI) -eq $flagOI) {
                "Esta pasta, subpastas e arquivos"
            } elseif ($regra.InheritanceFlags -eq [System.Security.AccessControl.InheritanceFlags]::None) {
                "Somente esta pasta"
            } else {
                $regra.InheritanceFlags.ToString()
            }

            try { $nomeIdentidade = $regra.IdentityReference.Translate([System.Security.Principal.NTAccount]).Value }
            catch { $nomeIdentidade = $sid }

            $regras.Add([PSCustomObject]@{
                Origem        = $origem
                Identidade    = $nomeIdentidade
                Tipo          = $regra.AccessControlType.ToString()
                Permissoes    = $regra.FileSystemRights.ToString()
                Herdada       = if ($regra.IsInherited) { "Sim" } else { "Não" }
                EscopoHeranca = $escopoTexto
            })
        }
    }

    $resumo = if ($temDeny) {
        "Deny encontrado"
    } elseif ($maxRankComHeranca -gt 0 -and $maxRankComHeranca -ge $maxRankEstaPasta) {
        "$(Get-PermissionDisplayName (Get-RankName $maxRankComHeranca)) (Com subpastas)"
    } elseif ($maxRankEstaPasta -gt 0) {
        "$(Get-PermissionDisplayName (Get-RankName $maxRankEstaPasta)) (Somente esta pasta)"
    } else {
        "Sem acesso"
    }

    return [PSCustomObject]@{
        Pasta             = $Path
        Erro              = $null
        HerancaProtegida  = [bool]$acl.AreAccessRulesProtected
        TemDeny           = $temDeny
        MaxRankEstaPasta  = $maxRankEstaPasta
        MaxRankComHeranca = $maxRankComHeranca
        ResumoAcesso      = $resumo
        Regras            = $regras
    }
}

function Invoke-PermissionSimulation {
    param(
        [Parameter(Mandatory)]$UserContext,
        [Parameter(Mandatory)][string]$TargetPath,
        [ValidateSet("Modify", "ReadAndExecute", "ListDirectory")]
        [string]$TargetPermission = "Modify",
        [ValidateSet("ContainerInherit, ObjectInherit", "None")]
        [string]$TargetScope = "ContainerInherit, ObjectInherit",
        [string]$ServidorBase = $script:AppConfig.ServidorBasePadrao,
        [hashtable]$ProgressState = $null
    )

    $rootPath   = Get-AutoRootPath -TargetPath $TargetPath -ServidorBase $ServidorBase
    $cadeia     = Get-DirectoryChain -RootPath $rootPath -TargetPath $TargetPath
    $rootNorm   = $rootPath.TrimEnd('\')
    $targetNorm = $TargetPath.TrimEnd('\')

    $rankDesejado   = Get-PermissionRank -PermissionName $TargetPermission
    $precisaHeranca = ($TargetScope -eq "ContainerInherit, ObjectInherit")
    $nomePermissao  = Get-PermissionDisplayName -PermissionName $TargetPermission
    $nomeEscopo     = Get-ScopeDisplayName -ScopeFlags $TargetScope

    $idx = 0
    $total = $cadeia.Count
    $resultado = foreach ($pasta in $cadeia) {
        $idx++
        if ($ProgressState) {
            $ProgressState.Detalhe = "Verificando ($idx/$total): $(Split-Path -Leaf $pasta)"
        }
        $isDestino = ($pasta -ieq $targetNorm)
        $diag      = Get-FolderUserPermissions -Path $pasta -UserContext $UserContext

        $codigoAcao       = "MANTER"
        $descricao        = ""
        $permissaoAplicar = $null
        $escopoAplicar    = $null
        $substituirNone   = $false

        if ($diag.Erro) {
            $codigoAcao = "ERRO"
            $descricao  = "Erro ao ler ACL: $($diag.Erro)"
        } elseif ($diag.TemDeny) {
            $codigoAcao = "ALERTA_DENY"
            $descricao  = "Alerta: regra Deny encontrada (revisar manualmente)"
        } elseif ($isDestino) {
            if ($precisaHeranca) {
                if ($diag.MaxRankComHeranca -ge $rankDesejado) {
                    $codigoAcao = "MANTER"
                    $descricao  = "Manter (já possui $($diag.ResumoAcesso))"
                } elseif ($diag.MaxRankEstaPasta -ge $rankDesejado) {
                    $codigoAcao       = "APPLY_TARGET"
                    $permissaoAplicar = $TargetPermission
                    $escopoAplicar    = $TargetScope
                    $substituirNone   = $true
                    $descricao        = "Atualizar escopo: $nomePermissao ($nomeEscopo)"
                } else {
                    $codigoAcao       = "APPLY_TARGET"
                    $permissaoAplicar = $TargetPermission
                    $escopoAplicar    = $TargetScope
                    $substituirNone   = ($diag.MaxRankEstaPasta -gt 0)
                    $descricao        = "Adicionar: $nomePermissao ($nomeEscopo)"
                }
            } else {
                if ($diag.MaxRankEstaPasta -ge $rankDesejado) {
                    $codigoAcao = "MANTER"
                    $descricao  = "Manter (já possui $($diag.ResumoAcesso))"
                } else {
                    $codigoAcao       = "APPLY_TARGET"
                    $permissaoAplicar = $TargetPermission
                    $escopoAplicar    = "None"
                    $descricao        = "Adicionar: $nomePermissao ($nomeEscopo)"
                }
            }
        } else {
            # Pasta intermediária: precisa apenas de Ler e Executar (Somente esta pasta)
            if ($diag.MaxRankEstaPasta -ge 2) {
                $codigoAcao = "MANTER"
                $descricao  = "Manter (já possui $($diag.ResumoAcesso))"
            } else {
                $codigoAcao       = "ADD_TRAVERSE"
                $permissaoAplicar = "ReadAndExecute"
                $escopoAplicar    = "None"
                $descricao        = "Adicionar: Ler e Executar (Somente esta pasta)"
            }
        }

        $pastaCurta = if ($pasta -ieq $rootNorm) {
            Split-Path -Leaf $rootNorm
        } else {
            $pastaCurtaPrefix = Split-Path -Leaf $rootNorm
            "$pastaCurtaPrefix\$($pasta.Substring($rootNorm.Length).TrimStart('\'))"
        }

        [PSCustomObject]@{
            CaminhoCompleto  = $pasta
            Pasta            = $pastaCurta
            Papel            = if ($isDestino) { "Destino" } else { "Caminho" }
            AcessoAtual      = $diag.ResumoAcesso
            HerancaQuebrada  = if ($diag.HerancaProtegida) { "Sim" } else { "Não" }
            CodigoAcao       = $codigoAcao
            Acao             = $descricao
            PermissaoAplicar = $permissaoAplicar
            EscopoAplicar    = $escopoAplicar
            SubstituirNone   = $substituirNone
            RaizCalculada    = $rootNorm
            Diagnostico      = $diag
        }
    }

    return @($resultado)
}

function Invoke-ApplyPermissions {
    param(
        [Parameter(Mandatory)][array]$Simulacao,
        [Parameter(Mandatory)]$UserContext,
        [hashtable]$ProgressState = $null
    )

    $resultados = [System.Collections.Generic.List[object]]::new()
    $pendentesTotal = @($Simulacao | Where-Object { $_.CodigoAcao -in @("ADD_TRAVERSE", "APPLY_TARGET") }).Count
    $atualAplicada  = 0

    foreach ($item in $Simulacao) {
        if ($item.CodigoAcao -notin @("ADD_TRAVERSE", "APPLY_TARGET")) {
            $resultados.Add([PSCustomObject]@{
                Caminho = $item.CaminhoCompleto
                Acao    = $item.CodigoAcao
                Status  = "PRESERVADO"
                Antes   = $item.AcessoAtual
                Depois  = $item.AcessoAtual
                Detalhe = $item.Acao
            })
            continue
        }

        $atualAplicada++
        if ($ProgressState) {
            $ProgressState.Detalhe = "Aplicando ACL ($atualAplicada/$pendentesTotal): $(Split-Path -Leaf $item.CaminhoCompleto)`n(Pastas com muitos arquivos podem levar alguns instantes)"
        }

        try {
            $acl = Get-Acl -LiteralPath $item.CaminhoCompleto -ErrorAction Stop

            # Se estiver promovendo de "Somente esta pasta" para "Com subpastas", remove apenas
            # a regra individual explícita anterior de escopo None (preserva grupos e regras herdadas)
            if ($item.SubstituirNone -and $item.EscopoAplicar -eq "ContainerInherit, ObjectInherit") {
                foreach ($regraExistente in @($acl.Access)) {
                    if ($regraExistente.IsInherited) { continue }
                    if ($regraExistente.AccessControlType -ne 'Allow') { continue }
                    if ($regraExistente.InheritanceFlags -ne [System.Security.AccessControl.InheritanceFlags]::None) { continue }
                    try {
                        $sidRegra = $regraExistente.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value
                        if ($sidRegra -eq $UserContext.UserSID) {
                            [void]$acl.RemoveAccessRule($regraExistente)
                        }
                    } catch { }
                }
            }

            $novaRegra = New-Object System.Security.AccessControl.FileSystemAccessRule(
                $UserContext.ContaCompleta,
                $item.PermissaoAplicar,
                $item.EscopoAplicar,
                "None",
                "Allow"
            )

            $acl.AddAccessRule($novaRegra)
            Set-Acl -LiteralPath $item.CaminhoCompleto -AclObject $acl -ErrorAction Stop

            $diagDepois = Get-FolderUserPermissions -Path $item.CaminhoCompleto -UserContext $UserContext

            $resultados.Add([PSCustomObject]@{
                Caminho = $item.CaminhoCompleto
                Acao    = $item.CodigoAcao
                Status  = "SUCESSO"
                Antes   = $item.AcessoAtual
                Depois  = $diagDepois.ResumoAcesso
                Detalhe = $item.Acao
            })
        } catch {
            $resultados.Add([PSCustomObject]@{
                Caminho = $item.CaminhoCompleto
                Acao    = $item.CodigoAcao
                Status  = "ERRO"
                Antes   = $item.AcessoAtual
                Depois  = $item.AcessoAtual
                Detalhe = $_.Exception.Message
            })
        }
    }

    return $resultados
}

function Get-DirectoryStructureSummary {
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [hashtable]$ProgressState = $null
    )

    if ($ProgressState) { $ProgressState.Detalhe = "Listando subpastas de $(Split-Path -Leaf $RootPath)..." }
    $pastas = @($RootPath) + @(Get-ChildItem -LiteralPath $RootPath -Directory -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -ExpandProperty FullName)

    $idx = 0
    $total = $pastas.Count
    $lista = foreach ($p in $pastas) {
        $idx++
        if ($ProgressState) { $ProgressState.Detalhe = "Analisando ($idx/$total): $(Split-Path -Leaf $p)" }
        try {
            $acl = Get-Acl -LiteralPath $p -ErrorAction Stop
            $temDeny = ($acl.Access | Where-Object { $_.AccessControlType -eq 'Deny' }).Count -gt 0
            [PSCustomObject]@{
                Pasta           = if ($p -ieq $RootPath) { "[PASTA SELECIONADA] $(Split-Path -Leaf $p)" } else { Split-Path -Leaf $p }
                CaminhoCompleto = $p
                HerancaQuebrada = if ($acl.AreAccessRulesProtected) { "Sim" } else { "Não" }
                TotalRegras     = $acl.Access.Count
                PossuiDeny      = if ($temDeny) { "Sim" } else { "Não" }
            }
        } catch {
            [PSCustomObject]@{
                Pasta           = Split-Path -Leaf $p
                CaminhoCompleto = $p
                HerancaQuebrada = "Erro"
                TotalRegras     = 0
                PossuiDeny      = "Erro"
            }
        }
    }

    return @($lista)
}
