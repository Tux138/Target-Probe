param([string]$VsRoot = '', [string]$Toolset = '14.44', [string]$StatusRegression = '')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (-not $VsRoot) {
    $VsRoot = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
}
if (-not $VsRoot) { throw '未找到本机 MSVC x64 工具链' }
$devcmd = Join-Path $VsRoot 'Common7\Tools\VsDevCmd.bat'
New-Item -ItemType Directory -Force -Path (Join-Path $root 'build'),(Join-Path $root 'dist'),(Join-Path $root 'evidence'),(Join-Path $root 'build\tmp') | Out-Null
# Scope all environment changes to a child cmd process. Only import its returned
# toolchain environment into this script process for cmake invocation.
$command = 'call "{0}" -no_logo -arch=x64 -host_arch=x64 -vcvars_ver={1} >nul && set' -f $devcmd,$Toolset
$lines = & cmd.exe /d /c $command
if ($LASTEXITCODE -ne 0) { throw 'MSVC 环境初始化失败' }
foreach ($line in $lines) { if ($line -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($matches[1],$matches[2],'Process') } }
$env:TEMP = Join-Path $root 'build\tmp'
$env:TMP = $env:TEMP
& cmake -S $root -B (Join-Path $root 'build\release') -G 'NMake Makefiles' -DCMAKE_BUILD_TYPE=Release
if ($LASTEXITCODE -ne 0) { throw 'CMake 配置失败' }
& cmake --build (Join-Path $root 'build\release')
if ($LASTEXITCODE -ne 0) { throw '构建失败' }
Copy-Item -LiteralPath (Join-Path $root 'build\release\TargetProbe.exe') -Destination (Join-Path $root 'dist\TargetProbe.exe') -Force
& dumpbin /DEPENDENTS (Join-Path $root 'dist\TargetProbe.exe') | Tee-Object -FilePath (Join-Path $root 'evidence\dependents.txt')
if ($LASTEXITCODE -ne 0) { throw '依赖检查失败' }
Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $root 'dist\TargetProbe.exe')

if ($StatusRegression) {
    & cmake --build (Join-Path $root 'build\release') --target TargetProbeStatusTest
    if ($LASTEXITCODE -ne 0) { throw '状态回归测试构建失败' }
    & (Join-Path $root 'build\release\TargetProbeStatusTest.exe') $StatusRegression
    if ($LASTEXITCODE -ne 0) { throw '现场状态回归失败' }
}