# Laedt Godot (offizielle Version von github.com/godotengine/godot) herunter, prueft die SHA-512-Pruefsumme
# und entpackt es nach <Ziel>. Wird von DeliveryChaos.bat aufgerufen, wenn Godot nicht gefunden wurde.
# Aufruf: powershell -NoProfile -ExecutionPolicy Bypass -File install_godot.ps1 -Version 4.7.2 -Dest "C:\...\godot"
param(
    [string]$Version = "4.7.2",
    [Parameter(Mandatory = $true)][string]$Dest
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # ohne Fortschrittsbalken ist Invoke-WebRequest viel schneller
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

# Meldungen auf Deutsch, wenn Windows deutsch ist, sonst auf Englisch
$german = (Get-UICulture).Name -like "de*"
function Pick-Text([string]$De, [string]$En) { if ($german) { $De } else { $En } }

$base = "https://github.com/godotengine/godot/releases/download/$Version-stable"
$zipName = "Godot_v$Version-stable_win64.exe.zip"
$tmp = Join-Path $env:TEMP ("godot_download_" + [guid]::NewGuid().ToString("N") + ".bin")

try {
    Write-Host (Pick-Text "  Lade $zipName (ca. 86 MB) von github.com/godotengine ..." "  Downloading $zipName (about 86 MB) from github.com/godotengine ...")
    Write-Host (Pick-Text "  Das dauert je nach Internet 1-3 Minuten, bitte das Fenster nicht schliessen." "  This takes 1-3 minutes, please keep this window open.")
    Invoke-WebRequest -Uri "$base/$zipName" -OutFile $tmp -UseBasicParsing

    Write-Host (Pick-Text "  Pruefe Pruefsumme (SHA-512) ..." "  Checking the checksum (SHA-512) ...")
    $resp = Invoke-WebRequest -Uri "$base/SHA512-SUMS.txt" -UseBasicParsing
    # GitHub liefert die Datei teils als Binaerdaten aus
    if ($resp.Content -is [byte[]]) { $sums = [System.Text.Encoding]::UTF8.GetString($resp.Content) } else { $sums = [string]$resp.Content }
    $expected = $null
    foreach ($line in ($sums -split "`n")) {
        if ($line -match "^\s*([0-9a-fA-F]{128})\s+\*?$([regex]::Escape($zipName))\s*$") { $expected = $Matches[1].ToLower() }
    }
    if (-not $expected) { throw (Pick-Text "Pruefsumme fuer $zipName nicht gefunden." "No checksum found for $zipName.") }
    $actual = (Get-FileHash -Algorithm SHA512 -LiteralPath $tmp).Hash.ToLower()
    if ($actual -ne $expected) { throw (Pick-Text "Pruefsumme stimmt nicht - Download beschaedigt oder veraendert. Abbruch." "The checksum does not match - the download is damaged or was changed. Stopped.") }

    Write-Host (Pick-Text "  Entpacke nach $Dest ..." "  Extracting to $Dest ...")
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (-not (Test-Path -LiteralPath $Dest)) { New-Item -ItemType Directory -Path $Dest | Out-Null }
    $zip = [System.IO.Compression.ZipFile]::OpenRead($tmp)
    try {
        foreach ($entry in $zip.Entries) {
            # nur die beiden Programmdateien, keine Pfade aus dem Archiv uebernehmen
            if ($entry.Name -like "Godot_v*_win64*.exe") {
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $Dest $entry.Name), $true)
            }
        }
    } finally { $zip.Dispose() }

    $exe = Join-Path $Dest "Godot_v$Version-stable_win64.exe"
    if (-not (Test-Path -LiteralPath $exe)) { throw (Pick-Text "Godot-Programm nach dem Entpacken nicht gefunden." "Godot was not found after extracting.") }
    Write-Host (Pick-Text "  Godot $Version ist installiert." "  Godot $Version is installed.")
    exit 0
} catch {
    Write-Host ((Pick-Text "  FEHLER: " "  ERROR: ") + $_.Exception.Message) -ForegroundColor Red
    exit 1
} finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
}
