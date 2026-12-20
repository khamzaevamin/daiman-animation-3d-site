# Run inside the project. No registry or persistent PATH changes.
$ErrorActionPreference = 'Stop'
if ($PWD.Path -eq $HOME -or $PWD.Path -eq $PWD.Drive.Root) { throw 'Choose a project folder first.' }
$cpu = switch ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()) {
    'Arm64' { 'arm64' }
    'X64' { 'x64' }
    default { throw 'Only x64 and arm64 are supported.' }
}
foreach ($item in '.daiman','.daiman/tools','.daiman/tools/node24') {
    if ((Test-Path -LiteralPath $item) -and ((Get-Item -Force -LiteralPath $item).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing link at $item"
    }
}
$target = Join-Path $PWD '.daiman/tools/node24'
if (Test-Path -LiteralPath $target) {
    if (!(Test-Path -LiteralPath "$target/npm.cmd")) { throw 'Inspect existing runtime directory.' }
    & "$target/node.exe" --version
    if ($LASTEXITCODE -ne 0) { throw 'Existing runtime is unusable.' }
    return
}
$tmp = Join-Path $PWD ('.daiman/tools/tmp-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
try {
    $base = 'https://nodejs.org/dist'
    Invoke-WebRequest -UseBasicParsing -Uri "$base/latest-v24.x/SHASUMS256.txt" -OutFile "$tmp/sums.txt" -TimeoutSec 60
    $line = Get-Content -LiteralPath "$tmp/sums.txt" | Where-Object { $_ -match "^([a-f0-9]{64})\s+(node-(v24\.\d+\.\d+)-win-$cpu\.zip)$" } | Select-Object -First 1
    if (!$line -or $line -notmatch "^([a-f0-9]{64})\s+(node-(v24\.\d+\.\d+)-win-$cpu\.zip)$") { throw 'Missing release checksum.' }
    $expected,$file,$version = $Matches[1],$Matches[2],$Matches[3]
    Invoke-WebRequest -UseBasicParsing -Uri "$base/$version/$file" -OutFile "$tmp/node.zip" -TimeoutSec 300
    if ((Get-FileHash -LiteralPath "$tmp/node.zip" -Algorithm SHA256).Hash -ne $expected) { throw 'Checksum mismatch.' }
    Expand-Archive -LiteralPath "$tmp/node.zip" -DestinationPath $tmp
    $folder = Join-Path $tmp ([IO.Path]::GetFileNameWithoutExtension($file))
    if ((& "$folder/node.exe" --version) -ne $version -or !(Test-Path -LiteralPath "$folder/npm.cmd")) { throw 'Node verification failed.' }
    Move-Item -LiteralPath $folder -Destination $target
    Write-Output $target
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force
}
