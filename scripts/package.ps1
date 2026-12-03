# Builds two ready-to-run zips in dist\ (called by package.bat):
#   ClassPulse-Lecturer.zip  server + lecturer + student apps, includes the PRIVATE TLS key
#   ClassPulse-Student.zip   student app only, safe to share
# Windows needs nothing installed (a Java runtime is inside). macOS / Linux need Java 17+.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

function Invoke-Tool([string]$exe, [string[]]$toolArgs) {
    & $exe @toolArgs
    if ($LASTEXITCODE -ne 0) { throw "$exe failed" }
}

function Write-Text([string]$path, [string]$text, [string]$newline) {
    $full = Join-Path (Get-Location).Path $path
    [IO.File]::WriteAllText($full, ($text -replace "`r`n", "`n").Replace("`n", $newline), [Text.Encoding]::ASCII)
}

# One .bat (Windows, bundled Java) and one .sh (macOS / Linux, installed Java) per program.
function Write-Launcher([string]$dir, [string]$name, [string]$main, [bool]$gui, [string]$extra) {
    if ($gui) {
        $run = "start `"`" runtime\bin\javaw.exe -cp classpulse.jar $main %*"
    } else {
        $run = "runtime\bin\java.exe -cp classpulse.jar $main $extra %*`npause"
    }
    Write-Text "$dir\$name.bat" "@echo off`ncd /d `"%~dp0`"`n$run`n" "`r`n"
    $sh = @'
#!/usr/bin/env sh
cd "$(dirname "$0")" || exit 1
command -v java >/dev/null || { echo "Install Java 17 or newer first: https://adoptium.net"; exit 1; }
exec java -cp classpulse.jar MAIN "$@"
'@
    Write-Text "$dir\$name.sh" ($sh.Replace('MAIN', "$main $extra".Trim()) + "`n") "`n"
}

if (-not (Test-Path 'certs\server.p12')) { Invoke-Tool 'scripts\gen-keystore.bat' @() }
if (Test-Path 'dist') { Remove-Item 'dist' -Recurse -Force }
New-Item -ItemType Directory 'dist\build\classes' | Out-Null

# 1) Compile into dist\ (not out\, which a running server may be using) and make one jar.
$sources = Get-ChildItem 'members' -Recurse -Filter '*.java' | ForEach-Object { '"' + $_.FullName.Replace('\', '/') + '"' }
[IO.File]::WriteAllLines((Join-Path (Get-Location).Path 'dist\build\sources.txt'), [string[]]$sources)
Invoke-Tool 'javac' @('--release', '17', '-encoding', 'UTF-8', '-d', 'dist/build/classes', '@dist/build/sources.txt')
Invoke-Tool 'jar' @('--create', '--file', 'dist/build/classpulse.jar', '-C', 'dist/build/classes', '.')

# 2) A small Java runtime with only the modules ClassPulse uses.
Invoke-Tool 'jlink' @('--add-modules', 'java.base,java.desktop,jdk.httpserver,jdk.crypto.ec', '--strip-debug',
    '--no-header-files', '--no-man-pages', '--output', 'dist/build/runtime')

# 3) The lecturer's IP changes with every network, so it cannot be fixed in the certificate. The truststore
#    holds only our own certificate, so clients still refuse any other server.
$config = [IO.File]::ReadAllText((Join-Path (Get-Location).Path 'config.properties'))
if ($config -notmatch 'tls\.verifyHostname=true') { throw 'tls.verifyHostname=true not found in config.properties' }
$config = $config.Replace('tls.verifyHostname=true', 'tls.verifyHostname=false')

foreach ($name in 'ClassPulse-Lecturer', 'ClassPulse-Student') {
    $dir = "dist\build\$name"
    New-Item -ItemType Directory "$dir\certs" | Out-Null
    Copy-Item 'dist\build\classpulse.jar' $dir
    Copy-Item 'dist\build\runtime' $dir -Recurse
    Copy-Item 'certs\client-truststore.p12' "$dir\certs"
    Write-Text "$dir\config.properties" $config "`n"
    Write-Launcher $dir 'start-student' 'com.classpulse.client.StudentMain' $true ''
    $readme = "Extract the whole zip first.`nWindows: double-click the .bat file. macOS / Linux: install Java 17+, then run: sh <name>.sh`n`n"
    if ($name -eq 'ClassPulse-Lecturer') {
        Copy-Item 'certs\server.p12' "$dir\certs"
        Copy-Item 'members\member-3-udp-addressing-url\sample-questions.csv' "$dir\questions.csv"
        Write-Launcher $dir 'start-server' 'com.classpulse.server.ServerMain' $false ''
        Write-Launcher $dir 'start-lecturer' 'com.classpulse.client.LecturerMain' $true ''
        Write-Launcher $dir 'start-question-web' 'com.classpulse.tools.QuestionWebServer' $false 'questions.csv'
        $readme += "1. start-server    (allow Java in the firewall when asked)`n2. start-lecturer`n`n" +
            "Do NOT give this package to students: certs/server.p12 is the server's private key.`n" +
            "Students get ClassPulse-Student.zip.`n"
    } else {
        $readme += "Run start-student while on the same Wi-Fi as the lecturer.`n" +
            "If no session appears, type the lecturer's IP in the Host field.`n"
    }
    Write-Text "$dir\README.txt" $readme "`r`n"
    # jar writes '/' in entry names; Compress-Archive in PowerShell 5.1 writes '\', which breaks on macOS.
    Invoke-Tool 'jar' @('--create', '--no-manifest', '--file', "dist/$name.zip", '-C', 'dist/build', $name)
}
Remove-Item 'dist\build' -Recurse -Force
Write-Host 'Ready: dist\ClassPulse-Lecturer.zip and dist\ClassPulse-Student.zip'
