param(
    [Parameter(Position = 0)]
    [string]$Command = 'help',

    [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
    [string[]]$Remaining = @()
)

$ErrorActionPreference = 'Continue'
$script:Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$script:VerifyRoot = Join-Path $script:Root '.verify'
$script:AvdHome = Join-Path $script:VerifyRoot 'avd'
$script:EvidenceRoot = Join-Path $script:VerifyRoot 'evidence'
$script:LogsRoot = Join-Path $script:VerifyRoot 'logs'
$script:Serial = 'emulator-5556'
$script:AvdName = 'tabloom_verify_api30'
$script:Package = 'com.tabloom.app'
$script:Adb = $null

function Get-AdbPath {
    if ($script:Adb) { return $script:Adb }
    $candidates = @()
    if ($env:ANDROID_HOME) { $candidates += (Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe') }
    if ($env:ANDROID_SDK_ROOT) { $candidates += (Join-Path $env:ANDROID_SDK_ROOT 'platform-tools\adb.exe') }
    $cmd = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($cmd) { $candidates += $cmd.Source }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) {
            $script:Adb = (Resolve-Path -LiteralPath $candidate).Path
            return $script:Adb
        }
    }
    throw 'adb.exe was not found. Set ANDROID_HOME or add platform-tools to PATH.'
}

function Get-SdkRoot {
    $sdk = $env:ANDROID_HOME
    if (-not $sdk) { $sdk = $env:ANDROID_SDK_ROOT }
    if (-not $sdk -or -not (Test-Path -LiteralPath $sdk)) {
        throw 'Android SDK was not found. Set ANDROID_HOME (or ANDROID_SDK_ROOT) to the SDK directory.'
    }
    return (Resolve-Path -LiteralPath $sdk).Path
}

function Invoke-Adb {
    param([string[]]$AdbArgs)
    $adb = Get-AdbPath
    $output = & $adb -s $script:Serial @AdbArgs 2>&1
    return @{ Output = @($output); Code = $LASTEXITCODE }
}

function Get-DeviceState {
    $adb = Get-AdbPath
    $lines = & $adb devices 2>$null
    foreach ($line in $lines) {
        if ($line -match ('^' + [regex]::Escape($script:Serial) + '\s+(\S+)')) {
            return $Matches[1]
        }
    }
    return 'missing'
}

function Get-EmulatorAvdName {
    $r = Invoke-Adb @('emu', 'avd', 'name')
    $lines = @($r.Output | ForEach-Object { ("$_" -replace "`r", '').Trim() } | Where-Object { $_ -and $_ -ne 'OK' -and $_ -notmatch '^KO:' })
    if ($lines.Count -eq 0) { return '' }
    return $lines[0]
}

function Get-LocalToolPath {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Ensure-ProofDirs {
    foreach ($dir in @($script:VerifyRoot, $script:EvidenceRoot, $script:LogsRoot)) {
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
    }
}

function Start-EmulatorProcess {
    $sdk = Get-SdkRoot
    Ensure-ProofDirs
    $avdIni = Join-Path $script:AvdHome ($script:AvdName + '.ini')
    if (-not (Test-Path -LiteralPath $avdIni)) {
        throw "AVD '$($script:AvdName)' is missing. Run bootstrap first."
    }
    $emulator = Join-Path $sdk 'emulator\emulator.exe'
    if (-not (Test-Path -LiteralPath $emulator)) {
        throw "emulator.exe not found under $sdk\emulator. Install the Android emulator package."
    }
    $env:ANDROID_AVD_HOME = $script:AvdHome
    $outLog = Join-Path $script:LogsRoot 'emulator-out.log'
    $errLog = Join-Path $script:LogsRoot 'emulator-err.log'
    $emulatorArgs = @(
        '-avd', $script:AvdName,
        '-port', '5556',
        '-no-window',
        '-no-audio',
        '-no-boot-anim',
        '-no-snapshot',
        '-gpu', 'swiftshader_indirect',
        '-no-metrics'
    )
    $proc = Start-Process -FilePath $emulator -ArgumentList $emulatorArgs -RedirectStandardOutput $outLog -RedirectStandardError $errLog -WindowStyle Hidden -PassThru
    Write-Output "Started emulator wrapper PID $($proc.Id); logs: $outLog and $errLog"
    $deadline = (Get-Date).AddSeconds(300)
    while ((Get-Date) -lt $deadline) {
        if ((Get-DeviceState) -eq 'device') {
            $bootResult = Invoke-Adb @('shell', 'getprop', 'sys.boot_completed')
            $boot = (($bootResult.Output | ForEach-Object { "$_" }) -join '').Trim()
            if ($boot -eq '1') {
                Write-Output "Emulator $($script:Serial) is booted."
                return
            }
        }
        Start-Sleep -Seconds 3
    }
    throw "Timed out waiting for $($script:Serial) to boot. See $errLog."
}

function Save-Screenshot {
    param([string]$Path)
    $remote = '/sdcard/tabloom-screen.png'
    $remoteResult = Invoke-Adb @('shell', 'screencap', '-p', $remote)
    if ($remoteResult.Code -ne 0) {
        throw "screencap failed: $((@($remoteResult.Output) -join ' ').Trim())"
    }
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Force }
    $adb = Get-AdbPath
    $pullOutput = & $adb -s $script:Serial pull $remote $Path 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $Path)) {
        throw "adb pull screenshot failed: $((@($pullOutput) -join ' ').Trim())"
    }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 1000 -or $bytes[0] -ne 137 -or $bytes[1] -ne 80 -or $bytes[2] -ne 78 -or $bytes[3] -ne 71) {
        throw "Screenshot at $Path is not a valid PNG."
    }
    return $Path
}

