#Requires -Version 5.1
<#
.SYNOPSIS
  Instala as regras globais para Claude Code e Codex no Windows (equivalente ao install.sh).

.DESCRIPTION
  Cria ~/.ai-agent-rules (junction para este repo, se ele foi clonado em outro lugar) e liga
  os arquivos de regras nas pastas do Claude Code e do Codex.

  - Com o Modo de Desenvolvedor do Windows ativado (ou rodando como Administrador), usa
    symlinks: depois de um `git pull` as regras ja estao atualizadas.
  - Sem essa permissao, COPIA os arquivos. Nesse caso rode este script de novo apos cada
    `git pull` para atualizar as copias.

.EXAMPLE
  git clone https://github.com/diulioano/default-config-new-projects.git $HOME\.ai-agent-rules
  powershell -ExecutionPolicy Bypass -File $HOME\.ai-agent-rules\install.ps1
#>
$ErrorActionPreference = 'Stop'

$RepoDir   = $PSScriptRoot
$Target    = Join-Path $HOME '.ai-agent-rules'
$Stamp     = Get-Date -Format 'yyyyMMddHHmmss'
$CopyState = Join-Path $HOME '.ai-agent-rules.copies'  # registra o hash das copias feitas
$script:CopyMode = $false

function Get-NormPath([string]$Path) {
  [IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
}

function Test-SamePath([string]$A, [string]$B) {
  (Get-NormPath $A) -ieq (Get-NormPath $B)
}

function Get-LinkTarget($Item) {
  $t = @($Item.Target)[0]
  if (-not $t) { return $null }
  if (-not [IO.Path]::IsPathRooted($t)) { $t = Join-Path (Split-Path $Item.FullName -Parent) $t }
  $t
}

function Read-CopyState {
  $state = @{}
  if (Test-Path -LiteralPath $CopyState) {
    foreach ($line in Get-Content -LiteralPath $CopyState) {
      $parts = $line -split '\|', 2
      if ($parts.Count -eq 2) { $state[$parts[0]] = $parts[1] }
    }
  }
  $state
}

function Save-CopyState($State) {
  $State.GetEnumerator() | ForEach-Object { "$($_.Key)|$($_.Value)" } |
    Set-Content -LiteralPath $CopyState -Encoding UTF8
}

function Get-Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }

# Os prompts referenciam ~/.ai-agent-rules; garante que esse caminho exista.
if (-not (Test-SamePath $RepoDir $Target)) {
  $existing = Get-Item -LiteralPath $Target -Force -ErrorAction SilentlyContinue
  if ($existing) {
    $linkTarget = Get-LinkTarget $existing
    if (-not $linkTarget -or -not (Test-SamePath $linkTarget $RepoDir)) {
      Write-Error "ERRO: $Target ja existe e nao aponta para $RepoDir"
    }
  } else {
    # Junction de pasta nao exige Administrador nem Modo de Desenvolvedor.
    New-Item -ItemType Junction -Path $Target -Target $RepoDir | Out-Null
    Write-Host "linked  $Target -> $RepoDir"
  }
}

function Install-Link([string]$Src, [string]$Dst) {
  $dir = Split-Path $Dst -Parent
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

  $existing = Get-Item -LiteralPath $Dst -Force -ErrorAction SilentlyContinue
  $state = Read-CopyState
  $key = Get-NormPath $Dst

  if ($existing) {
    if ($existing.LinkType -eq 'SymbolicLink') {
      $linkTarget = Get-LinkTarget $existing
      if ($linkTarget -and (Test-SamePath $linkTarget $Src)) { Write-Host "ok      $Dst"; return }
    } elseif (-not $existing.PSIsContainer) {
      $hash = Get-Hash $Dst
      if ($hash -eq (Get-Hash $Src)) {
        if ($script:CopyMode) { Write-Host "ok      $Dst (copia)"; return }
        # Conteudo identico: remove sem backup e tenta trocar por symlink.
        Remove-Item -LiteralPath $Dst -Force
        $existing = $null
      } elseif ($state[$key] -eq $hash) {
        # Copia antiga feita por este script e nao editada: pode sobrescrever sem backup.
        Remove-Item -LiteralPath $Dst -Force
        $existing = $null
      }
    }
    if ($existing) {
      $backup = "$Dst.bak-$Stamp"
      Move-Item -LiteralPath $Dst -Destination $backup
      Write-Host "backup  $Dst -> $backup  (mescle o conteudo antigo se necessario)"
    }
  }

  if (-not $script:CopyMode) {
    try {
      New-Item -ItemType SymbolicLink -Path $Dst -Target $Src | Out-Null
      if ($state.ContainsKey($key)) { $state.Remove($key); Save-CopyState $state }
      Write-Host "linked  $Dst -> $Src"
      return
    } catch {
      $script:CopyMode = $true
      Write-Warning ("Sem permissao para criar symlinks; os arquivos serao COPIADOS. " +
        "Ative o Modo de Desenvolvedor (Configuracoes > Sistema > Para desenvolvedores) " +
        "ou rode como Administrador para usar symlinks.")
    }
  }

  Copy-Item -LiteralPath $Src -Destination $Dst -Force
  $state[$key] = Get-Hash $Dst
  Save-CopyState $state
  Write-Host "copied  $Dst <- $Src"
}

# Claude Code
Install-Link (Join-Path $Target 'rules\AGENTS.md')                  (Join-Path $HOME '.claude\CLAUDE.md')
Install-Link (Join-Path $Target 'claude\agents\quality-reviewer.md') (Join-Path $HOME '.claude\agents\quality-reviewer.md')

# Codex (respeita CODEX_HOME se definido)
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
Install-Link (Join-Path $Target 'rules\AGENTS.md') (Join-Path $codexHome 'AGENTS.md')

Write-Host ''
if ($script:CopyMode) {
  Write-Host "Pronto (modo copia). Para atualizar: cd $Target; git pull; .\install.ps1"
} else {
  Write-Host "Pronto. Para atualizar as regras depois: cd $Target; git pull"
}
