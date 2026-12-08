# Fetches the pinned WinSparkle release used for in-app pad updates.
# WinSparkle is MIT licensed (see THIRD_PARTY_NOTICES.md). The archive must match
# the SHA-256 GitHub publishes for the release asset; nothing else is trusted.
$ErrorActionPreference = 'Stop'
$version = '0.9.4'
$sha256 = '6037df37fc263bd1650a1c4949681a9d40ffe991d01f35892a406cb5d103c976'
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$target = Join-Path $root 'build/winsparkle'
$archive = Join-Path $target "WinSparkle-$version.zip"
New-Item -ItemType Directory $target -Force | Out-Null
if (!(Test-Path $archive) -or (Get-FileHash $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $sha256) {
    Invoke-WebRequest "https://github.com/vslavik/winsparkle/releases/download/v$version/WinSparkle-$version.zip" -OutFile $archive
}
$actual = (Get-FileHash $archive -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actual -ne $sha256) { Remove-Item $archive -Force; throw "WinSparkle $version archive SHA-256 mismatch: $actual" }
$extracted = Join-Path $target 'extracted'
if (Test-Path $extracted) { Remove-Item $extracted -Recurse -Force }
Expand-Archive $archive $extracted
# The pad and installer are x64 only; take exactly the x64 release DLL.
$dll = @(Get-ChildItem $extracted -Recurse -Filter 'WinSparkle.dll' | Where-Object { $_.Directory.Name -eq 'Release' -and $_.Directory.Parent.Name -eq 'x64' })
if ($dll.Count -ne 1) { throw "Expected one x64/Release/WinSparkle.dll in WinSparkle $version, found $($dll.Count)." }
Copy-Item $dll[0].FullName (Join-Path $target 'WinSparkle.dll') -Force
Join-Path $target 'WinSparkle.dll'