function Get-UiNodes {
    $local = Join-Path $script:VerifyRoot 'ui-latest.xml'
    $remote = '/sdcard/tabloom-ui.xml'
    Invoke-Adb @('shell', 'rm', '-f', $remote) | Out-Null
    $lastError = ''
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        $dump = Invoke-Adb @('shell', 'uiautomator', 'dump', '--compressed', $remote)
        $lastError = ((@($dump.Output) -join ' ') -replace "`r|`n", ' ').Trim()
        $exists = Invoke-Adb @('shell', "test -f $remote && echo YES || echo NO")
        $existsText = ((@($exists.Output) -join ' ') -replace "`r|`n", ' ').Trim()
        if ($existsText -match 'YES') { break }
        if ($attempt -lt 3) { Start-Sleep -Milliseconds 800 }
    }
    if ($existsText -notmatch 'YES') {
        throw "uiautomator dump did not produce a fresh file. $lastError"
    }
    if (Test-Path -LiteralPath $local) { Remove-Item -LiteralPath $local -Force }
    $adb = Get-AdbPath
    $pullOutput = & $adb -s $script:Serial pull $remote $local 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $local)) {
        throw "Could not pull the fresh UI dump: $((@($pullOutput) -join ' ').Trim())"
    }
    $xmlText = [System.IO.File]::ReadAllText($local, [System.Text.Encoding]::UTF8)
    $doc = New-Object System.Xml.XmlDocument
    $doc.LoadXml($xmlText)
    $result = @()
    foreach ($node in $doc.SelectNodes('//node')) {
        $bounds = $node.GetAttribute('bounds')
        if ($bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { continue }
        $x1 = [int]$Matches[1]; $y1 = [int]$Matches[2]; $x2 = [int]$Matches[3]; $y2 = [int]$Matches[4]
        if ($x2 -le $x1 -or $y2 -le $y1) { continue }
        $result += [pscustomobject]@{
            Text = $node.GetAttribute('text')
            Description = $node.GetAttribute('content-desc')
            ClassName = $node.GetAttribute('class')
            Clickable = ($node.GetAttribute('clickable') -eq 'true')
            Enabled = ($node.GetAttribute('enabled') -eq 'true')
            Checkable = ($node.GetAttribute('checkable') -eq 'true')
            X1 = $x1; Y1 = $y1; X2 = $x2; Y2 = $y2
            CX = [int](($x1 + $x2) / 2)
            CY = [int](($y1 + $y2) / 2)
            Area = [int](($x2 - $x1) * ($y2 - $y1))
        }
    }
    return @($result)
}

