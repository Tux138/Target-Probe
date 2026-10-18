$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PSScriptRoot)
$session=Join-Path $root ('evidence\deletion-fix\test_'+[Guid]::NewGuid().ToString('N'))
$target=[IO.Path]::GetFullPath((Join-Path $session 'results'))
$saved=Join-Path $session 'saved-reports'
New-Item -ItemType Directory -Force -Path $session | Out-Null
$records=@()
foreach($scenario in @('real','no-driver','timeout','isolated')) {
    $program=Join-Path $root 'dist\TargetProbe.exe'
    $arguments=@('--no-pause','--output',$target)
    $expected=0
    if($scenario -eq 'no-driver') { $arguments+=@('--test-no-driver','--no-cufft') }
    if($scenario -eq 'timeout') { $arguments+=@('--test-no-driver','--no-cufft','--test-fault','timeout'); $expected=1 }
    $oldPath=$env:PATH
    try {
        if($scenario -eq 'isolated') {
            $isolated=Join-Path $session 'isolated'
            New-Item -ItemType Directory -Path $isolated | Out-Null
            Copy-Item -LiteralPath $program -Destination (Join-Path $isolated 'TargetProbe.exe')
            $program=Join-Path $isolated 'TargetProbe.exe'
            $arguments+='--no-cufft'
            $env:PATH="$env:SystemRoot\System32;$env:SystemRoot"
        }
        $console=& $program @arguments
        $exit=$LASTEXITCODE
    } finally { $env:PATH=$oldPath }
    $console | Out-File -LiteralPath (Join-Path $session ($scenario+'.console.txt')) -Encoding utf8
    if($exit -ne $expected){throw "$scenario unexpected exit $exit"}
    $run=Get-ChildItem -LiteralPath $target -Directory | Sort-Object Name -Descending | Select-Object -First 1
    $j=Get-Content -LiteralPath (Join-Path $run.FullName 'machine_profile.json') -Raw -Encoding utf8 | ConvertFrom-Json
    if($j.program.version -ne '1.0.2'){throw 'Incorrect executable version'}
    if(-not $j.config.cuda_disk_cache_disabled){throw 'Cache not disabled'}
    if(Test-Path -LiteralPath (Join-Path $run.FullName 'driver_cache')){throw 'Driver cache created in report'}
    if($j.config.worker_current_directory -ne (Split-Path $program -Parent)){throw 'Worker working directory'}
    foreach($w in @($j.workers | Where-Object { $_.kind -eq 'gpu' -and $scenario -in @('real','isolated') })) {
        if(($w.checks | Where-Object id -eq 'kernel.compare').status -ne 'PASS'){throw 'Kernel comparison'}
    }
    if($scenario -eq 'timeout') {
        $w=$j.workers | Where-Object kind -eq 'fault'
        if(($w.checks | Where-Object id -eq 'worker.timeout').status -ne 'FAIL'){throw 'Timeout evidence'}
    }
    # First exercise immediate rename with the completed process, then restore.
    $renamed=$run.FullName+'.rename-check'
    Rename-Item -LiteralPath $run.FullName -NewName ([IO.Path]::GetFileName($renamed))
    Rename-Item -LiteralPath $renamed -NewName $run.Name
    $records += [pscustomobject]@{scenario=$scenario;exit_code=$exit;run_id=$j.run_id;rename='PASS';cache_absent='PASS';gpu_count=$j.cuda_device_count}
}
Copy-Item -LiteralPath $target -Destination $saved -Recurse
foreach($f in Get-ChildItem -LiteralPath $target -File -Recurse) {
    $relative=$f.FullName.Substring($target.Length+1)
    if((Get-FileHash -LiteralPath $f.FullName).Hash -ne (Get-FileHash -LiteralPath (Join-Path $saved $relative)).Hash){throw 'Backup hash mismatch'}
}
# The only recursive deletion target is this test session's own generated results.
if($target -ne [IO.Path]::GetFullPath((Join-Path $session 'results')) -or
    -not $target.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Deletion boundary'}
Remove-Item -LiteralPath $target -Recurse -Force
if(Test-Path -LiteralPath $target){throw 'Results deletion failed'}
$evidence=[ordered]@{version='1.0.2';exe_sha256=(Get-FileHash (Join-Path $root 'dist\TargetProbe.exe')).Hash;scenarios=$records;recursive_results_deletion='PASS';saved_reports=$saved}
$evidence | ConvertTo-Json -Depth 6 | Out-File -LiteralPath (Join-Path $session 'verification.json') -Encoding utf8
$evidence | ConvertTo-Json -Depth 6
