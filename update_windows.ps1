param(
  [string]$ZipUrl = "",
  [string]$ZipPath = "",
  [Parameter(Mandatory=$true)][string]$InstallDir,
  [Parameter(Mandatory=$true)][string]$ExeName
)
$ErrorActionPreference = "Stop"
$zip = Join-Path $env:TEMP "LolPRO-ON-update.zip"
$tmp = Join-Path $env:TEMP "LolPRO-ON-update"
$log = Join-Path $env:TEMP "LolPRO-ON-update-error.txt"
try {
  # O jogo baixa o pacote enquanto permanece aberto; este helper só instala após o encerramento automático.
  if (-not [string]::IsNullOrWhiteSpace($ZipPath)) { $zip = $ZipPath }
  else { Invoke-WebRequest -Uri $ZipUrl -OutFile $zip }
  if (-not (Test-Path $zip) -or (Get-Item $zip).Length -lt 1024) {
    throw "O pacote baixado esta vazio ou incompleto."
  }

  # Solicita elevacao apenas se a pasta realmente nao permitir escrita.
  $needsElevation = $false
  $probe = Join-Path $InstallDir (".update-write-test-" + [Guid]::NewGuid().ToString("N"))
  try {
    [IO.File]::WriteAllText($probe, "")
    Remove-Item -LiteralPath $probe -Force
  } catch [System.UnauthorizedAccessException] {
    $needsElevation = $true
  }
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = [Security.Principal.WindowsPrincipal]::new($identity)
  if ($needsElevation -and -not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    # Start-Process rejeita itens vazios em ArgumentList. ZipUrl e ZipPath
    # são opcionais: só os encaminha quando têm valor.
    $elevatedArgs = @(
      "-NoProfile", "-WindowStyle", "Hidden",
      "-ExecutionPolicy", "Bypass",
      "-File", ('"{0}"' -f $PSCommandPath)
    )
    if (-not [string]::IsNullOrWhiteSpace($ZipUrl)) {
      $elevatedArgs += @("-ZipUrl", ('"{0}"' -f $ZipUrl))
    }
    if (-not [string]::IsNullOrWhiteSpace($ZipPath)) {
      $elevatedArgs += @("-ZipPath", ('"{0}"' -f $ZipPath))
    }
    $elevatedArgs += @(
      "-InstallDir", ('"{0}"' -f $InstallDir),
      "-ExeName", ('"{0}"' -f $ExeName)
    )
    $elevated = Start-Process -FilePath "powershell.exe" -ArgumentList $elevatedArgs -Verb RunAs -WindowStyle Hidden -PassThru
    exit 0
  }

  if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
  Expand-Archive -Path $zip -DestinationPath $tmp -Force
  $source = $tmp
  $nested = Get-ChildItem $tmp -Directory | Select-Object -First 1
  if ($nested -and -not (Test-Path (Join-Path $tmp $ExeName))) {
    $source = $nested.FullName
  }
  if (-not (Test-Path (Join-Path $source $ExeName))) {
    throw "O executavel principal nao foi encontrado no pacote."
  }

  $procName = [IO.Path]::GetFileNameWithoutExtension($ExeName)
  while (Get-Process -Name $procName -ErrorAction SilentlyContinue) {
    Start-Sleep -Seconds 1
  }

  # Nunca substitui banco local de contas, arquivos de usuario ou configuracoes.
  $protected = @("accounts.sqlite3", "user", "userdata", "saves", "config")
  Get-ChildItem $source -Force | Where-Object { $protected -notcontains $_.Name.ToLowerInvariant() } | ForEach-Object {
    Copy-Item $_.FullName -Destination $InstallDir -Recurse -Force
  }

  Remove-Item $zip -Force -ErrorAction SilentlyContinue
  Start-Process -FilePath (Join-Path $InstallDir $ExeName) -WorkingDirectory $InstallDir
} catch {
  Add-Content -Path $log -Value ("{0} - {1}" -f (Get-Date -Format o), $_)
  # Abre um console visivel somente em caso de falha no atualizador.
  try {
    $escapedLog = $log.Replace("'", "''")
    $errorCommand = "Write-Host 'Falha ao atualizar LolPRO-ON' -ForegroundColor Red; Get-Content -LiteralPath '$escapedLog' -Tail 15; Write-Host 'Feche esta janela apos conferir o erro.'"
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($errorCommand))
    Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-NoExit", "-EncodedCommand", $encoded) -WindowStyle Normal
  } catch {
    try { Start-Process "notepad.exe" -ArgumentList ('"{0}"' -f $log) } catch {}
  }
  exit 1
}