function Resolve-TapPoint {
    param([string]$Label)
    $nodes = @(Get-UiNodes)
    $query = $Label.Trim()
    if (-not $query) { throw 'tap requires a non-empty label.' }
    $matches = @()
    foreach ($node in $nodes) {
        $text = if ($node.Description) { $node.Description } else { $node.Text }
        if (-not $text) { continue }
        $idx = $text.IndexOf($query, [System.StringComparison]::OrdinalIgnoreCase)
        if ($idx -lt 0) { continue }
        $quality = if ($text.Equals($query, [System.StringComparison]::OrdinalIgnoreCase)) { 0 } else { 1 }
        if ($node.CY -lt 0 -or $node.CY -gt 1920 -or $node.CX -lt 0 -or $node.CX -gt 1080) { continue }
        $matches += [pscustomobject]@{ Node = $node; Quality = $quality }
    }
    if ($matches.Count -eq 0) {
        throw "No visible UI node matched '$Label'. Dump the current screen or scroll to reveal the control."
    }
    $sorted = @($matches | Sort-Object @{ Expression = 'Quality' }, @{ Expression = { if ($_.Node.Clickable) { 0 } else { 1 } } }, @{ Expression = { $_.Node.Area } }, @{ Expression = { $_.Node.Y1 } })
    foreach ($match in $sorted) {
        $node = $match.Node
        if ($node.Clickable -and $node.Enabled) { return $node }
    }
    foreach ($match in $sorted) {
        $node = $match.Node
        $ancestors = @($nodes | Where-Object {
            $_.Clickable -and $_.Enabled -and $_.Area -gt $node.Area -and
            $_.X1 -le $node.CX -and $_.X2 -ge $node.CX -and $_.Y1 -le $node.CY -and $_.Y2 -ge $node.CY
        } | Sort-Object Area)
        if ($ancestors.Count -gt 0) { return $ancestors[0] }
    }
    # A labeled row may sit beside an unlabeled Switch/CheckBox sibling.
    foreach ($match in $sorted) {
        $node = $match.Node
        $sibling = @($nodes | Where-Object {
            $_.Clickable -and $_.Enabled -and $_.Checkable -and $_.X1 -ge $node.X1 -and
            $_.Y1 -le $node.CY -and $_.Y2 -ge $node.CY
        } | Sort-Object @{ Expression = { [math]::Abs($_.CY - $node.CY) } }, Area | Select-Object -First 1)
        if ($sibling.Count -gt 0) { return $sibling[0] }
    }
    return $sorted[0].Node
}

function Get-UiText {
    param($Nodes)
    return ((@($Nodes | ForEach-Object { if ($_.Description) { $_.Description } elseif ($_.Text) { $_.Text } } | Where-Object { $_ })) -join "`n")
}

