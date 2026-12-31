param(
    [string]$Version = '',
    [string]$OutputDirectory = '',
    [switch]$TestFixture,
    [switch]$TestRollback
)
$ErrorActionPreference = 'Stop'
# NEPTYPE_VOICE is 1 (with voice typing, as when it is not set) or 0 (without), as for the Mac.
$withVoice = switch -CaseSensitive ("$env:NEPTYPE_VOICE") {
    { $_ -in '', '1' } { $true }
    '0' { $false }
    default { throw "NEPTYPE_VOICE is 1 (with voice typing) or 0 (without), not '$env:NEPTYPE_VOICE'." }
}
Write-Host "Voice typing: $(if ($withVoice) { 'in this build' } else { 'left out of this build' })"
if ($TestRollback -and !$TestFixture) { throw 'Rollback injection is only allowed in a separately marked CI test fixture.' }
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
# The pad compares this version with the update feed, so a release installer
# must carry exactly the version the pad was built with (installer/version.txt).
$builtVersion = (Get-Content "$PSScriptRoot/version.txt" -Raw).Trim()
if (!$Version) { $Version = $builtVersion }
if (!$TestFixture -and $Version -ne $builtVersion) { throw "Release version $Version must match installer/version.txt ($builtVersion)." }
$cache = @(Get-Content "$root/build/windows/CMakeCache.txt" -ErrorAction SilentlyContinue)
$updates = $cache -contains 'NEPTYPE_ENABLE_UPDATES:BOOL=ON'
# Tests build pads with another server and shorter waits. People never get one.
foreach ($setting in 'NEPTYPE_WORDS_SERVER:STRING=https://neptype.com', 'NEPTYPE_WORDS_FIRST_WAIT:STRING=120', 'NEPTYPE_WORDS_WAIT:STRING=1800') {
    if ($updates -and $cache -cnotcontains $setting) { throw "This pad was built with other word update settings than $setting." }
}
if (!$TestFixture -and !$updates) { throw 'Release installers need in-app updates: configure CMake with -DNEPTYPE_ENABLE_UPDATES=ON.' }
if ($Version -notmatch '^(\d+)\.(\d+)\.(\d+)-preview\.(\d+)$') { throw 'Use an immutable x.y.z-preview.n version.' }
$numericVersion = "$($Matches[1]).$($Matches[2]).$($Matches[3]).$($Matches[4])"
$output = if ($OutputDirectory) { [IO.Path]::GetFullPath($OutputDirectory) } else { Join-Path $root 'build/windows-installer' }
$payload = Join-Path $root "build/windows-payload/$Version$(if (!$withVoice) { '-without-voice' })"
if (Test-Path $payload) { Remove-Item $payload -Recurse -Force }
New-Item -ItemType Directory $output, $payload -Force | Out-Null
New-Item -ItemType Directory (Join-Path $payload 'keyboard') -Force | Out-Null
Copy-Item "$root/build/windows/Release/NepTypeWindows.exe" "$payload/NepType.exe"
Copy-Item "$root/build/windows/Release/NepTypeEngine.dll" $payload
Copy-Item "$root/build/windows/Release/$(if ($withVoice) { 'NepTypeKeyboardSetupVoice.exe' } else { 'NepTypeKeyboardSetup.exe' })" "$payload/NepTypeKeyboardSetup.exe"
Copy-Item "$root/build/windows/Release/NepTypeTsf.dll" "$payload/keyboard"
Copy-Item "$root/build/windows/Release/NepTypeEngine.dll" "$payload/keyboard"
# One dictionary pack, mapped by the pad's engine and by both keyboards' engines.
Copy-Item "$root/build/windows/Release/neptype.pack" $payload
Copy-Item "$root/build/windows/Release/neptype.pack" "$payload/keyboard"
# The 32-bit keyboard for 32-bit apps such as 32-bit Word (the -A Win32 keyboard-only build).
foreach ($name in @('NepTypeTsf32.dll', 'NepTypeEngine32.dll')) {
    if (!(Test-Path "$root/build/windows/Release/$name")) { throw "The 32-bit keyboard is missing: build it and configure the x64 build with NEPTYPE_X86_KEYBOARD_DIR ($name)." }
    Copy-Item "$root/build/windows/Release/$name" "$payload/keyboard"
}
Copy-Item "$root/build/windows/Release/dictionaries" $payload -Recurse -Force
if ($updates) { Copy-Item "$root/build/windows/Release/WinSparkle.dll" $payload }
Copy-Item "$root/LICENSE" "$payload/LICENSE.txt"
Copy-Item "$root/THIRD_PARTY_NOTICES.md" $payload
Copy-Item "$PSScriptRoot/preview.txt" "$payload/README.txt"
$keyboardFiles = @('NepTypeTsf.dll', 'NepTypeEngine.dll', 'NepTypeTsf32.dll', 'NepTypeEngine32.dll', 'neptype.pack')
$voiceFiles = @('NepTypeVoice.exe', 'neptype_voice.dll', 'libcactus.dll', 'voice-model.bin')
if ($withVoice) {
    $voice = "$root/build/windows/Release/voice"
    foreach ($name in $voiceFiles) {
        if (!(Test-Path "$voice/$name")) { throw "Voice typing is incomplete: configure CMake with NEPTYPE_VOICE_DIR ($name). NEPTYPE_VOICE=0 leaves it out." }
        Copy-Item "$voice/$name" "$payload/keyboard"
    }
    $keyboardFiles += $voiceFiles
    # The speech engine is used exactly as its makers built it, so it is not signed or changed here.
    python "$root/scripts/voice-runtime.py" check --target x86_64-pc-windows-msvc
    if ($LASTEXITCODE -or (Get-FileHash "$payload/keyboard/libcactus.dll").Hash -ne (Get-FileHash "$root/build/voice-runtime/x86_64-pc-windows-msvc/libcactus.dll").Hash) { throw 'libcactus.dll is not the pinned one.' }
    $librarySize = (Get-Item "$payload/keyboard/neptype_voice.dll").Length + (Get-Item "$payload/keyboard/libcactus.dll").Length
    if ($librarySize -gt 6MB) { throw "The voice library and its engine are $librarySize bytes; 6 MB is the limit." }
    New-Item -ItemType Directory "$payload/licenses/voice" -Force | Out-Null
    foreach ($name in @('RUNTIME-LICENSE', 'MODEL-LICENSE', 'MODEL-NOTICE')) { Copy-Item "$root/build/voice-runtime/licenses/$name" "$payload/licenses/voice" }
    Copy-Item "$PSScriptRoot/licenses/MINGW-W64-RUNTIME.txt" "$payload/licenses/voice"
    [IO.File]::WriteAllBytes("$payload/README.txt", [IO.File]::ReadAllBytes("$PSScriptRoot/preview.txt") + [IO.File]::ReadAllBytes("$PSScriptRoot/preview-voice.txt"))
}
# Explicit payload: the pad, bounded native setup helper and actual TSF keyboard.
$expected = @('NepType.exe', 'NepTypeEngine.dll', 'neptype.pack', 'NepTypeKeyboardSetup.exe', 'keyboard', 'dictionaries', 'LICENSE.txt', 'THIRD_PARTY_NOTICES.md', 'README.txt')
# WinSparkle is loaded only by the pad; the keyboard payload below never gets it.
if ($updates) { $expected += 'WinSparkle.dll' }
if ($withVoice) { $expected += 'licenses' }
foreach ($item in Get-ChildItem $payload) {
    if ($item.Name -notin $expected) { throw "Unexpected payload file: $($item.Name)" }
}
foreach ($item in Get-ChildItem "$payload/keyboard") {
    if ($item.Name -notin $keyboardFiles) { throw "Unexpected keyboard payload file: $($item.Name)" }
}
$iscc = "${env:ProgramFiles(x86)}/Inno Setup 6/ISCC.exe"
if (!(Test-Path $iscc)) { throw 'Inno Setup 6 is required. No dependency will be installed automatically.' }
[string[]]$compilerArguments = @("/DAppVersion=$Version", "/DAppNumericVersion=$numericVersion", "/DPayloadDir=$payload", "/DOutputDir=$output")
if ($TestRollback) { $compilerArguments += '/DTestRollback=1' }
if ($withVoice) { $compilerArguments += '/DWithVoice=1' }
$compilerArguments += "$PSScriptRoot/neptype.iss"
& $iscc @compilerArguments
if ($LASTEXITCODE) { throw "Inno Setup failed: $LASTEXITCODE" }
$installer = Get-Item "$output/NepType-$Version-windows-x64-setup.exe"
$hash = (Get-FileHash $installer.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $($installer.Name)" | Set-Content "$($installer.FullName).sha256" -Encoding ascii
$manifest = [ordered]@{
    version = $Version
    sourceCommit = (git -C $root rev-parse HEAD).Trim()
    filename = $installer.Name
    sha256 = $hash
    bytes = $installer.Length
    architecture = 'x64'
    # The keyboard loads into apps of both kinds: 64-bit and 32-bit (such as 32-bit Word).
    keyboardArchitectures = @('x64', 'x86')
    minimumWindows = '10'
    signing = (Get-AuthenticodeSignature $installer.FullName).Status.ToString()
    dictionaryId = (Get-Content "$root/engine/data/manifest.json" -Raw | ConvertFrom-Json).id
    linguisticApproval = $false
    systemKeyboard = $true
    voiceTyping = [bool]$withVoice
    installationScope = 'machine'
    requiresAdministrator = $true
    payloadDirectory = $payload
    testFixture = [bool]$TestFixture
    updates = if ($updates) { [ordered]@{
        feed = 'https://neptype.com/updates/windows/appcast.xml'
        padVersion = $builtVersion
        winSparkleSha256 = (Get-FileHash "$payload/WinSparkle.dll" -Algorithm SHA256).Hash.ToLowerInvariant()
        publicKey = (Get-Content "$PSScriptRoot/update-public-key.txt" -Raw).Trim()
    } } else { $null }
    rollbackInjection = [bool]$TestRollback
    keyboardPayload = [ordered]@{
        tsfSha256 = (Get-FileHash "$payload/keyboard/NepTypeTsf.dll" -Algorithm SHA256).Hash.ToLowerInvariant()
        engineSha256 = (Get-FileHash "$payload/keyboard/NepTypeEngine.dll" -Algorithm SHA256).Hash.ToLowerInvariant()
        tsf32Sha256 = (Get-FileHash "$payload/keyboard/NepTypeTsf32.dll" -Algorithm SHA256).Hash.ToLowerInvariant()
        engine32Sha256 = (Get-FileHash "$payload/keyboard/NepTypeEngine32.dll" -Algorithm SHA256).Hash.ToLowerInvariant()
        packSha256 = (Get-FileHash "$payload/keyboard/neptype.pack" -Algorithm SHA256).Hash.ToLowerInvariant()
        helperSha256 = (Get-FileHash "$payload/NepTypeKeyboardSetup.exe" -Algorithm SHA256).Hash.ToLowerInvariant()
        versioned = $true
    }
    tested = $false
}
if ($withVoice) {
    $manifest.voicePayload = [ordered]@{}
    foreach ($name in $voiceFiles) {
        $file = Get-Item "$payload/keyboard/$name"
        $manifest.voicePayload[$name] = [ordered]@{ sha256 = (Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant(); bytes = $file.Length }
    }
}
$manifest | ConvertTo-Json -Depth 5 | Set-Content "$output/package.json" -Encoding utf8
