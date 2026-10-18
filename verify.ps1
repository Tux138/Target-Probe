param([string]$Exe = (Join-Path $PSScriptRoot 'dist\TargetProbe.exe'))
$ErrorActionPreference = 'Stop'
$root=$PSScriptRoot
$out=Join-Path $root 'evidence\acceptance'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$records=@()
function Assert-True($Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
function Run-Probe([string]$Name,[string[]]$Extra,[int]$Expected,[string]$Program=$Exe) {
    $base=Join-Path $out $Name
    $text = & $Program --no-pause --output $base @Extra
    $code=$LASTEXITCODE
    $text | Out-File -LiteralPath (Join-Path $out ($Name+'.console.txt')) -Encoding utf8
    Assert-True ($code -eq $Expected) "$Name exit $code (expected $Expected)"
    $dir=Get-ChildItem -LiteralPath $base -Directory | Sort-Object Name -Descending | Select-Object -First 1
    foreach($requiredFile in @('machine_profile.json','REPORT.md','probe.log')) { Assert-True (Test-Path -LiteralPath (Join-Path $dir.FullName $requiredFile)) "Missing $requiredFile" }
    $j=Get-Content -LiteralPath (Join-Path $dir.FullName 'machine_profile.json') -Raw -Encoding utf8 | ConvertFrom-Json
    Assert-True ($j.schema_version -eq '1.0.0') 'Schema version'
    Assert-True ($j.exit_code -eq $Expected) 'JSON exit code'
    Assert-True ($j.system.memory.total_bytes -gt 0) 'Physical RAM'
    Assert-True ($j.system.output_disk.total_bytes -gt 0) 'Output disk'
    Assert-True ($j.system.windows.build -gt 0) 'Windows real version'
    $allowed=@('PASS','FAIL','UNSUPPORTED','NOT_TESTED','UNKNOWN')
    foreach($w in $j.workers) { foreach($c in $w.checks) {
        Assert-True ($allowed -contains $c.status) "Invalid status $($c.status)"
        Assert-True ([bool]$c.id) 'Missing stable ID'
        Assert-True ($null -ne $c.elapsed_ms) 'Missing duration'
    } }
    $md=Get-Content -LiteralPath (Join-Path $dir.FullName 'REPORT.md') -Raw -Encoding utf8
    Assert-True ($md.Contains([char]0x8BBE)) 'Chinese UTF-8 report'
    $script:records += [pscustomobject]@{name=$Name;exit_code=$code;run_id=$j.run_id;path=$dir.FullName;cuda_device_count=$j.cuda_device_count;validation='PASS'}
    return $j
}
$real=Run-Probe 'real' @() 0
Assert-True ($real.cuda_device_count -eq $real.devices.Count) 'Device count mismatch'
foreach($w in ($real.workers | Where-Object kind -eq 'gpu')) {
    Assert-True (($w.checks | Where-Object id -eq 'kernel.compare').status -eq 'PASS') 'Real kernel numerical validation'
    Assert-True (($w.checks | Where-Object id -eq 'loopback.compare').status -eq 'PASS') 'Real loopback'
}
foreach($w in ($real.workers | Where-Object kind -eq 'fft')) {
    if(($w.checks | Where-Object id -eq 'cufft.execute').status -eq 'PASS') {
        Assert-True (($w.checks | Where-Object id -eq 'cufft.compare').status -eq 'PASS') 'Real FFT reference'
    }
}
$sim=Run-Probe 'no_driver_simulation' @('--test-no-driver','--no-cufft') 0
Assert-True ($sim.simulation -eq 'no_driver') 'Simulation provenance'
Assert-True ($sim.cuda_device_count -eq 0) 'Simulation device count'
Assert-True ((($sim.workers | Where-Object kind -eq 'enum').checks | Where-Object id -eq 'driver.load').status -eq 'UNSUPPORTED') 'No driver handling'
foreach($fault in @('timeout','crash')) {
    $j=Run-Probe ('fault_'+$fault) @('--test-no-driver','--no-cufft','--test-fault',$fault) 1
    $worker=$j.workers | Where-Object kind -eq 'fault'
    Assert-True (($worker.checks | Where-Object id -eq 'injection.partial').status -eq 'PASS') 'Partial evidence not preserved'
    $id=if($fault -eq 'timeout'){'worker.timeout'}else{'worker.exit'}
    Assert-True (($worker.checks | Where-Object id -eq $id).status -eq 'FAIL') 'Fault status'
    if($fault -eq 'timeout') { Assert-True ($worker.elapsed_ms -lt 5000) 'Timeout isolation' }
}
$isolated=Join-Path $root 'build\isolated'
New-Item -ItemType Directory -Force -Path $isolated | Out-Null
Copy-Item -LiteralPath $Exe -Destination (Join-Path $isolated 'TargetProbe.exe') -Force
Assert-True ((Get-ChildItem -LiteralPath $isolated -File).Count -eq 1) 'Isolated folder must contain only one EXE'
$savedPath=$env:PATH
try {
    $env:PATH="$env:SystemRoot\System32;$env:SystemRoot"
    $baseline=Run-Probe 'isolated_baseline' @('--no-cufft') 0 (Join-Path $isolated 'TargetProbe.exe')
} finally { $env:PATH=$savedPath }
Assert-True ((($baseline.workers | Where-Object kind -eq 'fft').checks | Where-Object id -eq 'cufft.execute').status -eq 'NOT_TESTED') 'Disabled optional FFT'
$gpu=$baseline.workers | Where-Object kind -eq 'gpu'
foreach($w in $gpu) { Assert-True (($w.checks | Where-Object id -eq 'kernel.compare').status -eq 'PASS') 'Isolated kernel' }
# All observed modules of the baseline must be this executable, Windows/driver
# modules, or optional NVML in the documented NVIDIA directory.
$loaded=@($baseline.workers | ForEach-Object { $_.data.modules_at_end } | Where-Object { $null -ne $_ })
foreach($m in $loaded) {
    $safe=$m.path.StartsWith($env:SystemRoot,[StringComparison]::OrdinalIgnoreCase) -or
        ($m.path -eq (Join-Path $isolated 'TargetProbe.exe')) -or
        $m.path.StartsWith("$env:ProgramW6432\NVIDIA Corporation\NVSMI\",[StringComparison]::OrdinalIgnoreCase)
    Assert-True $safe "Unexpected baseline module $($m.path)"
}
$loaded | Select-Object path,file_version | ConvertTo-Json -Depth 4 | Out-File (Join-Path $out 'isolated-loaded-modules.json') -Encoding utf8
$missing=Run-Probe 'optional_missing' @('--cufft',(Join-Path $root 'evidence\nonexistent-cufft.dll')) 0
Assert-True ((($missing.workers | Where-Object kind -eq 'fft').checks | Where-Object id -eq 'cufft.load').status -eq 'NOT_TESTED') 'Missing optional library'
Assert-True ((@($records.run_id | Select-Object -Unique)).Count -eq $records.Count) 'Run directories not unique'
$ErrorActionPreference='Continue'
$fatal=& $Exe --no-pause --output $Exe 2>&1
$fatalCode=$LASTEXITCODE
$ErrorActionPreference='Stop'
$fatal | Out-File (Join-Path $out 'fatal-output.console.txt') -Encoding utf8
Assert-True ($fatalCode -eq 2) 'Unwritable output must return fatal code 2'
Assert-True ((Get-ChildItem (Join-Path $root 'dist') -File).Count -eq 1) 'dist must contain only EXE'
$records | ConvertTo-Json -Depth 5 | Out-File (Join-Path $out 'verification.json') -Encoding utf8
$records | Format-Table name,exit_code,cuda_device_count,validation,path -AutoSize
Get-FileHash -Algorithm SHA256 -LiteralPath $Exe
