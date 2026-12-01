# Console CLI de diagnóstico para desenvolvimento (acionado via Main.ps1 -Dev)

function Show-DevUserContext {
    param([Parameter(Mandatory)]$UserContext)

    Write-Host "`n=== CONTEXTO AD ===" -ForegroundColor Cyan
    Write-Host "Conta:         $($UserContext.ContaCompleta)"
    Write-Host "UserSID:       $($UserContext.UserSID)"
    Write-Host "PrimaryGroup:  $($UserContext.PrimaryGroupSID)"
    Write-Host "Grupos AD:     $($UserContext.Grupos.Count)"
    Write-Host "Total SIDs:    $($UserContext.TodosSIDs.Count) (inclui S-1-5-11, S-1-1-0, S-1-5-32-545)"
    foreach ($g in $UserContext.Grupos) {
        Write-Host ("  - {0} ({1}) [{2}]" -f $g.Name, $g.GroupScope, $g.SID.Value) -ForegroundColor DarkGray
    }
}

function Show-DevRawAcl {
    param(
        [Parameter(Mandatory)][string]$Path,
        $UserContext = $null
    )

    Write-Host "`n=== ACL CRUA: $Path ===" -ForegroundColor Yellow
    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        Write-Host "Herança Protegida: $($acl.AreAccessRulesProtected) | Total Regras: $($acl.Access.Count)"
        foreach ($r in $acl.Access) {
            try { $sid = $r.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value }
            catch { $sid = $r.IdentityReference.Value }

            $match = if ($UserContext) { $UserContext.TodosSIDs.Contains($sid) } else { $false }
            $cor   = if ($match) { "Green" } else { "DarkGray" }
            $hex   = "0x{0:X8}" -f ([int]$r.FileSystemRights)

            Write-Host ("  [Match={0,-5}] ID='{1}' | SID='{2}' | {3} | {4} ({5}) | Inh={6} | Prop={7} | Herdada={8}" -f `
                $match, $r.IdentityReference.Value, $sid, $r.AccessControlType, $r.FileSystemRights, $hex, `
                $r.InheritanceFlags, $r.PropagationFlags, $r.IsInherited) -ForegroundColor $cor
        }
    } catch {
        Write-Host "  ERRO AO LER ACL: $($_.Exception.Message)" -ForegroundColor Red
    }
}

