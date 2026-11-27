#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

# === CONFIGURACIÓN ===
$WorkDir      = 'C:\TIA19_Setup'
$DriveAuto    = 'gdrive:TIA_Portal_V19_Auto'
$DriveSource  = 'gdrive:Tia_Portal.19'
$TiaZip       = Join-Path $WorkDir 'Tia V19.zip'
$TiaExtract   = Join-Path $WorkDir 'Extracted'
$SxsDir       = Join-Path $WorkDir 'sxs'
$LicSource    = Join-Path $WorkDir 'Licenses'
$LicDest      = 'C:\AX NF ZZ'

function Test-RebootPending {
    $p = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue).PendingFileRenameOperations
    $wu = Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    $cbs = Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    return ($null -ne $p -and $p.Count -gt 0) -or $wu -or $cbs
}

function Test-AppInstalled($Pattern) {
    $paths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $null -ne (Get-ItemProperty $paths -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match $Pattern })
}

New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null

# 1. Instalar rclone si falta y asegurar conexión con Google Drive
if (-not (Get-Command rclone -ErrorAction SilentlyContinue)) {
    Write-Host '[1/5] Instalando rclone...' -ForegroundColor Cyan
    winget install -e --id Rclone.Rclone --accept-source-agreements --accept-package-agreements
    $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
}

$remoteName = ($DriveAuto -split ':')[0]
if (-not ((rclone listremotes) -match "^${remoteName}:")) {
    Write-Host "No existe el remoto '$remoteName'. Configura Google Drive en rclone ahora:" -ForegroundColor Yellow
    rclone config
}

# 2. Requisitos de Windows: .NET 3.5 (online -> fallback offline sxs) + IIS
$net35 = (Get-WindowsOptionalFeature -Online -FeatureName NetFx3).State
if ($net35 -ne 'Enabled') {
    Write-Host '[2/5] Activando .NET Framework 3.5...' -ForegroundColor Cyan
    try {
        Enable-WindowsOptionalFeature -Online -FeatureName NetFx3 -All -NoRestart -ErrorAction Stop | Out-Null
    } catch {
        Write-Warning 'Fallo online (p. ej. red restringida). Descargando carpeta sxs desde Google Drive...'
        rclone copy "$DriveAuto/sxs" $SxsDir --progress
        DISM /Online /Enable-Feature /FeatureName:NetFx3 /All /LimitAccess /Source:$SxsDir
    }
}

$iisFeatures = @('IIS-WebServerRole','IIS-WebServer','IIS-CommonHttpFeatures','IIS-ManagementConsole')
foreach ($f in $iisFeatures) {
    if ((Get-WindowsOptionalFeature -Online -FeatureName $f).State -ne 'Enabled') {
        Enable-WindowsOptionalFeature -Online -FeatureName $f -All -NoRestart | Out-Null
    }
}

if (Test-RebootPending) {
    Write-Host 'Reinicio necesario tras activar requisitos de Windows. Reinicia y vuelve a ejecutar el mismo comando.' -ForegroundColor Yellow
    exit 0
}

# 3. Descargar paquete de TIA Portal V19 y licencias oficiales (si existen en Drive)
Write-Host '[3/5] Sincronizando archivos desde Google Drive...' -ForegroundColor Cyan
rclone copy "$DriveSource/Tia V19.zip" $WorkDir --progress
rclone copy "$DriveAuto/Licenses" $LicSource --progress 2>$null

if ((Test-Path $TiaZip) -and (-not (Test-Path $TiaExtract))) {
    Write-Host 'Extrayendo Tia V19.zip...' -ForegroundColor Cyan
    Expand-Archive -Path $TiaZip -DestinationPath $TiaExtract -Force
}

# 4. Instalar TIA Portal V19 (STEP 7 + WinCC + ALM) en modo silencioso (Español + Inglés)
if (-not (Test-AppInstalled 'TIA Portal V19|STEP 7.*V19')) {
    $startTia = Get-ChildItem -Path $TiaExtract -Recurse -Filter 'Start.exe' -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match 'Step 7|STEP7|WinCC' } |
        Select-Object -First 1
    if ($startTia) {
        Write-Host '[4/5] Instalando TIA Portal V19 (tarda varios minutos)...' -ForegroundColor Cyan
        Start-Process -FilePath $startTia.FullName -ArgumentList '/silent /lang=es-ES,en-US' -Wait
        if (Test-RebootPending) {
            Write-Host 'TIA Portal V19 instalado. Reinicia Windows y vuelve a ejecutar el mismo comando.' -ForegroundColor Yellow
            exit 0
        }
    } else {
        Write-Warning "No se encontro Start.exe de STEP 7/WinCC dentro de $TiaExtract"
    }
}

# 5. Instalar S7-PLCSIM V19 + copiar licencias oficiales desde Drive
if (-not (Test-AppInstalled 'S7-PLCSIM V19')) {
    $startPlcsim = Get-ChildItem -Path $TiaExtract -Recurse -Filter 'Start.exe' -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match 'PLCSIM' } |
        Select-Object -First 1
    if ($startPlcsim) {
        Write-Host '[5/5] Instalando S7-PLCSIM V19...' -ForegroundColor Cyan
        Start-Process -FilePath $startPlcsim.FullName -ArgumentList '/silent' -Wait
    }
}

if (Test-Path $LicSource) {
    Write-Host 'Copiando licencias oficiales desde Google Drive...' -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $LicDest -Force | Out-Null
    Copy-Item -Path "$LicSource\*" -Destination $LicDest -Recurse -Force
}

Write-Host 'Instalacion completa. Si Windows pide reiniciar, hazlo antes de abrir TIA Portal V19.' -ForegroundColor Green
