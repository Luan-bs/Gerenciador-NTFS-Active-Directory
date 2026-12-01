# Serviço de integração com o Active Directory

function Test-ADEnvironment {
    try {
        if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
            throw "Módulo ActiveDirectory (RSAT) não está instalado nesta máquina."
        }
        Import-Module ActiveDirectory -ErrorAction Stop
        $dc = Get-ADDomainController -Discover -ErrorAction Stop
        return [PSCustomObject]@{
            Sucesso = $true
            DC      = $dc.HostName
            Dominio = (Get-ADDomain).NetBIOSName
            Erro    = $null
        }
    } catch {
        return [PSCustomObject]@{
            Sucesso = $false
            DC      = $null
            Dominio = $null
            Erro    = $_.Exception.Message
        }
    }
}

function Search-ADUsers {
    param(
        [Parameter(Mandatory)]
        [string]$Termo
    )

    $limpo = $Termo.Trim().Replace("'", "''")
    if ([string]::IsNullOrWhiteSpace($limpo)) { return @() }

    $filtro = "SamAccountName -like '*$limpo*' -or Name -like '*$limpo*'"
    $usuarios = @(Get-ADUser -Filter $filtro -Properties DisplayName, Enabled, PrimaryGroupID, Department | Sort-Object Name)

    $lista = foreach ($u in $usuarios) {
        $depto  = if ([string]::IsNullOrWhiteSpace($u.Department)) { "Sem departamento" } else { $u.Department }
        $status = if ($u.Enabled) { "Ativo" } else { "Desativado" }

        [PSCustomObject]@{
            ADUser        = $u
            Nome          = $u.Name
            Login         = $u.SamAccountName
            Departamento  = $depto
            Status        = $status
            Ativo         = [bool]$u.Enabled
            TextoExibicao = "$($u.Name)  |  $($u.SamAccountName)  |  $depto  |  $status"
        }
    }

    return @($lista)
}

function Get-ADUserIdentityContext {
    param(
        $ADUser,
        [string]$SamAccountName
    )

    if (-not $ADUser -or -not $ADUser.SID -or -not $ADUser.PrimaryGroupID) {
        $login = if ($SamAccountName) { $SamAccountName } elseif ($ADUser) { $ADUser.SamAccountName } else { throw "Usuário não informado." }
        $ADUser = Get-ADUser -Identity $login -Properties DisplayName, Enabled, PrimaryGroupID, Department -ErrorAction Stop
    }

    $domain = Get-ADDomain
    $primaryGroupSID = "$($domain.DomainSID.Value)-$($ADUser.PrimaryGroupID)"
    $grupos = @(Get-ADGroup -LDAPFilter "(member:1.2.840.113556.1.4.1941:=$($ADUser.DistinguishedName))" | Sort-Object Name)

    $sidSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    [void]$sidSet.Add($ADUser.SID.Value)
    [void]$sidSet.Add($primaryGroupSID)
    # Well-Known SIDs que todo usuário autenticado do domínio possui automaticamente
    [void]$sidSet.Add("S-1-5-11")     # NT AUTHORITY\Authenticated Users (Usuários Autenticados)
    [void]$sidSet.Add("S-1-1-0")      # Everyone (Todos)
    [void]$sidSet.Add("S-1-5-32-545") # BUILTIN\Users (Usuários)
    foreach ($g in $grupos) { [void]$sidSet.Add($g.SID.Value) }

    return [PSCustomObject]@{
        User            = $ADUser
        ContaCompleta   = "$($domain.NetBIOSName)\$($ADUser.SamAccountName)"
        UserSID         = $ADUser.SID.Value
        PrimaryGroupSID = $primaryGroupSID
        Grupos          = $grupos
        TodosSIDs       = $sidSet
    }
}
