# The helper's loader with a speech engine that is missing or another file, and with copies of both
# libraries in the current folder and on PATH, which must never be used.
param([Parameter(Mandatory)][string]$Tests, [Parameter(Mandatory)][string]$Voice)
$ErrorActionPreference = 'Stop'
$program = (Resolve-Path (Join-Path $Tests 'NepTypeVoiceLibraryTests.exe')).Path
$other = (Resolve-Path (Join-Path $Tests 'voice-other-version/neptype_voice.dll')).Path
$voice = (Resolve-Path $Voice).Path
$work = Join-Path ([IO.Path]::GetTempPath()) "neptype-voice-refused-$PID"
$path = $env:PATH
try {
    $planted = (New-Item -ItemType Directory "$work/planted" -Force).FullName
    Copy-Item $other $planted; Copy-Item "$voice/libcactus.dll" $planted
    foreach ($case in 'missing', 'replaced') {
        $folder = (New-Item -ItemType Directory "$work/$case" -Force).FullName
        Copy-Item "$voice/neptype_voice.dll", "$voice/voice-model.bin" $folder
        if ($case -eq 'replaced') { Copy-Item $other "$folder/libcactus.dll" }
        $env:PATH = "$planted;$path"
        Push-Location $planted
        try { & $program $folder refused } finally { Pop-Location }
        if ($LASTEXITCODE) { throw "A $case speech engine was not refused" }
    }
} finally {
    $env:PATH = $path
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
