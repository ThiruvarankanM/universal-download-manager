$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
function Assert-ProcessSuccess {
    param([string]$Executable, [string[]]$Options)
    $process = Start-Process -FilePath $Executable -ArgumentList $Options -PassThru
    if (-not $process.WaitForExit(90000)) {
        $process.Kill()
        throw "Timeout running $Executable"
    }
    if ($process.ExitCode -ne 0) { throw "$Executable exited with $($process.ExitCode)" }
}
$compiler = Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"
if (-not (Test-Path $compiler)) { $compiler = (Get-Command ISCC.exe).Source }
python -m PyInstaller --clean --noconfirm --onedir --windowed --noupx --name UDMDesktop --distpath target/windows --workpath target/work --specpath target apps/portable/UDM.pyw
if ($LASTEXITCODE -ne 0) { throw "Desktop build failed" }
Copy-Item apps/portable/UDM.pyw target/BrowserHost.py -Force
python -m PyInstaller --clean --noconfirm --onefile --console --noupx --name UDMBrowser --distpath target/windows/UDMDesktop --workpath target/work --specpath target target/BrowserHost.py
if ($LASTEXITCODE -ne 0) { throw "Browser helper build failed" }
$version = ((& .\target\release\udm.exe --version)[0] -split " ")[-1]
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "Invalid version" }
& $compiler "/DUDMVersion=$version" scripts\windows.iss
if ($LASTEXITCODE -ne 0) { throw "Installer build failed" }
if ($env:GITHUB_ACTIONS -eq "true") {
    $folder = Join-Path $env:RUNNER_TEMP "UDM install test"
    Assert-ProcessSuccess ".\dist\UDM-Windows-x64-Setup.exe" @("/VERYSILENT","/NORESTART",('/DIR="' + $folder + '"'))
    Assert-ProcessSuccess "$folder\UDMDesktop.exe" @("--self-test")
    Assert-ProcessSuccess "$folder\unins000.exe" @("/VERYSILENT","/NORESTART")
    if (Test-Path "$folder\UDMDesktop.exe") { throw "Incomplete uninstall" }
}
