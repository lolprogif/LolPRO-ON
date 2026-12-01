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
  if ($nested -and -not (Test-Path (Join-Path $tmp $ExeName)) -and -not (Test-Path (Join-Path $tmp "delta.json"))) {
    $source = $nested.FullName
  }
  # Reconstruct the new executable before modifying the installed game.
  $deltaManifest = Join-Path $source "delta.json"
  if (Test-Path -LiteralPath $deltaManifest) {
    $delta = Get-Content -LiteralPath $deltaManifest -Raw | ConvertFrom-Json
    $oldExe = Join-Path $InstallDir $ExeName
    $newExe = Join-Path $source $ExeName
    $deltaTool = Get-ChildItem (Join-Path $source "delta-tool") -Filter xdelta3.exe -Recurse | Select-Object -First 1
    if (-not $deltaTool -or (Get-FileHash -LiteralPath $oldExe -Algorithm SHA256).Hash -ne $delta.base_sha256) {
      throw "A base nao corresponde ao pacote incremental. Abra o jogo e atualize novamente para baixar o pacote completo."
    }
    & $deltaTool.FullName -d -s $oldExe (Join-Path $source "game.xdelta") $newExe
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $newExe) -or (Get-FileHash -LiteralPath $newExe -Algorithm SHA256).Hash -ne $delta.target_sha256) {
      throw "Falha ao reconstruir ou verificar o executavel incremental."
    }
    Remove-Item -LiteralPath $deltaManifest, (Join-Path $source "game.xdelta"), (Join-Path $source "delta-tool") -Recurse -Force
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
  # Keep the previous executable until the replacement is in place.
  $installedExe = Join-Path $InstallDir $ExeName
  $backupExe = "$installedExe.update-backup"
  Get-ChildItem $source -Force | Where-Object { $protected -notcontains $_.Name.ToLowerInvariant() -and $_.Name -ne $ExeName } | ForEach-Object {
    Copy-Item $_.FullName -Destination $InstallDir -Recurse -Force
  }
  if (Test-Path -LiteralPath $backupExe) { Remove-Item -LiteralPath $backupExe -Force }
  Move-Item -LiteralPath $installedExe -Destination $backupExe
  try {
    Copy-Item -LiteralPath (Join-Path $source $ExeName) -Destination $installedExe -Force
  } catch {
    if (Test-Path -LiteralPath $installedExe) { Remove-Item -LiteralPath $installedExe -Force }
    Move-Item -LiteralPath $backupExe -Destination $installedExe -Force
    throw
  }
  Remove-Item -LiteralPath $backupExe -Force -ErrorAction SilentlyContinue

  Remove-Item $zip -Force -ErrorAction SilentlyContinue
  Start-Process -FilePath (Join-Path $InstallDir $ExeName) -WorkingDirectory $InstallDir
 } catch {
  if ($ZipPath -like "*-patch.zip") {
    # Reject this patch on the next attempt and reopen the unmodified game.
    try { [IO.File]::WriteAllText("$ZipPath.rejected", "retry full package") } catch {}
    try { Start-Process -FilePath (Join-Path $InstallDir $ExeName) -WorkingDirectory $InstallDir } catch {}
  }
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