function Invoke-DevSimulationReport {
    param(
        [Parameter(Mandatory)][string]$Usuario,
        [Parameter(Mandatory)][string]$Destino,
        [string]$Permissao = "Modify",
        [string]$Escopo = "ContainerInherit, ObjectInherit",
        [switch]$VerboseAcl,
        [Parameter(Mandatory)]$Config
    )

    $encontrados = @(Search-ADUsers -Termo $Usuario)
    if ($encontrados.Count -eq 0) {
        Write-Host "Nenhum usuário encontrado para '$Usuario'." -ForegroundColor Red
        return
    }

    $sel = $encontrados[0]
    if ($encontrados.Count -gt 1) {
        Write-Host "Múltiplos usuários encontrados, usando o primeiro: $($sel.TextoExibicao)" -ForegroundColor Yellow
    } else {
        Write-Host "Usuário: $($sel.TextoExibicao)" -ForegroundColor Green
    }

    $ctx = Get-ADUserIdentityContext -ADUser $sel.ADUser
    Show-DevUserContext -UserContext $ctx

    $destinoResolvido = Resolve-DirectoryInput -Entrada $Destino -ServidorBase $Config.ServidorBasePadrao
    if (-not (Test-ValidDirectory -Path $destinoResolvido)) {
        Write-Host "`nCaminho inválido ou inacessível: $destinoResolvido" -ForegroundColor Red
        return
    }

    $raiz = Get-AutoRootPath -TargetPath $destinoResolvido -ServidorBase $Config.ServidorBasePadrao
    Write-Host "`n=== SIMULAÇÃO ===" -ForegroundColor Cyan
    Write-Host "Raiz Automática: $raiz"
    Write-Host "Destino:         $destinoResolvido"
    Write-Host "Permissão:       $Permissao | Escopo: $Escopo`n"

    $sim = Invoke-PermissionSimulation `
        -UserContext $ctx `
        -TargetPath $destinoResolvido `
        -TargetPermission $Permissao `
        -TargetScope $Escopo `
        -ServidorBase $Config.ServidorBasePadrao

    foreach ($item in $sim) {
        $cor = switch ($item.CodigoAcao) {
            "MANTER"       { "Green" }
            "ALERTA_DENY"  { "Red" }
            "ERRO"         { "Red" }
            default        { "Yellow" }
        }
        Write-Host ("[{0,-12}] ({1,-7}) {2}" -f $item.CodigoAcao, $item.Papel, $item.Pasta) -ForegroundColor $cor
        Write-Host ("               Atual: {0} | Herança Quebrada: {1} | Ação: {2}" -f $item.AcessoAtual, $item.HerancaQuebrada, $item.Acao) -ForegroundColor Gray

        if ($VerboseAcl -or $item.CodigoAcao -ne "MANTER") {
            Show-DevRawAcl -Path $item.CaminhoCompleto -UserContext $ctx
        }
    }
}

function Start-DevCli {
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$ADCheck,
        [string]$Usuario,
        [string]$Destino,
        [string]$Permissao = "Modify",
        [string]$Escopo = "ContainerInherit, ObjectInherit",
        [switch]$VerboseAcl
    )

    Write-Host "=======================================================" -ForegroundColor Cyan
    Write-Host "  Gerenciador_AD v$($Config.AppVersion) - MODO DEV CLI" -ForegroundColor White
    Write-Host "  Domínio: $($ADCheck.Dominio) | DC: $($ADCheck.DC) | Operador: $env:USERNAME" -ForegroundColor DarkGray
    Write-Host "=======================================================" -ForegroundColor Cyan

    # Execução direta (não-interativa) se usuário e destino forem informados
    if (-not [string]::IsNullOrWhiteSpace($Usuario) -and -not [string]::IsNullOrWhiteSpace($Destino)) {
        Invoke-DevSimulationReport `
            -Usuario $Usuario `
            -Destino $Destino `
            -Permissao $Permissao `
            -Escopo $Escopo `
            -VerboseAcl:$VerboseAcl `
            -Config $Config
        return
    }

    # Menu interativo para debug
    do {
        Write-Host "`n--- MENU DEV ---" -ForegroundColor Yellow
        Write-Host "  [1] Simular e diagnosticar caminho (mostra ACL crua se houver alteração/erro)"
        Write-Host "  [2] Inspecionar ACL crua de uma pasta (todas as regras + SID + Hex)"
        Write-Host "  [3] Inspecionar contexto AD de um usuário (SIDs e grupos)"
        Write-Host "  [0] Sair"
        $op = Read-Host "`nOpção"

        switch ($op) {
            "1" {
                $u = Read-Host "Usuário (login ou nome)"
                $d = Read-Host "Pasta destino (atalho \EMPRESA\... ou caminho completo)"
                $p = Read-Host "Permissão [Modify / ReadAndExecute / ListDirectory] (Enter = Modify)"
                if ([string]::IsNullOrWhiteSpace($p)) { $p = "Modify" }
                $e = Read-Host "Escopo [1 = Com subpastas, 2 = Somente esta pasta] (Enter = 1)"
                $escopoVal = if ($e -eq "2") { "None" } else { "ContainerInherit, ObjectInherit" }
                $v = Read-Host "Mostrar ACL crua de TODAS as pastas? [s/N]"
                Invoke-DevSimulationReport -Usuario $u -Destino $d -Permissao $p -Escopo $escopoVal -VerboseAcl:($v -match '^[sS]$') -Config $Config
            }
            "2" {
                $d = Read-Host "Pasta (atalho \EMPRESA\... ou caminho completo)"
                $u = Read-Host "Usuário para destacar Match (opcional, Enter para pular)"
                $res = Resolve-DirectoryInput -Entrada $d -ServidorBase $Config.ServidorBasePadrao
                $ctx = $null
                if (-not [string]::IsNullOrWhiteSpace($u)) {
                    $found = @(Search-ADUsers -Termo $u)
                    if ($found.Count -gt 0) { $ctx = Get-ADUserIdentityContext -ADUser $found[0].ADUser }
                }
                Show-DevRawAcl -Path $res -UserContext $ctx
            }
            "3" {
                $u = Read-Host "Usuário (login ou nome)"
                $found = @(Search-ADUsers -Termo $u)
                if ($found.Count -eq 0) {
                    Write-Host "Nenhum usuário encontrado." -ForegroundColor Red
                } else {
                    $ctx = Get-ADUserIdentityContext -ADUser $found[0].ADUser
                    Show-DevUserContext -UserContext $ctx
                }
            }
        }
    } while ($op -ne "0")
}
