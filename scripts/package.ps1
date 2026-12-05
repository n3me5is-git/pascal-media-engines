$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$engine = $env:MEDIA_ENGINE
if ($engine -notin @('audio', 'ocr')) { throw 'Set MEDIA_ENGINE to audio or ocr.' }
$serverName = if ($engine -eq 'audio') { 'audiocpp_server.exe' } else { 'llama-server.exe' }
$bin = (Resolve-Path 'build/bin').Path
$server = Get-Item -LiteralPath (Join-Path $bin $serverName)
$backend = Get-Item -LiteralPath (Join-Path $bin 'ggml-cuda.dll')
$cudaBin = Join-Path $env:CUDA_ROOT 'bin'
$arches = & (Join-Path $cudaBin 'cuobjdump.exe') --list-elf $backend.FullName
if (($arches -join "`n") -notmatch '\bsm_61\b') { throw 'No sm_61 cubin found in ggml-cuda.dll.' }

$bundle = (New-Item -ItemType Directory -Force "bundle-$engine").FullName
$redistributable = (New-Item -ItemType Directory -Force 'bundle-runtime').FullName
$dist = (New-Item -ItemType Directory -Force 'dist').FullName
Copy-Item -Path (Join-Path $bin '*.dll') -Destination $bundle
Copy-Item -LiteralPath $server.FullName, 'source/LICENSE' -Destination $bundle
if ($engine -eq 'audio') {
    Copy-Item -LiteralPath (Join-Path $bin 'audiocpp_cli.exe') -Destination $bundle
    Copy-Item -LiteralPath 'source/model_specs' -Destination $bundle -Recurse
    Copy-Item -LiteralPath 'patches/audio-cpp-v0.9.6-tts-reuse.patch' -Destination $bundle
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$vc = Get-ChildItem (Join-Path $vs 'VC/Redist/MSVC') -Directory |
    Where-Object { $_.Name -match '^\d+(\.\d+){1,3}$' -and (Test-Path (Join-Path $_.FullName 'x64/Microsoft.VC143.CRT')) } |
    Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$vc) { throw 'Visual C++ runtime directory not found.' }
Copy-Item -Path (Join-Path $vc.FullName 'x64/Microsoft.VC143.CRT/*.dll') -Destination $bundle
foreach ($name in 'cudart64_12.dll', 'cublas64_12.dll', 'cublasLt64_12.dll', 'cufft64_11.dll') {
    Copy-Item -LiteralPath (Join-Path $cudaBin $name) -Destination $redistributable
}
foreach ($pattern in 'nvrtc*.dll', 'nvJitLink*.dll') {
    if ($libs = Get-ChildItem -LiteralPath $cudaBin -Filter $pattern) {
        $libs | Copy-Item -Destination $redistributable
    }
}
Get-ChildItem -LiteralPath $env:CUDA_ROOT -File | Where-Object Name -Match '^(EULA|LICENSE)' |
    Copy-Item -Destination $redistributable

$arches | Set-Content -LiteralPath (Join-Path $bundle 'cuda-architectures.txt') -Encoding utf8
[ordered]@{
    engine = $engine
    upstream = $env:UPSTREAM_REVISION
    recipe = $env:GITHUB_SHA
    cuda = '12.4.1'
    arch = '61-real'
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $bundle 'build.json') -Encoding utf8

$originalPath = $env:PATH
try {
    $env:PATH = "$redistributable;$originalPath"
    if ($engine -eq 'ocr') {
        & (Join-Path $bundle $serverName) --version
        $helpText = & (Join-Path $bundle $serverName) --help 2>&1 | Out-String
        foreach ($flag in 'draft-dspark', '--spec-draft-n-max', '--mmproj') {
            if (!$helpText.Contains($flag)) { throw "llama-server help is missing $flag" }
        }
    } else {
        & (Join-Path $bundle $serverName) --help
        foreach ($spec in 'zonos3.json', 'voxcpm2.json') {
            $null = Get-Item -LiteralPath (Join-Path $bundle "model_specs/$spec")
        }
    }
} finally {
    $env:PATH = $originalPath
}

7z a -tzip -mx=5 (Join-Path $dist "$engine-win-x64-cuda124-sm61.zip") "$bundle\*"
if ($engine -eq 'audio') {
    7z a -tzip -mx=5 (Join-Path $dist 'shared-cuda124-win-x64.zip') "$redistributable\*"
}
Get-ChildItem -LiteralPath $dist -Filter '*.zip' | Sort-Object Name | ForEach-Object {
    '{0}  {1}' -f (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $_.Name
} | Set-Content -LiteralPath (Join-Path $dist "$engine-SHA256SUMS.txt") -Encoding utf8
