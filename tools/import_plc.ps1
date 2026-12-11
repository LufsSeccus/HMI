# Imports plc/Block_1.scl and plc/HMI_Interface.scl into PLC_1 (replacing the old external
# sources), generates the blocks and compiles the PLC software.
# TIA must be OFFLINE (no online connection to the PLC) for "generate blocks".
# Run with Windows PowerShell 5.1:  powershell.exe -ExecutionPolicy Bypass -File import_plc.ps1
. (Join-Path $PSScriptRoot 'openness_common.ps1')

$plcDir = Join-Path (Split-Path $PSScriptRoot -Parent) 'plc'
$files = @('Block_1.scl', 'HMI_Interface.scl')   # order matters: Block_1 first

function Show-Messages($msgs, $indent) {
    foreach ($m in $msgs) {
        if ($m.State -ne 'Success') { Write-Host "$indent[$($m.State)] $($m.Path) $($m.Description)" }
        Show-Messages $m.Messages "$indent  "
    }
}

$tia = Connect-Tia
try {
    $project = $tia.Projects[0]
    $scType = [Siemens.Engineering.HW.Features.SoftwareContainer]
    $plc = $null
    foreach ($dev in $project.Devices) {
        foreach ($di in (Get-AllDeviceItems $dev.DeviceItems)) {
            $sc = Invoke-Generic $di 'GetService' $scType @()
            if ($sc -and $sc.Software -is [Siemens.Engineering.SW.PlcSoftware]) { $plc = $sc.Software; break }
        }
        if ($plc) { break }
    }
    if (-not $plc) { throw 'No PLC software found.' }
    $sources = $plc.ExternalSourceGroup.ExternalSources

    foreach ($f in $files) {
        $base = [IO.Path]::GetFileNameWithoutExtension($f)
        foreach ($old in @($sources | Where-Object { $_.Name -eq $f -or $_.Name -eq $base })) {
            Write-Host "Deleting old external source $($old.Name)"
            $old.Delete()
        }
        $path = Join-Path $plcDir $f
        Write-Host "Adding $path"
        $src = $sources.CreateFromFile($f, $path)
        Write-Host "Generating blocks from $f ..."
        $src.GenerateBlocksFromSource()
    }

    $comp = Invoke-Generic $plc 'GetService' ([Siemens.Engineering.Compiler.ICompilable]) @()
    Write-Host 'Compiling PLC software...'
    $res = $comp.Compile()
    Write-Host "Result: $($res.State)  errors=$($res.ErrorCount) warnings=$($res.WarningCount)"
    Show-Messages $res.Messages '   '
}
finally { $tia.Dispose() }
