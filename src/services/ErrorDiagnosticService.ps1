# Serviço de diagnóstico amigável e formatação de relatórios de erro

function Get-FriendlyErrorDiagnosis {
    param(
        [string]$ErrorMessage
    )

    $msg = if ($null -eq $ErrorMessage) { "" } else { $ErrorMessage.Trim() }

    if ($msg -match "relação de confiança|relacao de confianca|trust relationship") {
        return [PSCustomObject]@{
            Codigo          = "AD_TRUST_BROKEN"
            Titulo          = "Falha na relação de confiança com o domínio"
            CausaProvavel   = "A estação de trabalho ($env:COMPUTERNAME) perdeu o canal seguro com o Controlador de Domínio. Não é um problema na pasta nem no usuário alvo."
            AcaoRecomendada = "1. Execute no PowerShell (Admin) desta estação: Test-ComputerSecureChannel -Repair -Credential (Get-Credential)`n2. Se não resolver, remova a estação do domínio, reinicie e ingresse novamente no domínio."
        }
    }

    if ($msg -match "Acesso negado|Access is denied|UnauthorizedAccess|operação não autorizada|operacao nao autorizada|unauthorized operation|PrivilegeNotHeld") {
        return [PSCustomObject]@{
            Codigo          = "ACCESS_DENIED"
            Titulo          = "Acesso negado ao alterar permissões"
            CausaProvavel   = "A conta do operador ($env:USERDOMAIN\$env:USERNAME) não possui permissão NTFS de Controle Total/Alterar Permissões nesta pasta ou a pasta tem proteção/proprietário restrito."
            AcaoRecomendada = "1. Verifique se o operador pertence ao grupo administrativo com controle sobre o servidor de arquivos.`n2. Confira se o programa foi aberto como Administrador e se não há regra de Deny na pasta."
        }
    }

    if ($msg -match "não pôde localizar|nao pode localizar|Could not find|caminho da rede não foi encontrado|network path was not found|does not exist|não existe|nao existe|DirectoryNotFound") {
        return [PSCustomObject]@{
            Codigo          = "PATH_NOT_FOUND"
            Titulo          = "Pasta ou servidor de arquivos inacessível"
            CausaProvavel   = "O caminho informado não existe mais, foi renomeado/movido ou o servidor de arquivos está temporariamente inacessível pela rede."
            AcaoRecomendada = "1. Teste abrir o caminho diretamente no Explorador de Arquivos.`n2. Verifique a conectividade de rede/VPN com o servidor de arquivos e tente novamente."
        }
    }

    if ($msg -match "PathTooLong|muito longo|too long|260|248") {
        return [PSCustomObject]@{
            Codigo          = "PATH_TOO_LONG"
            Titulo          = "Caminho de pasta muito longo"
            CausaProvavel   = "O caminho completo excede o limite padrão de caracteres suportado pela API do Windows."
            AcaoRecomendada = "Aplique a permissão diretamente no servidor de arquivos (caminho local mais curto) ou utilize um mapeamento mais próximo da pasta destino."
        }
    }

    if ($msg -match "IdentityNotMapped|não foi possível traduzir|nao foi possivel traduzir|identity references could not be translated|No mapping between account names") {
        return [PSCustomObject]@{
            Codigo          = "IDENTITY_NOT_MAPPED"
            Titulo          = "Não foi possível validar a conta no Active Directory"
            CausaProvavel   = "A conta de usuário ou grupo não pôde ser traduzida para SID no Active Directory (conta excluída, renomeada recentemente ou falha momentânea de comunicação com o DC)."
            AcaoRecomendada = "1. Confirme no AD se o usuário ainda existe e está ativo.`n2. Verifique a comunicação desta estação com o Controlador de Domínio."
        }
    }

    if ($msg -match "ActiveDirectoryServerDown|Unable to contact the server|servidor não está operacional|server is not operational|LDAP") {
        return [PSCustomObject]@{
            Codigo          = "AD_UNAVAILABLE"
            Titulo          = "Falha de comunicação com o Active Directory"
            CausaProvavel   = "Não foi possível conectar ao Controlador de Domínio (problema de rede, VPN, DNS ou serviço AD indisponível)."
            AcaoRecomendada = "1. Verifique rede/VPN e DNS da estação.`n2. Teste conectividade com o Controlador de Domínio e tente novamente."
        }
    }

    return [PSCustomObject]@{
        Codigo          = "GENERIC_ERROR"
        Titulo          = "Erro inesperado durante a operação"
        CausaProvavel   = "O Windows ou o servidor de arquivos retornou uma exceção não mapeada durante o processamento."
        AcaoRecomendada = "Clique em 'Copiar Relatório' e envie os detalhes abaixo para a equipe de Infraestrutura / TI junto com o arquivo de log."
    }
}