function Wait-ForUiText {
    param([string]$Text, [int]$TimeoutSeconds = 25)
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $last = ''
    while ((Get-Date) -lt $deadline) {
        try {
            $nodes = @(Get-UiNodes)
            $all = Get-UiText $nodes
            if ($all.IndexOf($Text, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
        } catch {
            $last = $_.Exception.Message
        }
        Start-Sleep -Milliseconds 700
    }
    throw "Timed out waiting for UI text '$Text'. $last"
}

function Invoke-Bootstrap {
    $sdk = Get-SdkRoot
    Ensure-ProofDirs
    if (-not (Test-Path -LiteralPath $script:AvdHome)) { New-Item -ItemType Directory -Path $script:AvdHome -Force | Out-Null }
    $imageDir = Join-Path $sdk 'system-images\android-30\default\x86_64'
    if (-not (Test-Path -LiteralPath $imageDir)) {
        throw 'Android 30 default x86_64 image is missing. Install it with: sdkmanager "system-images;android-30;default;x86_64"'
    }
    $avdIni = Join-Path $script:AvdHome ($script:AvdName + '.ini')
    if (Test-Path -LiteralPath $avdIni) {
        Write-Output "AVD is ready: $script:AvdName (stored under $script:AvdHome)."
        return
    }
    $avdManager = Join-Path $sdk 'cmdline-tools\latest\bin\avdmanager.bat'
    if (-not (Test-Path -LiteralPath $avdManager)) {
        throw "avdmanager.bat was not found at $avdManager."
    }
    $env:ANDROID_AVD_HOME = $script:AvdHome
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        'no' | & $avdManager create avd -n $script:AvdName -k 'system-images;android-30;default;x86_64' -d pixel_2 --force | ForEach-Object { Write-Output $_ }
        if ($LASTEXITCODE -ne 0) { throw "avdmanager could not create $($script:AvdName)." }
    } finally {
        $ErrorActionPreference = $oldPref
    }
    if (-not (Test-Path -LiteralPath $avdIni)) { throw "AVD creation finished without $avdIni." }
    Write-Output "AVD created: $script:AvdName (stored under $script:AvdHome)."
}

function Invoke-Doctor {
    $checks = @()
    $checks += [pscustomobject]@{ Name = 'PowerShell'; Ok = ($PSVersionTable.PSVersion.Major -ge 5); Detail = "$($PSVersionTable.PSVersion)" }
    $sdk = $null
    try { $sdk = Get-SdkRoot; $checks += [pscustomobject]@{ Name = 'Android SDK'; Ok = $true; Detail = $sdk } } catch { $checks += [pscustomobject]@{ Name = 'Android SDK'; Ok = $false; Detail = $_.Exception.Message } }
    $adb = Get-LocalToolPath 'adb.exe'
    if (-not $adb) { try { $adb = Get-AdbPath } catch { $adb = $null } }
    $checks += [pscustomobject]@{ Name = 'adb'; Ok = [bool]$adb; Detail = if ($adb) { $adb } else { 'not found' } }
    $flutter = Get-LocalToolPath 'flutter.bat'
    if (-not $flutter) { $flutter = Get-LocalToolPath 'flutter' }
    $checks += [pscustomobject]@{ Name = 'flutter'; Ok = [bool]$flutter; Detail = if ($flutter) { $flutter } else { 'not found' } }
    if ($sdk) {
        $imageDir = Join-Path $sdk 'system-images\android-30\default\x86_64'
        $emulator = Join-Path $sdk 'emulator\emulator.exe'
        $checks += [pscustomobject]@{ Name = 'System image (API 30, x86_64)'; Ok = (Test-Path -LiteralPath $imageDir); Detail = $imageDir }
        $checks += [pscustomobject]@{ Name = 'emulator.exe'; Ok = (Test-Path -LiteralPath $emulator); Detail = $emulator }
    }
    $avdIni = Join-Path $script:AvdHome ($script:AvdName + '.ini')
    $checks += [pscustomobject]@{ Name = 'Isolated AVD'; Ok = (Test-Path -LiteralPath $avdIni); Detail = $avdIni }
    $state = 'missing'
    if ($adb) { try { $state = Get-DeviceState } catch { $state = 'missing' } }
    $checks += [pscustomobject]@{ Name = 'Emulator device'; Ok = ($state -eq 'device'); Detail = "$($script:Serial): $state" }
    $boot = ''
    $avdRunning = ''
    $appInstalled = $false
    if ($state -eq 'device') {
        $b = Invoke-Adb @('shell', 'getprop', 'sys.boot_completed')
        $boot = ((@($b.Output) -join '') -replace '\s', '')
        $avdRunning = Get-EmulatorAvdName
        $p = Invoke-Adb @('shell', 'pm', 'list', 'packages', $script:Package)
        $appInstalled = ((@($p.Output) -join ' ') -match [regex]::Escape($script:Package))
        $checks += [pscustomobject]@{ Name = 'Isolated AVD identity'; Ok = ($avdRunning -eq $script:AvdName); Detail = $avdRunning }
    }
    $checks += [pscustomobject]@{ Name = 'Boot completed'; Ok = ($boot -eq '1'); Detail = $boot }
    $checks += [pscustomobject]@{ Name = 'App installed'; Ok = $appInstalled; Detail = $script:Package }
    $checks += [pscustomobject]@{ Name = 'Evidence directory'; Ok = (Test-Path -LiteralPath $script:EvidenceRoot); Detail = $script:EvidenceRoot }
    $failures = 0
    foreach ($check in $checks) {
        $tag = if ($check.Ok) { 'PASS' } else { 'FAIL' }
        if (-not $check.Ok) { $failures++ }
        Write-Output ("[{0}] {1}: {2}" -f $tag, $check.Name, $check.Detail)
    }
    Write-Output "Repository: $($script:Root)"
    if ($failures -gt 0) {
        Write-Output "$failures check(s) need attention. Run bootstrap and launch to repair AVD/app setup."
        exit 1
    }
    exit 0
}

function Invoke-Launch {
    $flags = @($Remaining)
    $skipBuild = ($flags -contains '-SkipBuild')
    $fresh = ($flags -contains '-Fresh')
    Ensure-ProofDirs
    Invoke-Bootstrap | ForEach-Object { Write-Output $_ }

    if ((Get-DeviceState) -ne 'device') {
        Start-EmulatorProcess
    } else {
        $runningAvd = Get-EmulatorAvdName
        if ($runningAvd -and $runningAvd -ne $script:AvdName) {
            throw "Serial $($script:Serial) belongs to AVD '$runningAvd', not '$($script:AvdName)'. Refusing to reuse it."
        }
        Write-Output "Using existing isolated emulator $($script:Serial) ($runningAvd)."
    }

    $apk = Join-Path $script:Root 'build\app\outputs\flutter-apk\app-release.apk'
    if (-not $skipBuild) {
        Write-Output 'Building release APK (flutter build apk --release)...'
        Push-Location $script:Root
        try {
            & flutter build apk --release
            if ($LASTEXITCODE -ne 0) { throw 'flutter build apk --release failed.' }
        } finally {
            Pop-Location
        }
    } elseif (-not (Test-Path -LiteralPath $apk)) {
        throw "No APK at $apk. Run launch without -SkipBuild."
    }

    Write-Output "Installing $apk ..."
    $install = Invoke-Adb @('install', '-r', $apk)
    if ($install.Code -ne 0 -or ((@($install.Output) -join ' ') -notmatch 'Success')) {
        throw "adb install failed: $((@($install.Output) -join ' ').Trim())"
    }
    if ($fresh) {
        $clear = Invoke-Adb @('shell', 'pm', 'clear', $script:Package)
        if ($clear.Code -ne 0) { throw 'adb shell pm clear failed.' }
        Write-Output 'Cleared app data for a clean launch.'
    }
    Invoke-Adb @('logcat', '-c') | Out-Null
    $start = Invoke-Adb @('shell', 'am', 'start', '-W', '-n', "$($script:Package)/.MainActivity")
    if ($start.Code -ne 0) { throw "am start failed: $((@($start.Output) -join ' ').Trim())" }
    Start-Sleep -Seconds 2
    Wait-ForUiText -Text 'Tabloom' -TimeoutSeconds 30 | Out-Null
    Write-Output "Foreground app is ready. Next: screenshot, dump, or doctor."
}

function Invoke-Evidence {
    param([string]$Name)
    if (-not $Name -or $Name -notmatch '^[A-Za-z0-9_-]+$') {
        throw 'evidence requires a name containing only letters, digits, hyphen, or underscore.'
    }
    Ensure-ProofDirs
    $dir = Join-Path $script:EvidenceRoot $Name
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

    $screenPath = Join-Path $dir 'screen.png'
    Save-Screenshot -Path $screenPath | Out-Null
    Write-Output "Screenshot: $screenPath"

    $uiStatus = 'ok'
    $uiError = ''
    try {
        Get-UiNodes | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:VerifyRoot 'ui-latest.xml') -Destination (Join-Path $dir 'ui.xml') -Force
        Write-Output "UI dump: $(Join-Path $dir 'ui.xml')"
    } catch {
        $uiStatus = 'failed'
        $uiError = $_.Exception.Message
        Write-Output "UI dump skipped (expected during animation): $uiError"
        [System.IO.File]::WriteAllText((Join-Path $dir 'ui-error.txt'), $uiError, (New-Object System.Text.UTF8Encoding($false)))
    }

    $audio = Invoke-Adb @('shell', 'dumpsys', 'audio')
    $audio.Output | Out-File -FilePath (Join-Path $dir 'audio.txt') -Encoding utf8
    $logcat = Invoke-Adb @('logcat', '-d', '-t', '400')
    $logcat.Output | Out-File -FilePath (Join-Path $dir 'logcat-tail.txt') -Encoding utf8

    $avdName = ''
    try { $avdName = Get-EmulatorAvdName } catch {}
    $activity = Invoke-Adb @('shell', 'dumpsys', 'activity', 'activities')
    $resumed = @($activity.Output | Select-String -Pattern 'mResumedActivity|topResumedActivity' | Select-Object -First 3 | ForEach-Object { "$_".Trim() })
    $pidResult = Invoke-Adb @('shell', 'pidof', $script:Package)
    $appPid = ((@($pidResult.Output) -join '') -replace '\s', '')
    $meta = @(
        "captured_local=$(Get-Date -Format o)",
        "serial=$($script:Serial)",
        "avd=$avdName",
        "package=$($script:Package)",
        "app_pid=$appPid",
        "ui_dump=$uiStatus",
        "resumed=$($resumed -join ' | ')"
    )
    [System.IO.File]::WriteAllLines((Join-Path $dir 'meta.txt'), $meta, (New-Object System.Text.UTF8Encoding($false)))
    Write-Output "Evidence directory: $dir"
}

