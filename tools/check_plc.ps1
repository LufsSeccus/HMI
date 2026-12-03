# Read-only check: lists the PLC program blocks and compiles the PLC software,
# printing errors and warnings. Does not download or save anything.
. (Join-Path $PSScriptRoot 'openness_common.ps1')

function Get-Blocks($group, $prefix) {
    foreach ($b in $group.Blocks) { "$prefix$($b.Name) [$($b.GetType().Name)]" }
    foreach ($g in $group.Groups) { Get-Blocks $g "$prefix$($g.Name)/" }
}

function Show-Messages($msgs, $indent) {
    foreach ($m in $msgs) {
        if ($m.State -ne 'Success' -or $m.Messages.Count -gt 0) {
            if ($m.State -ne 'Success') { Write-Host "$indent[$($m.State)] $($m.Path) $($m.Description)" }
            Show-Messages $m.Messages "$indent  "
        }
    }
}

$tia = Connect-Tia
try {
    $project = $tia.Projects[0]
    $scType = [Siemens.Engineering.HW.Features.SoftwareContainer]
    foreach ($dev in $project.Devices) {
        foreach ($di in (Get-AllDeviceItems $dev.DeviceItems)) {
            $sc = Invoke-Generic $di 'GetService' $scType @()
            if (-not $sc -or -not ($sc.Software -is [Siemens.Engineering.SW.PlcSoftware])) { continue }
            $plc = $sc.Software
            Write-Host "PLC software: $($plc.Name)"
            Get-Blocks $plc.BlockGroup '   ' | ForEach-Object { Write-Host $_ }
            $comp = Invoke-Generic $plc 'GetService' ([Siemens.Engineering.Compiler.ICompilable]) @()
            Write-Host 'Compiling PLC software...'
            $res = $comp.Compile()
            Write-Host "Result: $($res.State)  errors=$($res.ErrorCount) warnings=$($res.WarningCount)"
            Show-Messages $res.Messages '   '
        }
    }
}
finally { $tia.Dispose() }