function Format-ErrorReport {
    param(
        [string]$Operacao = "Aplicação de Permissões",
        [string]$Versao = "",
        [string]$Operador = "$env:USERDOMAIN\$env:USERNAME",
        [string]$Estacao = $env:COMPUTERNAME,
        [string]$UsuarioAlvo = "",
        [string]$Destino = "",
        [string]$Permissao = "",
        [string]$Escopo = "",
        [string]$BackupPath = "",
        [string]$LogPath = "",
        [array]$ItensErro = @(),
        [string]$ErroUnico = ""
    )

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("=== RELATÓRIO DE ERRO - GERENCIADOR_AD ===")
    [void]$sb.AppendLine("Data/Hora : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    if ($Versao)      { [void]$sb.AppendLine("Versão    : $Versao") }
    [void]$sb.AppendLine("Operação  : $Operacao")
    [void]$sb.AppendLine("Operador  : $Operador")
    [void]$sb.AppendLine("Estação   : $Estacao")
    if ($UsuarioAlvo) { [void]$sb.AppendLine("Usuário   : $UsuarioAlvo") }
    if ($Destino)     { [void]$sb.AppendLine("Destino   : $Destino") }
    if ($Permissao)   { [void]$sb.AppendLine("Permissão : $Permissao ($Escopo)") }
    if ($BackupPath)  { [void]$sb.AppendLine("Backup    : $BackupPath") }
    if ($LogPath)     { [void]$sb.AppendLine("Log       : $LogPath") }
    [void]$sb.AppendLine("")

    if ($ItensErro -and $ItensErro.Count -gt 0) {
        [void]$sb.AppendLine("--- DETALHES DOS ERROS ($($ItensErro.Count)) ---")
        $idx = 0
        foreach ($item in $ItensErro) {
            $idx++
            $det = ($item.Detalhe -replace "`r?`n", " ").Trim()
            $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $det
            [void]$sb.AppendLine("[$idx] Pasta: $($item.Caminho)")
            [void]$sb.AppendLine("    Diagnóstico : $($diag.Titulo) [$($diag.Codigo)]")
            [void]$sb.AppendLine("    Causa       : $($diag.CausaProvavel)")
            [void]$sb.AppendLine("    Ação        : $($diag.AcaoRecomendada -replace "`n", ' ')")
            [void]$sb.AppendLine("    Erro Técnico: $det")
            [void]$sb.AppendLine("")
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($ErroUnico)) {
        $det = ($ErroUnico -replace "`r?`n", " ").Trim()
        $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $det
        [void]$sb.AppendLine("--- DIAGNÓSTICO ---")
        [void]$sb.AppendLine("Diagnóstico : $($diag.Titulo) [$($diag.Codigo)]")
        [void]$sb.AppendLine("Causa       : $($diag.CausaProvavel)")
        [void]$sb.AppendLine("Ação        : $($diag.AcaoRecomendada -replace "`n", ' ')")
        [void]$sb.AppendLine("Erro Técnico: $det")
    }

    return $sb.ToString().TrimEnd()
}