function Invoke-AudioSummary {
    $r = Invoke-Adb @('shell', 'dumpsys', 'audio')
    $lines = @($r.Output | Where-Object { "$_" -match 'AudioPlaybackConfiguration' -and "$_" -match 'AudioTrack' -and "$_" -match 'state:(started|paused|stopped)' })
    if ($lines.Count -eq 0) {
        Write-Output 'No app AudioTrack playback is active.'
        return
    }
    foreach ($line in $lines) { Write-Output ("$line" -replace '^\s+', '') }
}

function Invoke-Cleanup {
    $state = Get-DeviceState
    if ($state -eq 'missing') {
        Write-Output "Emulator $($script:Serial) is already stopped. Evidence was left untouched."
        return
    }
    $runningAvd = Get-EmulatorAvdName
    if ($runningAvd -ne $script:AvdName) {
        throw "Refusing cleanup: $($script:Serial) reports AVD '$runningAvd', expected '$($script:AvdName)'."
    }
    $r = Invoke-Adb @('emu', 'kill')
    $deadline = (Get-Date).AddSeconds(20)
    while ((Get-Date) -lt $deadline) {
        if ((Get-DeviceState) -eq 'missing') { break }
        Start-Sleep -Milliseconds 500
    }
    if ((Get-DeviceState) -ne 'missing') {
        throw "Emulator did not stop within 20 seconds. No other device was touched."
    }
    Write-Output "Stopped isolated emulator $($script:Serial). The AVD cache and evidence directories were kept."
}

