# Controlador principal da interface gráfica WPF do Gerenciador_AD

function Start-MainController {
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$ADCheck
    )

    [xml]$xaml = Get-Content -LiteralPath $Config.XamlPath -Raw -Encoding UTF8
    $reader    = New-Object System.Xml.XmlNodeReader $xaml
    $window    = [Windows.Markup.XamlReader]::Load($reader)

    # Cabeçalho, status e overlays
    $TxtVersao         = $window.FindName("TxtVersao")
    $TxtAmbiente       = $window.FindName("TxtAmbiente")
    $TxtStatus         = $window.FindName("TxtStatus")
    $LoadingOverlay    = $window.FindName("LoadingOverlay")
    $TxtLoadingTitulo  = $window.FindName("TxtLoadingTitulo")
    $TxtLoadingDetalhe = $window.FindName("TxtLoadingDetalhe")

    $FeedbackOverlay          = $window.FindName("FeedbackOverlay")
    $BorderFeedbackHeader     = $window.FindName("BorderFeedbackHeader")
    $TxtFeedbackTitulo        = $window.FindName("TxtFeedbackTitulo")
    $TxtFeedbackSubtitulo     = $window.FindName("TxtFeedbackSubtitulo")
    $PanelFeedbackDiagnostico = $window.FindName("PanelFeedbackDiagnostico")
    $TxtFeedbackCausa         = $window.FindName("TxtFeedbackCausa")
    $TxtFeedbackAcao          = $window.FindName("TxtFeedbackAcao")
    $TxtFeedbackDetalhes      = $window.FindName("TxtFeedbackDetalhes")
    $BtnFeedbackCopiar        = $window.FindName("BtnFeedbackCopiar")
    $BtnFeedbackAbrirLog      = $window.FindName("BtnFeedbackAbrirLog")
    $BtnFeedbackFechar        = $window.FindName("BtnFeedbackFechar")

    $TxtVersao.Text   = "v$($Config.AppVersion)"
    $TxtAmbiente.Text = "Domínio: $($ADCheck.Dominio)  |  DC: $($ADCheck.DC)  |  Operador: $env:USERNAME"

    # Controles - Aba 1: Nova Liberação
    $TxtBuscaUsuario  = $window.FindName("TxtBuscaUsuario")
    $BtnBuscarUsuario = $window.FindName("BtnBuscarUsuario")
    $CboUsuarios      = $window.FindName("CboUsuarios")
    $BtnVerGrupos     = $window.FindName("BtnVerGrupos")
    $TxtDestino       = $window.FindName("TxtDestino")
    $BtnBrowseDestino = $window.FindName("BtnBrowseDestino")
    $CboPermissao     = $window.FindName("CboPermissao")
    $CboEscopo        = $window.FindName("CboEscopo")
    $BtnSimular       = $window.FindName("BtnSimular")
    $BtnAplicar       = $window.FindName("BtnAplicar")
    $GridSimulacao    = $window.FindName("GridSimulacao")
    $TxtResumo        = $window.FindName("TxtResumo")
    $BtnVerUltimoErro = $window.FindName("BtnVerUltimoErro")

    # Controles - Aba 2: Consultar Usuário
    $TxtConsultaBusca       = $window.FindName("TxtConsultaBusca")
    $BtnConsultaBuscar      = $window.FindName("BtnConsultaBuscar")
    $CboConsultaUsuarios    = $window.FindName("CboConsultaUsuarios")
    $TxtConsultaPasta       = $window.FindName("TxtConsultaPasta")
    $BtnConsultaBrowse      = $window.FindName("BtnConsultaBrowse")
    $BtnExecutarConsulta    = $window.FindName("BtnExecutarConsulta")
    $TxtConsultaInfo        = $window.FindName("TxtConsultaInfo")
    $GridConsultaPermissoes = $window.FindName("GridConsultaPermissoes")
    $GridConsultaGrupos     = $window.FindName("GridConsultaGrupos")

    # Controles - Aba 3: Analisar Estrutura
    $TxtEstruturaPasta    = $window.FindName("TxtEstruturaPasta")
    $BtnEstruturaBrowse   = $window.FindName("BtnEstruturaBrowse")
    $BtnAnalisarEstrutura = $window.FindName("BtnAnalisarEstrutura")
    $GridEstrutura        = $window.FindName("GridEstrutura")

    # Controles - Aba 4: Restaurar Backup
    $BtnAtualizarBackups = $window.FindName("BtnAtualizarBackups")
    $BtnRestaurarBackup  = $window.FindName("BtnRestaurarBackup")
    $GridBackups         = $window.FindName("GridBackups")
    $GridBackupItens     = $window.FindName("GridBackupItens")

    # Controles - Aba 5: Histórico
    $TxtFiltroUsuario      = $window.FindName("TxtFiltroUsuario")
    $TxtFiltroOperador     = $window.FindName("TxtFiltroOperador")
    $TxtFiltroData         = $window.FindName("TxtFiltroData")
    $BtnFiltrarHist        = $window.FindName("BtnFiltrarHist")
    $BtnAtualizarHist      = $window.FindName("BtnAtualizarHist")
    $BtnVerErroHist        = $window.FindName("BtnVerErroHist")
    $GridHistorico         = $window.FindName("GridHistorico")
    $GridHistoricoDetalhes = $window.FindName("GridHistoricoDetalhes")

    # Estado da sessão
    $state = [PSCustomObject]@{
        UsuariosLiberacao = @()
        UsuariosConsulta  = @()
        CtxAtual          = $null
        SimulacaoAtual    = $null
        PermissaoAtual    = $null
        EscopoAtual       = $null
        BackupsCarregados = @()
        LogsCarregados    = @()
        AsyncJob          = $null
        FeedbackLogPath   = $null
        UltimoFeedback    = $null
    }

    # Helper: Converter hex para Brush WPF
    $brushConverter = New-Object System.Windows.Media.BrushConverter
    $toBrush = {
        param([string]$Hex)
        return $brushConverter.ConvertFromString($Hex)
    }

    # Helper: Exibir modal de diagnóstico / resultado na tela
    $showFeedbackModal = {
        param(
            [ValidateSet("Erro", "Aviso", "Sucesso")]
            [string]$Tipo = "Erro",
            [string]$Titulo = "Erro na Operação",
            [string]$Subtitulo = "",
            [string]$Causa = "",
            [string]$Acao = "",
            [string]$Relatorio = "",
            [string]$LogPath = ""
        )

        switch ($Tipo) {
            "Erro" {
                $BorderFeedbackHeader.Background     = & $toBrush "#DC2626"
                $TxtFeedbackSubtitulo.Foreground     = & $toBrush "#FEE2E2"
                $PanelFeedbackDiagnostico.Background = & $toBrush "#FEF2F2"
                $PanelFeedbackDiagnostico.BorderBrush = & $toBrush "#FECACA"
            }
            "Aviso" {
                $BorderFeedbackHeader.Background     = & $toBrush "#D97706"
                $TxtFeedbackSubtitulo.Foreground     = & $toBrush "#FEF3C7"
                $PanelFeedbackDiagnostico.Background = & $toBrush "#FFFBEB"
                $PanelFeedbackDiagnostico.BorderBrush = & $toBrush "#FDE68A"
            }
            "Sucesso" {
                $BorderFeedbackHeader.Background     = & $toBrush "#16A34A"
                $TxtFeedbackSubtitulo.Foreground     = & $toBrush "#DCFCE7"
                $PanelFeedbackDiagnostico.Background = & $toBrush "#F0FDF4"
                $PanelFeedbackDiagnostico.BorderBrush = & $toBrush "#BBF7D0"
            }
        }

        $TxtFeedbackTitulo.Text    = $Titulo
        $TxtFeedbackSubtitulo.Text = $Subtitulo
        $TxtFeedbackCausa.Text     = $Causa
        $TxtFeedbackAcao.Text      = $Acao
        $TxtFeedbackDetalhes.Text  = $Relatorio

        if ([string]::IsNullOrWhiteSpace($Causa) -and [string]::IsNullOrWhiteSpace($Acao)) {
            $PanelFeedbackDiagnostico.Visibility = [System.Windows.Visibility]::Collapsed
        } else {
            $PanelFeedbackDiagnostico.Visibility = [System.Windows.Visibility]::Visible
        }

        $state.FeedbackLogPath = $LogPath
        if (-not [string]::IsNullOrWhiteSpace($LogPath) -and (Test-Path -LiteralPath $LogPath)) {
            $BtnFeedbackAbrirLog.Visibility = [System.Windows.Visibility]::Visible
        } else {
            $BtnFeedbackAbrirLog.Visibility = [System.Windows.Visibility]::Collapsed
        }

        $BtnFeedbackCopiar.Content = "Copiar Relatório"
        $FeedbackOverlay.Visibility = [System.Windows.Visibility]::Visible
    }

    $BtnFeedbackFechar.Add_Click({
        $FeedbackOverlay.Visibility = [System.Windows.Visibility]::Collapsed
    })

    $BtnFeedbackCopiar.Add_Click({
        try {
            [System.Windows.Clipboard]::SetText($TxtFeedbackDetalhes.Text)
            $BtnFeedbackCopiar.Content = "Copiado!"
            $TxtStatus.Text = "Relatório de diagnóstico copiado para a área de transferência."
        } catch {
            [System.Windows.MessageBox]::Show("Não foi possível copiar automaticamente. Selecione o texto no quadro e pressione Ctrl+C.", "Aviso", "OK", "Warning") | Out-Null
        }
    })

    $BtnFeedbackAbrirLog.Add_Click({
        if (-not [string]::IsNullOrWhiteSpace($state.FeedbackLogPath) -and (Test-Path -LiteralPath $state.FeedbackLogPath)) {
            Start-Process explorer.exe -ArgumentList "/select,`"$($state.FeedbackLogPath)`""
        }
    })

    $BtnVerUltimoErro.Add_Click({
        if ($state.UltimoFeedback) {
            $f = $state.UltimoFeedback
            & $showFeedbackModal -Tipo $f.Tipo -Titulo $f.Titulo -Subtitulo $f.Subtitulo -Causa $f.Causa -Acao $f.Acao -Relatorio $f.Relatorio -LogPath $f.LogPath
        }
    })

    # Timer de monitoramento de tarefas assíncronas (mantém a UI responsiva)
    $asyncTimer = New-Object System.Windows.Threading.DispatcherTimer
    $asyncTimer.Interval = [TimeSpan]::FromMilliseconds(100)
    $asyncTimer.Add_Tick({
        $job = $state.AsyncJob
        if (-not $job) {
            $asyncTimer.Stop()
            return
        }

        $TxtLoadingDetalhe.Text = $job.Progress.Detalhe
        $TxtStatus.Text         = ($job.Progress.Detalhe -replace "`r?`n", " ")

        if ($job.Handle.IsCompleted) {
            $asyncTimer.Stop()
            $LoadingOverlay.Visibility = [System.Windows.Visibility]::Collapsed
            $window.Cursor = [System.Windows.Input.Cursors]::Arrow

            $retorno = $null
            $erroFatal = $null
            try {
                $saida = $job.PowerShell.EndInvoke($job.Handle)
                if ($saida -and $saida.Count -gt 0) {
                    $retorno = $saida[$saida.Count - 1]
                }
            } catch {
                $erroFatal = $_.Exception.Message
            } finally {
                try { $job.PowerShell.Dispose() } catch { }
                $state.AsyncJob = $null
            }

            if ($erroFatal) {
                $TxtStatus.Text = "Erro na operação."
                $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $erroFatal
                $rel  = Format-ErrorReport -Operacao $job.Titulo -Versao $Config.AppVersion -ErroUnico $erroFatal
                & $showFeedbackModal -Tipo "Erro" -Titulo $diag.Titulo -Subtitulo "Falha durante: $($job.Titulo)" -Causa $diag.CausaProvavel -Acao $diag.AcaoRecomendada -Relatorio $rel
            } elseif ($retorno -and -not $retorno.Ok) {
                $TxtStatus.Text = "Erro na operação."
                $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $retorno.Error
                $rel  = Format-ErrorReport -Operacao $job.Titulo -Versao $Config.AppVersion -ErroUnico $retorno.Error
                & $showFeedbackModal -Tipo "Erro" -Titulo $diag.Titulo -Subtitulo "Falha durante: $($job.Titulo)" -Causa $diag.CausaProvavel -Acao $diag.AcaoRecomendada -Relatorio $rel
            } elseif ($job.OnComplete) {
                & $job.OnComplete $retorno.Result
            }
        }
    })

    # Helper: Executar tarefa em background runspace com tela de loading
    $runAsyncTask = {
        param(
            [string]$Titulo,
            [string]$DetalheInicial,
            [string]$WorkCode,
            [hashtable]$Params = @{},
            [scriptblock]$OnComplete
        )

        if ($state.AsyncJob) { return }

        $progress = [hashtable]::Synchronized(@{
            Detalhe = $DetalheInicial
        })

        $TxtLoadingTitulo.Text     = $Titulo
        $TxtLoadingDetalhe.Text    = $DetalheInicial
        $TxtStatus.Text            = $DetalheInicial
        $LoadingOverlay.Visibility = [System.Windows.Visibility]::Visible
        $window.Cursor             = [System.Windows.Input.Cursors]::Wait

        $ps = [powershell]::Create()
        [void]$ps.AddScript({
            param($BaseDir, $WorkCode, $Params, $ProgressState)
            try {
                Import-Module ActiveDirectory -ErrorAction Stop
                . "$BaseDir\src\config\AppConfig.ps1"
                . "$BaseDir\src\services\ActiveDirectoryService.ps1"
                . "$BaseDir\src\services\DirectoryService.ps1"
                . "$BaseDir\src\services\PermissionService.ps1"
                . "$BaseDir\src\services\BackupService.ps1"
                . "$BaseDir\src\services\AuditService.ps1"
                . "$BaseDir\src\services\ErrorDiagnosticService.ps1"

                $sb = [scriptblock]::Create($WorkCode)
                $res = & $sb $Params $ProgressState
                return [PSCustomObject]@{ Ok = $true; Result = $res; Error = $null }
            } catch {
                return [PSCustomObject]@{ Ok = $false; Result = $null; Error = $_.Exception.Message }
            }
        }).AddArgument($Config.BaseDir).AddArgument($WorkCode).AddArgument($Params).AddArgument($progress)

        $handle = $ps.BeginInvoke()
        $state.AsyncJob = [PSCustomObject]@{
            Titulo     = $Titulo
            PowerShell = $ps
            Handle     = $handle
            Progress   = $progress
            OnComplete = $OnComplete
        }
        $asyncTimer.Start()
    }

    # Auxiliar: Seletor de pasta do Windows
    $showFolderPicker = {
        param([string]$InitialPath)
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $resolvido = Resolve-DirectoryInput -Entrada $InitialPath -ServidorBase $Config.ServidorBasePadrao
        if (Test-ValidDirectory -Path $resolvido) {
            $dlg.SelectedPath = $resolvido
        }
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dlg.SelectedPath
        }
        return $null
    }

    # Auxiliar: Carregar Backups
    $carregarBackups = {
        $state.BackupsCarregados = @(Get-AclBackups -BackupRoot $Config.BackupRoot)
        $GridBackups.ItemsSource = $state.BackupsCarregados
        $GridBackupItens.ItemsSource = $null
        $BtnRestaurarBackup.IsEnabled = $false
    }

    # Auxiliar: Aplicar filtros no Histórico
    $aplicarFiltroHistorico = {
        $fUser = $TxtFiltroUsuario.Text.Trim()
        $fOp   = $TxtFiltroOperador.Text.Trim()
        $fData = $TxtFiltroData.Text.Trim()

        $filtrados = @($state.LogsCarregados | Where-Object {
            $okUser = [string]::IsNullOrWhiteSpace($fUser) -or ($_.Usuario -like "*$fUser*")
            $okOp   = [string]::IsNullOrWhiteSpace($fOp)   -or ($_.Operador -like "*$fOp*")
            $okData = [string]::IsNullOrWhiteSpace($fData) -or ($_.DataHora -like "*$fData*")
            $okUser -and $okOp -and $okData
        })
        $GridHistorico.ItemsSource = $filtrados
        $GridHistoricoDetalhes.ItemsSource = $null
    }

    # Auxiliar: Recarregar Histórico do disco
    $carregarHistorico = {
        $state.LogsCarregados = @(Get-OperationLogs -LogsRoot $Config.LogsRoot)
        & $aplicarFiltroHistorico
    }

    # =========================================================================
    # ABA 1: NOVA LIBERAÇÃO
    # =========================================================================
    $buscarUsuarioLiberacao = {
        $termo = $TxtBuscaUsuario.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($termo)) { return }

        & $runAsyncTask `
            -Titulo "Buscando no Active Directory" `
            -DetalheInicial "Pesquisando usuários correspondentes a '$termo'..." `
            -Params @{ Termo = $termo } `
            -WorkCode 'param($p, $prog); @(Search-ADUsers -Termo $p.Termo)' `
            -OnComplete {
                param($usuarios)
                $state.UsuariosLiberacao = @($usuarios)
                $CboUsuarios.Items.Clear()
                foreach ($u in $state.UsuariosLiberacao) {
                    [void]$CboUsuarios.Items.Add($u.TextoExibicao)
                }

                if ($CboUsuarios.Items.Count -gt 0) {
                    $CboUsuarios.SelectedIndex = 0
                    $BtnVerGrupos.IsEnabled = $true
                    $TxtStatus.Text = "$($CboUsuarios.Items.Count) usuário(s) encontrado(s)."
                } else {
                    $BtnVerGrupos.IsEnabled = $false
                    $TxtStatus.Text = "Nenhum usuário encontrado para '$termo'."
                }
            }
    }

    $BtnBuscarUsuario.Add_Click($buscarUsuarioLiberacao)
    $TxtBuscaUsuario.Add_KeyDown({
        param($sender, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) {
            & $buscarUsuarioLiberacao
            $e.Handled = $true
        }
    })

    $BtnVerGrupos.Add_Click({
        if ($CboUsuarios.SelectedIndex -lt 0) { return }
        $sel = $state.UsuariosLiberacao[$CboUsuarios.SelectedIndex]

        & $runAsyncTask `
            -Titulo "Consultando Grupos do Usuário" `
            -DetalheInicial "Carregando grupos diretos e aninhados de $($sel.Nome)..." `
            -Params @{ Login = $sel.Login } `
            -WorkCode 'param($p, $prog); Get-ADUserIdentityContext -SamAccountName $p.Login' `
            -OnComplete {
                param($ctx)
                $nomes = @($ctx.Grupos | ForEach-Object { "- $($_.Name) ($($_.GroupScope))" })
                $texto = if ($nomes.Count -eq 0) {
                    "Nenhum grupo encontrado além do grupo primário."
                } else {
                    "Total de grupos (diretos e aninhados): $($nomes.Count)`n`n" + ($nomes -join "`n")
                }
                [System.Windows.MessageBox]::Show($texto, "Grupos de $($sel.Nome)", "OK", "Information") | Out-Null
                $TxtStatus.Text = "Grupos consultados para $($sel.Login)."
            }
    })

    $BtnBrowseDestino.Add_Click({
        $p = & $showFolderPicker $TxtDestino.Text
        if ($p) { $TxtDestino.Text = $p }
    })

    $BtnSimular.Add_Click({
        if ($CboUsuarios.SelectedIndex -lt 0) {
            [System.Windows.MessageBox]::Show("Busque e selecione um usuário do AD primeiro.", "Atenção", "OK", "Warning") | Out-Null
            return
        }

        $destino = Resolve-DirectoryInput -Entrada $TxtDestino.Text -ServidorBase $Config.ServidorBasePadrao
        $TxtDestino.Text = $destino

        if (-not (Test-ValidDirectory -Path $destino)) {
            [System.Windows.MessageBox]::Show("A pasta destino não existe ou não está acessível:`n$destino", "Caminho Inválido", "OK", "Warning") | Out-Null
            return
        }

        $permTag   = $CboPermissao.SelectedItem.Tag
        $escopoTag = $CboEscopo.SelectedItem.Tag
        $permLabel = $CboPermissao.SelectedItem.Content
        $escLabel  = $CboEscopo.SelectedItem.Content
        $sel       = $state.UsuariosLiberacao[$CboUsuarios.SelectedIndex]

        $state.PermissaoAtual = $permLabel
        $state.EscopoAtual    = $escLabel

        & $runAsyncTask `
            -Titulo "Simulando Permissões" `
            -DetalheInicial "Carregando grupos de $($sel.Nome) no AD..." `
            -Params @{
                Login        = $sel.Login
                Destino      = $destino
                PermTag      = $permTag
                EscopoTag    = $escopoTag
                ServidorBase = $Config.ServidorBasePadrao
            } `
            -WorkCode '
                param($p, $prog)
                $ctx = Get-ADUserIdentityContext -SamAccountName $p.Login
                $sim = Invoke-PermissionSimulation `
                    -UserContext $ctx `
                    -TargetPath $p.Destino `
                    -TargetPermission $p.PermTag `
                    -TargetScope $p.EscopoTag `
                    -ServidorBase $p.ServidorBase `
                    -ProgressState $prog
                [PSCustomObject]@{ Ctx = $ctx; Sim = @($sim) }
            ' `
            -OnComplete {
                param($res)
                $state.CtxAtual       = $res.Ctx
                $state.SimulacaoAtual = @($res.Sim)

                $GridSimulacao.ItemsSource = $state.SimulacaoAtual
                $pendentes = @($state.SimulacaoAtual | Where-Object { $_.CodigoAcao -in @("ADD_TRAVERSE", "APPLY_TARGET") }).Count
                $alertas   = @($state.SimulacaoAtual | Where-Object { $_.CodigoAcao -in @("ALERTA_DENY", "ERRO") }).Count

                $BtnAplicar.IsEnabled = ($pendentes -gt 0)
                $BtnVerUltimoErro.Visibility = [System.Windows.Visibility]::Collapsed
                $state.UltimoFeedback = $null
                $TxtResumo.Foreground = if ($alertas -gt 0) { & $toBrush "#B91C1C" } else { & $toBrush "#475569" }
                $TxtResumo.Text = "Resultado: $pendentes alteração(ões) pendente(s) | $alertas alerta(s) de Deny/Erro."
                $TxtStatus.Text = "Simulação concluída para $($state.CtxAtual.ContaCompleta)."
            }
    })

    $BtnAplicar.Add_Click({
        if (-not $state.SimulacaoAtual) { return }

        $pendentes = @($state.SimulacaoAtual | Where-Object { $_.CodigoAcao -in @("ADD_TRAVERSE", "APPLY_TARGET") }).Count
        $conf = [System.Windows.MessageBox]::Show(
            "Confirmar backup e aplicação de $pendentes alteração(ões) para $($state.CtxAtual.ContaCompleta)?`n`nPermissão: $($state.PermissaoAtual)`nEscopo: $($state.EscopoAtual)",
            "Confirmar Aplicação", "YesNo", "Question"
        )
        if ($conf -ne "Yes") { return }

        $destinoAtual = $TxtDestino.Text

        & $runAsyncTask `
            -Titulo "Aplicando Permissões" `
            -DetalheInicial "Gerando backup das ACLs antes da alteração..." `
            -Params @{
                Simulacao      = $state.SimulacaoAtual
                UserContext    = $state.CtxAtual
                BackupRoot     = $Config.BackupRoot
                LogsRoot       = $Config.LogsRoot
                AppVersion     = $Config.AppVersion
                Destino        = $destinoAtual
                PermissaoAtual = $state.PermissaoAtual
                EscopoAtual    = $state.EscopoAtual
            } `
            -WorkCode '
                param($p, $prog)
                $bkp = New-AclBackup -Simulacao $p.Simulacao -UsuarioLogin $p.UserContext.User.SamAccountName -BackupRoot $p.BackupRoot -ProgressState $prog
                if (-not $bkp.Sucesso) {
                    return [PSCustomObject]@{ Abortado = $true; Mensagem = $bkp.Mensagem }
                }

                $res  = Invoke-ApplyPermissions -Simulacao $p.Simulacao -UserContext $p.UserContext -ProgressState $prog
                $raiz = $p.Simulacao[0].RaizCalculada

                $totalAlteradasWork = @($res | Where-Object { $_.Status -eq "SUCESSO" }).Count
                $pastaBackupFinal   = $bkp.PastaBackup
                if ($totalAlteradasWork -eq 0 -and -not [string]::IsNullOrWhiteSpace($bkp.PastaBackup)) {
                    $prog.Detalhe = "Nenhuma pasta alterada. Removendo backup não utilizado..."
                    $removido = Remove-AclBackup -BackupPath $bkp.PastaBackup
                    if ($removido) {
                        $pastaBackupFinal = "Não mantido (nenhuma pasta foi alterada)"
                    }
                }

                $prog.Detalhe = "Gravando log de auditoria..."
                $logPath = Write-OperationLog `
                    -UserContext $p.UserContext `
                    -RootPath $raiz `
                    -TargetPath $p.Destino `
                    -PermissaoSolicitada $p.PermissaoAtual `
                    -EscopoSolicitado $p.EscopoAtual `
                    -Resultados $res `
                    -PastaBackup $pastaBackupFinal `
                    -LogsRoot $p.LogsRoot `
                    -AppVersion $p.AppVersion

                [PSCustomObject]@{
                    Abortado    = $false
                    Resultados  = @($res)
                    PastaBackup = $pastaBackupFinal
                    LogPath     = $logPath
                }
            ' `
            -OnComplete {
                param($res)
                if ($res.Abortado) {
                    $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $res.Mensagem
                    $rel  = Format-ErrorReport `
                        -Operacao "Backup de ACLs (Pré-Aplicação)" `
                        -Versao $Config.AppVersion `
                        -UsuarioAlvo $state.CtxAtual.ContaCompleta `
                        -Destino $destinoAtual `
                        -Permissao $state.PermissaoAtual `
                        -Escopo $state.EscopoAtual `
                        -ErroUnico $res.Mensagem

                    $state.UltimoFeedback = [PSCustomObject]@{
                        Tipo = "Erro"; Titulo = "Operação Abortada - Falha no Backup"
                        Subtitulo = $diag.Titulo; Causa = $diag.CausaProvavel; Acao = $diag.AcaoRecomendada
                        Relatorio = $rel; LogPath = ""
                    }
                    $BtnVerUltimoErro.Visibility = [System.Windows.Visibility]::Visible
                    $TxtResumo.Foreground = & $toBrush "#B91C1C"
                    $TxtResumo.Text = "ERRO NO BACKUP: $($diag.Titulo). Clique em 'Ver / Copiar Erro' para detalhes."
                    $TxtStatus.Text = "Aplicação abortada por falha no backup."

                    & $showFeedbackModal -Tipo "Erro" -Titulo "Operação Abortada - Falha no Backup" `
                        -Subtitulo $diag.Titulo -Causa $diag.CausaProvavel -Acao $diag.AcaoRecomendada -Relatorio $rel
                    return
                }

                # Atualizar tabela da Aba 1 com o resultado real de cada pasta
                $mapaRes = @{}
                foreach ($r in @($res.Resultados)) { $mapaRes[$r.Caminho] = $r }
                $visaoPos = foreach ($simItem in @($state.SimulacaoAtual)) {
                    $r = $mapaRes[$simItem.CaminhoCompleto]
                    if ($r) {
                        $novoCodigo = if ($r.Status -eq "ERRO") { "ERRO" } elseif ($r.Status -eq "SUCESSO") { "SUCESSO" } else { $simItem.CodigoAcao }
                        $novaAcao   = if ($r.Status -eq "ERRO") { "[ERRO] $($r.Detalhe -replace '`r?`n', ' ')" } elseif ($r.Status -eq "SUCESSO") { "[SUCESSO] $($r.Detalhe)" } else { $simItem.Acao }
                        [PSCustomObject]@{
                            Pasta           = $simItem.Pasta
                            CaminhoCompleto = $simItem.CaminhoCompleto
                            Papel           = $simItem.Papel
                            AcessoAtual     = $r.Depois
                            HerancaQuebrada = $simItem.HerancaQuebrada
                            CodigoAcao      = $novoCodigo
                            Acao            = $novaAcao
                        }
                    } else {
                        $simItem
                    }
                }
                $GridSimulacao.ItemsSource = @($visaoPos)

                $itensErro      = @($res.Resultados | Where-Object { $_.Status -eq "ERRO" })
                $erros          = $itensErro.Count
                $totalAlteradas = @($res.Resultados | Where-Object { $_.Status -eq "SUCESSO" }).Count
                $BtnAplicar.IsEnabled = $false

                & $carregarBackups
                & $carregarHistorico

                if ($erros -gt 0) {
                    $primeiroErro = ($itensErro[0].Detalhe -replace "`r?`n", " ").Trim()
                    $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $primeiroErro
                    $rel  = Format-ErrorReport `
                        -Operacao "Aplicação de Permissões" `
                        -Versao $Config.AppVersion `
                        -UsuarioAlvo $state.CtxAtual.ContaCompleta `
                        -Destino $destinoAtual `
                        -Permissao $state.PermissaoAtual `
                        -Escopo $state.EscopoAtual `
                        -BackupPath $res.PastaBackup `
                        -LogPath $res.LogPath `
                        -ItensErro $itensErro

                    $tipoModal = if ($totalAlteradas -gt 0) { "Aviso" } else { "Erro" }
                    $tituloModal = if ($totalAlteradas -gt 0) {
                        "Aplicação Parcial ($totalAlteradas alterada(s), $erros erro(s))"
                    } else {
                        "Falha ao Aplicar Permissões ($erros erro(s))"
                    }

                    $state.UltimoFeedback = [PSCustomObject]@{
                        Tipo      = $tipoModal
                        Titulo    = $tituloModal
                        Subtitulo = $diag.Titulo
                        Causa     = $diag.CausaProvavel
                        Acao      = $diag.AcaoRecomendada
                        Relatorio = $rel
                        LogPath   = $res.LogPath
                    }
                    $BtnVerUltimoErro.Visibility = [System.Windows.Visibility]::Visible
                    $TxtResumo.Foreground = & $toBrush "#B91C1C"
                    $TxtResumo.Text = "ERRO ($erros): $($diag.Titulo) - clique em 'Ver / Copiar Erro' para enviar à TI."
                    $TxtStatus.Text = "Aplicação finalizada com $erros erro(s)."

                    & $showFeedbackModal `
                        -Tipo $tipoModal `
                        -Titulo $tituloModal `
                        -Subtitulo $diag.Titulo `
                        -Causa $diag.CausaProvavel `
                        -Acao $diag.AcaoRecomendada `
                        -Relatorio $rel `
                        -LogPath $res.LogPath
                } else {
                    $BtnVerUltimoErro.Visibility = [System.Windows.Visibility]::Collapsed
                    $state.UltimoFeedback = $null
                    $TxtResumo.Foreground = & $toBrush "#166534"
                    $TxtResumo.Text = "Permissões aplicadas com sucesso! ($totalAlteradas pasta(s) alterada(s), 0 erros)."
                    $TxtStatus.Text = "Aplicação concluída com sucesso ($totalAlteradas alterada(s))."

                    $resumoOk = @(
                        "Operação concluída sem erros."
                        ""
                        "Usuário   : $($state.CtxAtual.ContaCompleta)"
                        "Destino   : $destinoAtual"
                        "Permissão : $($state.PermissaoAtual) ($($state.EscopoAtual))"
                        "Alteradas : $totalAlteradas pasta(s)"
                        "Backup    : $($res.PastaBackup)"
                        "Log       : $($res.LogPath)"
                    ) -join "`r`n"

                    & $showFeedbackModal `
                        -Tipo "Sucesso" `
                        -Titulo "Permissões Aplicadas com Sucesso" `
                        -Subtitulo "$totalAlteradas pasta(s) alterada(s) para $($state.CtxAtual.ContaCompleta)" `
                        -Relatorio $resumoOk `
                        -LogPath $res.LogPath
                }
            }
    })

    # =========================================================================
    # ABA 2: CONSULTAR USUÁRIO
    # =========================================================================
    $buscarUsuarioConsulta = {
        $termo = $TxtConsultaBusca.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($termo)) { return }

        & $runAsyncTask `
            -Titulo "Buscando no Active Directory" `
            -DetalheInicial "Pesquisando usuários correspondentes a '$termo'..." `
            -Params @{ Termo = $termo } `
            -WorkCode 'param($p, $prog); @(Search-ADUsers -Termo $p.Termo)' `
            -OnComplete {
                param($usuarios)
                $state.UsuariosConsulta = @($usuarios)
                $CboConsultaUsuarios.Items.Clear()
                foreach ($u in $state.UsuariosConsulta) {
                    [void]$CboConsultaUsuarios.Items.Add($u.TextoExibicao)
                }
                if ($CboConsultaUsuarios.Items.Count -gt 0) {
                    $CboConsultaUsuarios.SelectedIndex = 0
                    $TxtStatus.Text = "$($CboConsultaUsuarios.Items.Count) usuário(s) encontrado(s)."
                } else {
                    $TxtStatus.Text = "Nenhum usuário encontrado para '$termo'."
                }
            }
    }

    $BtnConsultaBuscar.Add_Click($buscarUsuarioConsulta)
    $TxtConsultaBusca.Add_KeyDown({
        param($sender, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) {
            & $buscarUsuarioConsulta
            $e.Handled = $true
        }
    })

    $BtnConsultaBrowse.Add_Click({
        $p = & $showFolderPicker $TxtConsultaPasta.Text
        if ($p) { $TxtConsultaPasta.Text = $p }
    })

    $BtnExecutarConsulta.Add_Click({
        if ($CboConsultaUsuarios.SelectedIndex -lt 0) {
            [System.Windows.MessageBox]::Show("Busque e selecione um usuário primeiro.", "Atenção", "OK", "Warning") | Out-Null
            return
        }

        $sel = $state.UsuariosConsulta[$CboConsultaUsuarios.SelectedIndex]
        $entradaPasta = $TxtConsultaPasta.Text.Trim()
        $pastaResolvida = $null

        if (-not [string]::IsNullOrWhiteSpace($entradaPasta)) {
            $pastaResolvida = Resolve-DirectoryInput -Entrada $entradaPasta -ServidorBase $Config.ServidorBasePadrao
            $TxtConsultaPasta.Text = $pastaResolvida
            if (-not (Test-ValidDirectory -Path $pastaResolvida)) {
                [System.Windows.MessageBox]::Show("Pasta inválida ou inacessível:`n$pastaResolvida", "Caminho Inválido", "OK", "Warning") | Out-Null
                $GridConsultaPermissoes.ItemsSource = $null
                return
            }
        }

        & $runAsyncTask `
            -Titulo "Consultando Usuário" `
            -DetalheInicial "Carregando grupos e permissões de $($sel.Nome)..." `
            -Params @{ Login = $sel.Login; Pasta = $pastaResolvida } `
            -WorkCode '
                param($p, $prog)
                $ctx = Get-ADUserIdentityContext -SamAccountName $p.Login
                $diag = $null
                if ($p.Pasta) {
                    $prog.Detalhe = "Lendo ACL da pasta $(Split-Path -Leaf $p.Pasta)..."
                    $diag = Get-FolderUserPermissions -Path $p.Pasta -UserContext $ctx
                }
                [PSCustomObject]@{ Ctx = $ctx; Diag = $diag }
            ' `
            -OnComplete {
                param($res)
                $GridConsultaGrupos.ItemsSource = $res.Ctx.Grupos
                if ($res.Diag) {
                    $GridConsultaPermissoes.ItemsSource = $res.Diag.Regras
                    $herancaTxt = if ($res.Diag.HerancaProtegida) { "Sim" } else { "Não" }
                    $denyTxt    = if ($res.Diag.TemDeny) { "Sim" } else { "Não" }
                    $TxtConsultaInfo.Text = "$($res.Ctx.ContaCompleta)  |  Acesso efetivo: $($res.Diag.ResumoAcesso)  |  Herança quebrada: $herancaTxt  |  Deny: $denyTxt  |  Grupos: $($res.Ctx.Grupos.Count)"
                } else {
                    $GridConsultaPermissoes.ItemsSource = $null
                    $TxtConsultaInfo.Text = "$($res.Ctx.ContaCompleta)  |  Total de grupos no AD: $($res.Ctx.Grupos.Count) (informe uma pasta para ver permissões NTFS)"
                }
                $TxtStatus.Text = "Consulta concluída para $($sel.Login)."
            }
    })

    # =========================================================================
    # ABA 3: ANALISAR ESTRUTURA
    # =========================================================================
    $BtnEstruturaBrowse.Add_Click({
        $p = & $showFolderPicker $TxtEstruturaPasta.Text
        if ($p) { $TxtEstruturaPasta.Text = $p }
    })

    $BtnAnalisarEstrutura.Add_Click({
        $pasta = Resolve-DirectoryInput -Entrada $TxtEstruturaPasta.Text -ServidorBase $Config.ServidorBasePadrao
        $TxtEstruturaPasta.Text = $pasta
        if (-not (Test-ValidDirectory -Path $pasta)) {
            [System.Windows.MessageBox]::Show("Pasta inválida ou inacessível:`n$pasta", "Caminho Inválido", "OK", "Warning") | Out-Null
            return
        }

        & $runAsyncTask `
            -Titulo "Analisando Estrutura de Pastas" `
            -DetalheInicial "Lendo subpastas de $(Split-Path -Leaf $pasta)..." `
            -Params @{ Pasta = $pasta } `
            -WorkCode 'param($p, $prog); @(Get-DirectoryStructureSummary -RootPath $p.Pasta -ProgressState $prog)' `
            -OnComplete {
                param($res)
                $lista = @($res)
                $GridEstrutura.ItemsSource = $lista
                $TxtStatus.Text = "Análise concluída ($($lista.Count) pasta(s) verificada(s))."
            }
    })

    # =========================================================================
    # ABA 4: RESTAURAR BACKUP
    # =========================================================================
    $BtnAtualizarBackups.Add_Click($carregarBackups)

    $GridBackups.Add_SelectionChanged({
        $sel = $GridBackups.SelectedItem
        if ($sel) {
            $GridBackupItens.ItemsSource = @($sel.Itens)
            if ($sel.Restaurado) {
                $BtnRestaurarBackup.IsEnabled = $false
                $TxtStatus.Text = "Backup '$($sel.NomePasta)' já foi restaurado em $($sel.RestauradoInfo)."
            } else {
                $BtnRestaurarBackup.IsEnabled = $true
            }
        } else {
            $GridBackupItens.ItemsSource = $null
            $BtnRestaurarBackup.IsEnabled = $false
        }
    })

    $BtnRestaurarBackup.Add_Click({
        $sel = $GridBackups.SelectedItem
        if (-not $sel -or $sel.Restaurado) { return }

        $conf = [System.Windows.MessageBox]::Show(
            "Deseja restaurar as ACLs originais de $($sel.TotalPastas) pasta(s) do backup '$($sel.NomePasta)'?`n`nUsuário alvo: $($sel.Usuario)`nData original: $($sel.DataHora)",
            "Confirmar Restauração", "YesNo", "Warning"
        )
        if ($conf -ne "Yes") { return }

        & $runAsyncTask `
            -Titulo "Restaurando Backup de ACLs" `
            -DetalheInicial "Revertendo permissões do backup $($sel.NomePasta)..." `
            -Params @{ BackupPath = $sel.PastaBackup } `
            -WorkCode 'param($p, $prog); Restore-AclBackup -BackupPath $p.BackupPath -ProgressState $prog' `
            -OnComplete {
                param($res)
                & $carregarBackups
                $TxtStatus.Text = $res.Mensagem
                if ($res.Sucesso) {
                    [System.Windows.MessageBox]::Show($res.Mensagem, "Restauração de Backup", "OK", "Information") | Out-Null
                } else {
                    $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $res.Mensagem
                    $rel  = Format-ErrorReport -Operacao "Restauração de Backup" -Versao $Config.AppVersion -BackupPath $sel.PastaBackup -ErroUnico $res.Mensagem
                    & $showFeedbackModal -Tipo "Erro" -Titulo "Falha na Restauração de Backup" -Subtitulo $diag.Titulo -Causa $diag.CausaProvavel -Acao $diag.AcaoRecomendada -Relatorio $rel
                }
            }
    })

    # =========================================================================
    # ABA 5: HISTÓRICO
    # =========================================================================
    $BtnAtualizarHist.Add_Click($carregarHistorico)
    $BtnFiltrarHist.Add_Click($aplicarFiltroHistorico)

    foreach ($tb in @($TxtFiltroUsuario, $TxtFiltroOperador, $TxtFiltroData)) {
        $tb.Add_KeyDown({
            param($sender, $e)
            if ($e.Key -eq [System.Windows.Input.Key]::Enter) {
                & $aplicarFiltroHistorico
                $e.Handled = $true
            }
        })
    }

    $abrirErroHistorico = {
        $selLog = $GridHistorico.SelectedItem
        if (-not $selLog) { return }
        $itensErro = @($selLog.Detalhes | Where-Object { $_.Status -eq "ERRO" })
        if ($itensErro.Count -eq 0) { return }

        $primeiroErro = ($itensErro[0].Detalhe -replace "`r?`n", " ").Trim()
        $diag = Get-FriendlyErrorDiagnosis -ErrorMessage $primeiroErro
        $rel  = Format-ErrorReport `
            -Operacao "Histórico - Aplicação de Permissões ($($selLog.DataHora))" `
            -Versao $selLog.Versao `
            -Operador $selLog.Operador `
            -Estacao $selLog.Estacao `
            -UsuarioAlvo $selLog.Usuario `
            -Destino $selLog.Destino `
            -Permissao $selLog.PermissaoSolicitada `
            -Escopo $selLog.EscopoSolicitado `
            -BackupPath $selLog.Backup `
            -LogPath $selLog.LogPath `
            -ItensErro $itensErro

        & $showFeedbackModal `
            -Tipo "Erro" `
            -Titulo "Erro Registrado no Histórico ($($itensErro.Count) erro(s))" `
            -Subtitulo "$($diag.Titulo) - $($selLog.DataHora) | Estação: $($selLog.Estacao)" `
            -Causa $diag.CausaProvavel `
            -Acao $diag.AcaoRecomendada `
            -Relatorio $rel `
            -LogPath $selLog.LogPath
    }

    $BtnVerErroHist.Add_Click($abrirErroHistorico)

    $GridHistorico.Add_SelectionChanged({
        $sel = $GridHistorico.SelectedItem
        if ($sel -and $sel.Detalhes) {
            $GridHistoricoDetalhes.ItemsSource = @($sel.Detalhes)
            $BtnVerErroHist.IsEnabled = ([int]$sel.TotalErros -gt 0)
        } else {
            $GridHistoricoDetalhes.ItemsSource = $null
            $BtnVerErroHist.IsEnabled = $false
        }
    })

    $GridHistoricoDetalhes.Add_MouseDoubleClick({
        $det = $GridHistoricoDetalhes.SelectedItem
        if ($det -and $det.Status -eq "ERRO") {
            & $abrirErroHistorico
        }
    })

    # Carga inicial
    & $carregarBackups
    & $carregarHistorico

    [void]$window.ShowDialog()
}
