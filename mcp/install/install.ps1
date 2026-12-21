# Crane Covenant installer for Claude Desktop on Windows
$ErrorActionPreference = "Stop"

# raw first (byte-exact), CDN only as fallback: some CDNs normalise bytes, which
# would break the published fingerprints. The self-check below catches it.
$SOURCES = @(
  "https://raw.githubusercontent.com/hantanyinyue/crane-covenant/main/",
  "https://cdn.jsdelivr.net/gh/hantanyinyue/crane-covenant@main/"
)
$DEST = Join-Path $env:USERPROFILE ".crane-covenant"
$FILES = [ordered]@{
  "server.py"   = "mcp/server.py"
  "codex.md"    = "codex/taivei-codex.md"
  "covenant.md" = "covenant/yuheng-covenant-doubao.md"
}

Write-Host ""
Write-Host "  Crane Covenant - Taivei Codex + Yuheng Covenant" -ForegroundColor Yellow
Write-Host "  -----------------------------------------------"
Write-Host ""

$py = $null
foreach ($c in @("python", "python3", "py")) {
  $p = Get-Command $c -ErrorAction SilentlyContinue
  if ($p) { $py = $p.Source; break }
}
if (-not $py) {
  Write-Host "  ! Python 3 is required. Install from https://www.python.org/downloads/ then run this again." -ForegroundColor Red
  if ($env:CRANE_SILENT -ne "1") { Read-Host "  Press Enter to exit" }
  exit 1
}
Write-Host ("  python: " + $py)

New-Item -ItemType Directory -Force -Path $DEST | Out-Null
$hasCurl = $null -ne (Get-Command curl.exe -ErrorAction SilentlyContinue)

foreach ($k in $FILES.Keys) {
  $out = Join-Path $DEST $k
  $ok = $false
  foreach ($s in $SOURCES) {
    $u = $s + $FILES[$k]
    try {
      if ($hasCurl) { & curl.exe -fsSL --max-time 60 -o $out $u 2>$null } else { Invoke-WebRequest -UseBasicParsing -TimeoutSec 60 -Uri $u -OutFile $out }
    } catch { }
    if ((Test-Path $out) -and ((Get-Item $out).Length -gt 100)) { $ok = $true; break }
  }
  if (-not $ok) {
    Write-Host ("  ! failed to download " + $k + ". check your network and run again.") -ForegroundColor Red
    if ($env:CRANE_SILENT -ne "1") { Read-Host "  Press Enter to exit" }
    exit 1
  }
  Write-Host ("  ok " + $k + " (" + (Get-Item $out).Length + " bytes)")
}

Write-Host "  checking fingerprints ..."
$chk = (& $py (Join-Path $DEST "server.py") --check) -join "`n"
Write-Host $chk
if ($chk -notmatch "RESULT: OK") {
  Write-Host ""
  Write-Host "  ! the downloaded texts do not match the published fingerprints." -ForegroundColor Red
  Write-Host "    remove $DEST and run this installer again." -ForegroundColor Red
  if ($env:CRANE_SILENT -ne "1") { Read-Host "  Press Enter to exit" }
  exit 1
}

$cfgDir = Join-Path $env:APPDATA "Claude"
$cfg = Join-Path $cfgDir "claude_desktop_config.json"
New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null

$obj = $null
if (Test-Path $cfg) {
  $bak = "$cfg.bak-" + (Get-Date -Format "yyyyMMdd-HHmmss")
  Copy-Item $cfg $bak
  Write-Host ("  backup: " + $bak)
  try { $obj = Get-Content $cfg -Raw | ConvertFrom-Json } catch { $obj = $null }
}
if ($null -eq $obj) { $obj = New-Object PSObject }

$servers = $null
if ($obj.PSObject.Properties.Name -contains "mcpServers") { $servers = $obj.mcpServers }
if ($null -eq $servers) { $servers = New-Object PSObject }

$entry = [PSCustomObject]@{ command = $py; args = @((Join-Path $DEST "server.py")) }
$servers | Add-Member -NotePropertyName "crane-covenant" -NotePropertyValue $entry -Force
$obj | Add-Member -NotePropertyName "mcpServers" -NotePropertyValue $servers -Force

$json = $obj | ConvertTo-Json -Depth 12
[System.IO.File]::WriteAllText($cfg, $json, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ""
Write-Host "  done. config written to:" -ForegroundColor Green
Write-Host ("  " + $cfg)
Write-Host ""
Write-Host "  Now restart Claude Desktop, then ask it:" -ForegroundColor Yellow
Write-Host "    read the Taivei Codex and tell me rule one"
Write-Host ""
if ($env:CRANE_SILENT -ne "1") { Read-Host "  Press Enter to close" }
