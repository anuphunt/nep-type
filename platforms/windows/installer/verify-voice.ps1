# What voice typing adds to the installer that people get, what it never does, and that a version built
# without it takes it away again. Runs on a machine of its own, on the package that verify.ps1 checked.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
    throw 'This changes machine registration and must run on a disposable GitHub-hosted Windows runner.'
}
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$output = Join-Path $root 'build/windows-installer-without-voice' # and the logs of this check
$read = { param($path) $made = Get-Content (Join-Path $root $path) -Raw | ConvertFrom-Json; $made | Add-Member path (Join-Path (Split-Path (Join-Path $root $path)) $made.filename); $made }
$package = & $read 'build/windows-installer/package.json'
$older = & $read 'build/windows-installer/upgrade-fixture/package.json'
$without = & $read 'build/windows-installer-without-voice/package.json'
$tests = Join-Path $root 'build/windows/Release'
$tests32 = Join-Path $root 'build/windows-x86/Release'
$testHelper = Join-Path $tests 'voice-helper/NepTypeVoice.exe'
$installed = Join-Path $env:ProgramFiles 'NepType'
$keyboardRoot = Join-Path $env:ProgramFiles 'NepType Keyboard'
$registry = 'HKLM:/Software/Classes/CLSID/{B6A68F96-5819-4B7F-8569-A11590D12001}/InprocServer32'
$reports = 'HKLM:/SOFTWARE/Microsoft/Windows/Windows Error Reporting/ExcludedApplications'
$voiceFiles = @('NepTypeVoice.exe', 'neptype_voice.dll', 'libcactus.dll', 'voice-model.bin')
# As if this account had just looked for word fixes: CI never asks neptype.com for them.
$wordTimes = 'HKCU:/Software/NepType/Words'
$wordsChecked = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
New-Item $wordTimes -Force | Out-Null
New-ItemProperty $wordTimes -Name LastSuccess -Value $wordsChecked -PropertyType QWord -Force | Out-Null
$checks = [System.Collections.Generic.List[string]]::new()
$sizes = [ordered]@{}
function Check($value, [string]$name) { if (!$value) { throw "FAILED: $name" }; $checks.Add($name); Write-Host "PASS: $name" }
function Hash([string]$path) { (Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant() }
function Folder { Split-Path ([string](Get-Item -LiteralPath $registry).GetValue('')) }
function Voice-Files { @(Get-ChildItem $keyboardRoot, $installed -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -in $voiceFiles }) }
function Pending { (Get-ItemProperty 'HKLM:/SYSTEM/CurrentControlSet/Control/Session Manager').PendingFileRenameOperations -join "`n" }
function Megabytes([string[]]$folders) { [Math]::Round((Get-ChildItem $folders -Recurse -File | Measure-Object Length -Sum).Sum / 1MB, 1) }
function Install($made, [string]$label) {
    $process = Start-Process $made.path -ArgumentList @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-', "/LOG=`"$output/$label.log`"") -Wait -PassThru
    Check ($process.ExitCode -eq 0) "$label succeeds"
    Check ((Get-Content "$output/$label.log" -Raw) -notmatch '(?i)(raised an exception|Runtime error)') "$label has no ignored exceptions"
}
function Check-VoiceFiles {
    foreach ($name in $voiceFiles) { Check ((Hash (Join-Path (Folder) $name)) -eq $package.voicePayload.$name.sha256) "Installed as packaged: $name" }
    foreach ($name in 'RUNTIME-LICENSE', 'MODEL-LICENSE', 'MODEL-NOTICE') { Check ((Hash (Join-Path $installed "licenses/voice/$name")) -eq (Hash (Join-Path $root "build/voice-runtime/licenses/$name"))) "Notice installed: $name" }
    Check ((Hash (Join-Path $installed 'licenses/voice/MINGW-W64-RUNTIME.txt')) -eq (Hash "$PSScriptRoot/licenses/MINGW-W64-RUNTIME.txt")) 'Notice installed: MINGW-W64-RUNTIME.txt'
}
function Run([string]$program, [string[]]$arguments, [string]$name) {
    & $program @arguments 2>&1 | Tee-Object -FilePath "$output/tests.log" -Append | Write-Host
    Check ($LASTEXITCODE -eq 0) $name
}
# Runs the block with no network for any program.
$rule = 'NepType voice test: no network'
function Without-Network([scriptblock]$block) {
    foreach ($direction in 'Outbound', 'Inbound') { New-NetFirewallRule -DisplayName $rule -Direction $direction -Action Block -Profile Any | Out-Null }
    try {
        $reached = try { Invoke-WebRequest 'https://neptype.com' -TimeoutSec 5 | Out-Null; $true } catch { $false }
        Check (!$reached) 'The network is blocked'
        & $block
    } finally { Get-NetFirewallRule -DisplayName $rule | Remove-NetFirewallRule }
}
$held = $null
try {
    # Speech to a text field, before anything is installed: these tests register a keyboard themselves.
    $clip = @("$root/build/voice-clip.wav", "$root/build/voice-clip.txt")
    Copy-Item (Join-Path $tests 'neptype.pack') $tests32
    Without-Network {
        Run (Join-Path $tests 'NepTypeVoiceTsfTests.exe') (@((Join-Path $tests 'NepTypeTsf.dll'), $testHelper, '--clip') + $clip + "$tests/voice") 'Speech reaches a 64-bit app with the network blocked'
        Run (Join-Path $tests32 'NepTypeVoiceTsfTests.exe') (@((Join-Path $tests32 'NepTypeTsf32.dll'), $testHelper, '--clip') + $clip + "$tests/voice") 'Speech reaches a 32-bit app with the network blocked'
    }

    Check ($package.tested -and (Hash $package.path) -eq $package.sha256) 'This is the installer that passed the full check'
    Check ($package.voiceTyping -and $older.voiceTyping) 'An ordinary package has voice typing'
    # Built with the voice files at hand.
    Check (!$without.voiceTyping -and !$without.voicePayload) 'The package without voice typing says so'

    Install $older 'voice-install'
    $first = Folder
    $sizes.installedMB = Megabytes @($installed, $keyboardRoot)
    Install $package 'voice-upgrade'
    $folder = Folder
    Check ($folder -ne $first) 'The upgrade is in a folder of its own'
    Check-VoiceFiles
    foreach ($name in $voiceFiles) { Check (!(Test-Path (Join-Path $first $name))) "Not kept in the older version's folder: $name" }
    Check ((Get-Content (Join-Path $installed 'README.txt') -Raw) -match 'NepTypeVoice\.exe') 'The text shown by setup names the helper program'
    Check (@(Get-ChildItem $keyboardRoot -Recurse -Filter voice-model.bin).Count -eq 1) 'One model in the keyboard folders after an upgrade'
    $sizes.installedAfterUpgradeMB = Megabytes @($installed, $keyboardRoot)
    Check ((Get-Content (Join-Path $keyboardRoot 'setup.ini') -Raw) -match [Regex]::Escape("Pad=$installed\NepType.exe")) 'Setup recorded which pad may practise'
    Check ((Get-ItemProperty $reports).'NepTypeVoice.exe' -eq 1) 'Windows makes no crash report of the helper'

    # Changed or missing files are refused.
    $setup = Join-Path $installed 'NepTypeKeyboardSetup.exe'
    $changed = Join-Path $output 'changed-payload'
    foreach ($name in 'voice-model.bin', 'libcactus.dll') {
        foreach ($missing in $false, $true) {
            Copy-Item (Join-Path $installed 'keyboard-payload') $changed -Recurse
            $path = Join-Path $changed $name
            if ($missing) { Remove-Item $path } else { $data = [IO.File]::ReadAllBytes($path); $data[1000] = $data[1000] -bxor 1; [IO.File]::WriteAllBytes($path, $data) }
            $said = & $setup begin $changed $package.version ([Guid]::NewGuid().ToString('N')) 2>&1 | Out-String
            Write-Host $said
            Check ($LASTEXITCODE -ne 0 -and (Folder) -eq $folder) "Setup refuses a $(if ($missing) { 'missing' } else { 'changed' }) $name"
            if (!$missing) { Check ($said -match 'Voice typing files do not match') "It says why: $name" }
            Remove-Item $changed -Recurse -Force
        }
    }

    # What the programs load, and what starts them.
    $vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
    $dumpbin = (& $vswhere -latest -products '*' -find 'VC/Tools/MSVC/**/bin/Hostx64/x64/dumpbin.exe' | Select-Object -First 1)
    foreach ($path in @(@('NepTypeVoice.exe', 'neptype_voice.dll', 'libcactus.dll', 'NepTypeTsf.dll', 'NepTypeTsf32.dll', 'NepTypeEngine.dll', 'NepTypeEngine32.dll') | ForEach-Object { Join-Path $folder $_ }) + $setup + (Join-Path $installed 'NepType.exe')) {
        $name = Split-Path $path -Leaf
        $needs = & $dumpbin /DEPENDENTS $path | Out-String
        if ($LASTEXITCODE) { throw 'dumpbin failed' }
        $needs | Set-Content "$output/$name.dependencies.txt"
        # The pad looks for updates and word fixes, so it alone may use the network.
        if ($name -ne 'NepType.exe') { Check ($needs -notmatch '(?i)(winhttp|wininet|ws2_32|wsock32|urlmon|webio|websocket|dnsapi|iphlpapi|winsparkle)\.dll') "$name links no network library" }
        Check ($needs -notmatch '(?i)(VCRUNTIME|MSVCP|CONCRT)\d+.*\.dll') "$name needs no separate Visual C++ runtime"
        if ($name -ne 'libcactus.dll') { Check ($needs -notmatch '(?im)^\s+libcactus\.dll') "$name does not link the speech engine" }
        if ($name -ne 'NepTypeVoice.exe') { Check ($needs -notmatch '(?im)^\s+neptype_voice\.dll') "$name does not link the voice library" }
    }
    $starts = @('HKLM:/Software/Microsoft/Windows/CurrentVersion/Run', 'HKCU:/Software/Microsoft/Windows/CurrentVersion/Run', 'HKLM:/Software/WOW6432Node/Microsoft/Windows/CurrentVersion/Run') | Where-Object { Test-Path $_ } | ForEach-Object { Get-ItemProperty $_ | Out-String }
    Check (($starts -join '') -notmatch 'NepTypeVoice') 'Nothing starts the helper at sign-in'
    Check (@(Get-CimInstance Win32_Service | Where-Object { $_.PathName -match 'NepType' }).Count -eq 0) 'There is no NepType service'
    Check (@(Get-ScheduledTask | Where-Object { ($_.Actions | Out-String) -match 'NepType' }).Count -eq 0) 'There is no NepType task'

    # The installed keyboard, pad and helper together. This machine has no microphone.
    Run (Join-Path $tests 'NepTypeVoiceTsfTests.exe') @((Join-Path $folder 'NepTypeTsf.dll'), '--existing') 'The installed helper answers the 64-bit keyboard'
    Check (Get-Process NepTypeVoice -ErrorAction SilentlyContinue) 'The helper stays for a while'
    Run (Join-Path $tests32 'NepTypeVoiceTsfTests.exe') @((Join-Path $folder 'NepTypeTsf32.dll'), '--existing') 'The installed helper answers the 32-bit keyboard'
    Run (Join-Path $tests 'NepTypePracticeTests.exe') @('installed', (Join-Path $installed 'NepType.exe'), $output) 'The installed pad practises with the installed helper'
    Run (Join-Path $tests 'NepTypePracticeTests.exe') @('behind', (Join-Path $installed 'NepType.exe'), $output) 'The installed pad gets no microphone behind another window'
    $copy = Join-Path $output 'copied-pad'
    Copy-Item $installed $copy -Recurse
    Run (Join-Path $tests 'NepTypePracticeTests.exe') @('copied', (Join-Path $copy 'NepType.exe'), $output) 'A copy of the pad in another folder gets no microphone'
    Remove-Item $copy -Recurse -Force

    # Speech to text with no network for the program that does it.
    Without-Network { Run (Join-Path $tests 'NepTypeVoiceLibraryTests.exe') (@($folder) + $clip) 'The installed library turns speech into text with the network blocked' }

    # A crash leaves no report with what was said in it.
    $places = @("$env:LOCALAPPDATA/CrashDumps", "$env:LOCALAPPDATA/Microsoft/Windows/WER", "$env:ProgramData/Microsoft/Windows/WER", "$env:SystemRoot/System32/config/systemprofile/AppData/Local/CrashDumps")
    foreach ($kind in @(), @('--fast')) {
        $marker = "NEPTYPEMARK$(Get-Random)"
        & $testHelper --crash $marker @kind | Write-Host
        Check ($LASTEXITCODE -ne 0) "The helper crashed ($(if ($kind) { 'fast fail' } else { 'access violation' }))"
        Start-Sleep 5
        $left = @(Get-ChildItem $places -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match 'NepTypeVoice' -or (Select-String -LiteralPath $_.FullName -Pattern $marker -SimpleMatch -Quiet -ErrorAction SilentlyContinue) })
        Check ($left.Count -eq 0) 'No crash report of it is anywhere'
    }
    # An administrator can ask Windows for dumps of every crash. What happens then is only recorded.
    $dumps = 'HKLM:/SOFTWARE/Microsoft/Windows/Windows Error Reporting/LocalDumps'
    New-Item $dumps -Force | Out-Null; New-ItemProperty $dumps -Name DumpType -Value 2 -PropertyType DWord -Force | Out-Null
    foreach ($kind in @(), @('--fast')) { & $testHelper --crash LOCALDUMPS @kind | Out-Null; Start-Sleep 5 }
    Write-Host "RECORDED: with LocalDumps turned on by an administrator, Windows kept $(@(Get-ChildItem $places -Recurse -File -Filter 'NepTypeVoice*' -ErrorAction SilentlyContinue).Count) dumps of 2 crashes"
    Remove-Item $dumps -Recurse -Force

    # A version without voice typing over it, with a helper running: none of it is left.
    function Start-Helper {
        Run (Join-Path $tests 'NepTypeVoiceTsfTests.exe') @((Join-Path (Folder) 'NepTypeTsf.dll'), '--existing') 'The keyboard started the helper'
        Start-Sleep 13 # what it says goes away; over that it would not end
        Check (Get-Process NepTypeVoice -ErrorAction SilentlyContinue) 'The helper runs'
    }
    Start-Helper
    Install $without 'without-voice-over-voice'
    Check ((Folder) -ne $folder) 'The keyboard of that version is registered'
    Check (!(Get-Process NepTypeVoice -ErrorAction SilentlyContinue)) 'Setup asked the helper to end'
    $left = @(Voice-Files); $pending = Pending
    Check (@($left | Where-Object { $pending.IndexOf($_.FullName, [StringComparison]::OrdinalIgnoreCase) -lt 0 }).Count -eq 0) 'No voice file stays'
    Check (@(Get-ChildItem (Folder) | Where-Object { $_.Name -in $voiceFiles }).Count -eq 0) 'None is beside the keyboard'
    Check (!(Test-Path (Join-Path $installed 'licenses/voice'))) 'Nor are their notices'
    Run (Join-Path $tests 'NepTypePracticeTests.exe') @('without-voice', (Join-Path $installed 'NepType.exe'), $output) 'Its pad shows nothing about voice typing'
    Check ((Get-Content (Join-Path $installed 'README.txt') -Raw) -notmatch '(?i)voice') 'Nor does the text shown by setup'
    $times = Get-ItemProperty $wordTimes
    Check ($times.LastSuccess -eq $wordsChecked -and $null -eq $times.PSObject.Properties['LastFailure']) 'The shipped pads made no word check, as none was due'

    # The ordinary version over one without voice typing, as for people who update.
    Install $package 'voice-over-without-voice'
    Check-VoiceFiles
    Check (@(Get-ChildItem $keyboardRoot -Recurse -Filter voice-model.bin).Count -eq 1) 'Still one model after more upgrades'
    Start-Helper
    # Removal with that helper running, which is asked to end, and a file in use, which goes at the next restart.
    $folder = Folder; $model = Join-Path $folder 'voice-model.bin'
    $held = [IO.File]::Open($model, 'Open', 'Read', 'Read')
    $process = Start-Process "$installed/unins000.exe" -ArgumentList @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/LOG=`"$output/voice-uninstall.log`"") -Wait -PassThru
    Check ($process.ExitCode -eq 0) 'Removal succeeds'
    Check (!(Test-Path $registry) -and !(Test-Path $installed)) 'The keyboard and the pad are gone'
    Check ((Test-Path $model) -and (Pending).IndexOf($model, [StringComparison]::OrdinalIgnoreCase) -ge 0) 'A file in use goes at the next restart'
    Check ($null -eq (Get-ItemProperty $reports -ErrorAction SilentlyContinue).'NepTypeVoice.exe') 'The crash report setting is removed'
    Check (!(Get-Process NepTypeVoice -ErrorAction SilentlyContinue)) 'No helper is left running'
    $success = $true
} finally {
    if ($held) { $held.Dispose() }
    [ordered]@{
        success = [bool]$success; sourceCommit = $package.sourceCommit; installerSha256 = $package.sha256
        installerBytes = $package.bytes; installerBytesWithoutVoice = $without.bytes; voicePayload = $package.voicePayload; sizes = $sizes; checks = $checks
        limitations = @('Windows Server 2022 on a hosted machine, with no microphone.', 'No person has tried it on a real PC.')
    } | ConvertTo-Json -Depth 5 | Set-Content "$output/verification.json" -Encoding utf8
    Get-Content "$output/verification.json" | Select-Object -First 30 | Write-Host
}