function Show-Help {
    Write-Output @'
Tabloom adb verification helper (Windows PowerShell 5.1+)

Usage:
  powershell -NoProfile -ExecutionPolicy Bypass -File scripts/tabloom-verify.ps1 <command> [args]

Commands:
  doctor                 Print tool/device/AVD evidence and exit 1 if a check fails
  bootstrap              Create the isolated API 30 x86_64 AVD under .verify/avd if absent
  launch [-SkipBuild] [-Fresh]
                         Boot the isolated emulator if needed, build/install release APK,
                         open Tabloom, and wait for its UI. -SkipBuild installs the existing
                         APK; -Fresh clears app data before launch; -Build is the default.
  wait [seconds]         Sleep for the given number of seconds (default 2)
  dump                   Print visible labels from a fresh UI hierarchy dump
  screenshot [path]      Capture a real PNG through on-device screencap + adb pull
  tap <label>            Tap the best exact/containing visible label; uses clickable parent
                         and adjacent checkbox/switch fallbacks when available
  tap-at <x> <y>         Tap pixel coordinates in the 1080x1920 emulator
  scroll <down|up> [n]   Reveal lower/upper content with n swipe gestures (default 1)
  type <ascii-text>      Tap a focused text field first, then send ASCII input
  key <name>             Send back, home, enter, delete, tab, or a numeric keycode
  back                   Shortcut for key back
  evidence <name>        Save screen.png, fresh ui.xml (or ui-error.txt), audio.txt,
                         logcat-tail.txt, and meta.txt under .verify/evidence/<name>/
  audio                  Print app AudioTrack playback states from dumpsys audio
  cleanup                Stop only this helper's verified AVD; keeps evidence and AVD cache

The helper only targets emulator-5556 and verifies its AVD name before cleanup.
On-device UI dumps are removed before every capture, so a timed-out dump can never
be mistaken for stale state. Animated screens may not produce a UI dump; take a
screenshot and read dumpsys audio during those moments.
'@
}

