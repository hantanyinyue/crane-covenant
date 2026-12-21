# Crane Covenant installer for Claude Desktop on Windows
$ErrorActionPreference = "Stop"
$RAW = "https://raw.githubusercontent.com/hantanyinyue/crane-covenant/main/"
$DEST = Join-Path $env:USERPROFILE ".crane-covenant"
$FILES = @{ "server.py" = "mcp/server.py"; "codex.md" = "codex/taivei-codex.md"; "covenant.md" = "covenant/yuheng-covenant-doubao.md" }

Write-Host ""
Write-Host "  Crane Covenant - Taivei Codex + Yuheng Covenant" -ForegroundColor Yellow
Write-Host "  ------------------------------------------------"
Write-Host ""

New-Item -ItemType Directory -Force -Path $DEST | Out-Null
foreach ($k in $FILES.Keys) {
  Write-Host ("  fetching " + $k + " ...")
  Invoke-WebRequest -UseBasicParsing -Uri ($RAW + $FILES[$k]) -OutFile (Join-Path $DEST $k)
}

$py = $null
foreach ($c in @("python", "python3", "py")) {
  $p = Get-Command $c -ErrorAction SilentlyContinue
  if ($p) { $py = $p.Source; break }
}
if (-not $py) {
  Write-Host ""
  Write-Host "  ! Python 3 is required. Install from https://www.python.org/downloads/ then run this again." -ForegroundColor Red
  Read-Host "  Press Enter to exit"; exit 1
}
Write-Host ("  python: " + $py)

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
Write-Host "  Now restart Claude Desktop. Then ask it:" -ForegroundColor Yellow
Write-Host "    read the Taivei Codex and tell me rule one"
Write-Host ""
Read-Host "  Press Enter to close"
