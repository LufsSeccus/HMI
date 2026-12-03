# Read-only probe: connects to TIA and lists the HMI screens, items and attributes.
. (Join-Path $PSScriptRoot 'openness_common.ps1')

$tia = Connect-Tia
try {
    $project = $tia.Projects[0]
    Write-Host "Project: $($project.Name)"
    $h = Get-HmiSoftware $project
    $hmi = $h.Software
    Write-Host "HMI device: $($h.Device.Name)  software: $($hmi.Name)"
    Write-Host "Connections:"; foreach ($c in $hmi.Connections) { Write-Host "  $($c.Name)" }
    Write-Host "Tags: $($hmi.Tags.Count)"
    Write-Host "Screens:"
    foreach ($s in $hmi.Screens) {
        Write-Host "  $($s.Name)  $($s.Width)x$($s.Height)  items=$($s.ScreenItems.Count)"
        foreach ($it in $s.ScreenItems) { Write-Host "     - $($it.Name) [$($it.GetType().Name)]" }
    }
    $s0 = $hmi.Screens[0]
    if ($s0) {
        Write-Host "Attributes of screen '$($s0.Name)':"
        foreach ($a in $s0.GetAttributeInfos()) { Write-Host "   $($a.Name)" }
    }
}
finally {
    $tia.Dispose()
}