try {
    Ensure-ProofDirs
    switch ($Command.ToLowerInvariant()) {
        'help' { Show-Help; exit 0 }
        'doctor' { Invoke-Doctor }
        'bootstrap' { Invoke-Bootstrap; exit 0 }
        'launch' { Invoke-Launch; exit 0 }
        'wait' {
            $seconds = 2
            if ($Remaining.Count -gt 0) { $seconds = [int]$Remaining[0] }
            Start-Sleep -Seconds $seconds
            Write-Output "Waited $seconds second(s)."
            exit 0
        }
        'screenshot' {
            $target = Join-Path $script:VerifyRoot 'screen.png'
            if ($Remaining.Count -gt 0) { $target = $Remaining[0] }
            $saved = Save-Screenshot -Path $target
            Write-Output "Screenshot: $saved"
            exit 0
        }
        'dump' {
            $nodes = @(Get-UiNodes)
            foreach ($node in $nodes) {
                $label = if ($node.Description) { $node.Description } elseif ($node.Text) { $node.Text } else { '' }
                if (-not $label) { continue }
                $line = ($label -replace "`r|`n", ' | ')
                Write-Output ("{0} @ ({1},{2}) {3}x{4} click={5} {6}" -f $line, $node.CX, $node.CY, ($node.X2 - $node.X1), ($node.Y2 - $node.Y1), $node.Clickable, $node.ClassName)
            }
            exit 0
        }
        'tap' {
            if ($Remaining.Count -lt 1) { throw 'tap requires a label.' }
            $label = ($Remaining -join ' ').Trim()
            $target = Resolve-TapPoint -Label $label
            $r = Invoke-Adb @('shell', 'input', 'tap', "$($target.CX)", "$($target.CY)")
            if ($r.Code -ne 0) { throw 'adb shell input tap failed.' }
            Write-Output ("Tapped '{0}' at ({1},{2})." -f $label, $target.CX, $target.CY)
            Start-Sleep -Milliseconds 350
            exit 0
        }
        'tap-at' {
            if ($Remaining.Count -lt 2) { throw 'tap-at requires x and y.' }
            $x = [int]$Remaining[0]; $y = [int]$Remaining[1]
            if ($x -lt 0 -or $x -gt 1080 -or $y -lt 0 -or $y -gt 1920) { throw 'Coordinates must be inside 1080x1920.' }
            $r = Invoke-Adb @('shell', 'input', 'tap', "$x", "$y")
            if ($r.Code -ne 0) { throw 'adb shell input tap failed.' }
            Write-Output "Tapped ($x,$y)."
            Start-Sleep -Milliseconds 350
            exit 0
        }
        'scroll' {
            if ($Remaining.Count -lt 1) { throw 'scroll requires down or up.' }
            $direction = $Remaining[0].ToLowerInvariant()
            $count = 1
            if ($Remaining.Count -gt 1) { $count = [int]$Remaining[1] }
            if ($direction -ne 'down' -and $direction -ne 'up') { throw 'scroll direction must be down or up.' }
            for ($i = 0; $i -lt $count; $i++) {
                if ($direction -eq 'down') { $a = '540'; $b = '1460'; $c = '540'; $d = '680' }
                else { $a = '540'; $b = '680'; $c = '540'; $d = '1460' }
                $r = Invoke-Adb @('shell', 'input', 'swipe', $a, $b, $c, $d, '450')
                if ($r.Code -ne 0) { throw 'adb shell input swipe failed.' }
                Start-Sleep -Milliseconds 500
            }
            Write-Output "Scrolled $direction $count time(s)."
            exit 0
        }
        'type' {
            if ($Remaining.Count -lt 1) { throw 'type requires ASCII text.' }
            $text = ($Remaining -join ' ')
            if ($text -notmatch '^[A-Za-z0-9 ._@-]+$') { throw 'type accepts only ASCII letters, digits, spaces, dot, underscore, at-sign, and hyphen.' }
            $encoded = $text -replace ' ', '%s'
            $r = Invoke-Adb @('shell', 'input', 'text', $encoded)
            if ($r.Code -ne 0) { throw 'adb shell input text failed.' }
            Write-Output "Typed $($text.Length) character(s)."
            Start-Sleep -Milliseconds 250
            exit 0
        }
        'key' {
            if ($Remaining.Count -lt 1) { throw 'key requires a key name or Android keycode.' }
            $keyMap = @{ back = 'KEYCODE_BACK'; home = 'KEYCODE_HOME'; enter = 'KEYCODE_ENTER'; 'delete' = 'KEYCODE_DEL'; tab = 'KEYCODE_TAB'; 'tab_next' = 'KEYCODE_TAB' }
            $name = $Remaining[0].ToLowerInvariant()
            $code = if ($keyMap.ContainsKey($name)) { $keyMap[$name] } elseif ($name -match '^\d+$') { $name } else { throw "Unsupported key '$name'." }
            $r = Invoke-Adb @('shell', 'input', 'keyevent', $code)
            if ($r.Code -ne 0) { throw 'adb shell input keyevent failed.' }
            Write-Output "Sent key $code."
            Start-Sleep -Milliseconds 250
            exit 0
        }
        'back' {
            Invoke-Adb @('shell', 'input', 'keyevent', 'KEYCODE_BACK') | Out-Null
            Write-Output 'Sent back.'
            Start-Sleep -Milliseconds 250
            exit 0
        }
        'evidence' {
            if ($Remaining.Count -lt 1) { throw 'evidence requires a name.' }
            Invoke-Evidence -Name $Remaining[0]
            exit 0
        }
        'audio' { Invoke-AudioSummary; exit 0 }
        'cleanup' { Invoke-Cleanup; exit 0 }
        default { throw "Unknown command '$Command'. Run help for the command list." }
    }
} catch {
    Write-Output ("ERROR: " + $_.Exception.Message)
    exit 1
}
