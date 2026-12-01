param([Parameter(Mandatory=$true)][string]$Version)
$ErrorActionPreference = "Stop"
$patchZip = "LolPRO-ON-Windows-patch.zip"
$patchInfo = "windows-patch-info.json"
Remove-Item $patchZip,$patchInfo -Force -ErrorAction SilentlyContinue
try {
  $previous = Get-Content latest.json -Raw | ConvertFrom-Json
  $baseUrl = [string]$previous.windows_url
  if ($baseUrl -notmatch '^https://github\.com/lolprogif/LolPRO-ON/releases/download/v(\d+\.\d+\.\d+)/LolPRO-ON-Windows\.zip$') { return }
  $baseVersion = $Matches[1]
  if ([version]$baseVersion -ge [version]$Version) { return }
  $work = Join-Path $env:RUNNER_TEMP "lolpro-delta"
  New-Item -ItemType Directory -Force $work | Out-Null
  $oldZip = Join-Path $work "previous.zip"
  $oldDir = Join-Path $work "old"
  $patchDir = Join-Path $work "patch"
  New-Item -ItemType Directory -Force $patchDir | Out-Null
  & curl.exe --fail --location --retry 3 --silent --show-error --output $oldZip $baseUrl
  if ($LASTEXITCODE -ne 0) { throw "Could not download the previous Windows release." }
  Expand-Archive -LiteralPath $oldZip -DestinationPath $oldDir -Force
  $oldExe = Join-Path $oldDir "LolPRO-ON.exe"
  if (-not (Test-Path $oldExe)) { throw "Previous executable missing." }
  $newExe = (Resolve-Path build/LolPRO-ON.exe).Path
  $toolZip = Join-Path $work "xdelta.zip"
  $toolDir = Join-Path $patchDir "delta-tool"
  & curl.exe --fail --location --retry 3 --silent --show-error --output $toolZip "https://github.com/jmacd/xdelta/releases/download/v3.2.2/xdelta3-3.2.2-windows-x86_64.zip"
  if ($LASTEXITCODE -ne 0 -or (Get-FileHash $toolZip -Algorithm SHA256).Hash -ne "d48f7651d86b78fdca397057b46601f89131f37219675df736db70af44ec3379") { throw "xdelta archive integrity check failed." }
  Expand-Archive -LiteralPath $toolZip -DestinationPath $toolDir -Force
  $tool = Get-ChildItem $toolDir -Filter xdelta3.exe -Recurse | Select-Object -First 1
  if (-not $tool) { throw "xdelta executable missing." }
  $delta = Join-Path $patchDir "game.xdelta"
  & $tool.FullName -e -s $oldExe $newExe $delta
  if ($LASTEXITCODE -ne 0) { throw "xdelta encode failed." }
  $verified = Join-Path $work "verified.exe"
  & $tool.FullName -d -s $oldExe $delta $verified
  if ($LASTEXITCODE -ne 0) { throw "xdelta decode failed." }
  $targetHash = (Get-FileHash $newExe -Algorithm SHA256).Hash
  if ((Get-FileHash $verified -Algorithm SHA256).Hash -ne $targetHash) { throw "Patch reconstruction differs from the release." }
  Get-ChildItem build -Force | Where-Object { $_.Name -ne "LolPRO-ON.exe" } | ForEach-Object { Copy-Item $_.FullName $patchDir -Recurse -Force }
  @{base_sha256=(Get-FileHash $oldExe -Algorithm SHA256).Hash; target_sha256=$targetHash} | ConvertTo-Json | Set-Content (Join-Path $patchDir "delta.json") -Encoding UTF8
  Compress-Archive -Path "$patchDir/*" -DestinationPath $patchZip -Force
  if ((Get-Item $patchZip).Length -ge (Get-Item LolPRO-ON-Windows.zip).Length * 0.8) {
    Remove-Item $patchZip -Force
    Write-Host "Patch too large; keeping the full package only."
    return
  }
  @{base=$baseVersion; size=(Get-Item $patchZip).Length; url="https://github.com/$env:GITHUB_REPOSITORY/releases/download/v$Version/$patchZip"} | ConvertTo-Json | Set-Content $patchInfo -Encoding UTF8
} catch {
  Remove-Item $patchZip,$patchInfo -Force -ErrorAction SilentlyContinue
  Write-Warning "Incremental package unavailable; full package remains available. $_"
}
