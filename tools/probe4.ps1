# Read-only probe: alarm classes, trend control and alarm control/line API (for build_hmi.ps1)
. (Join-Path $PSScriptRoot 'openness_common.ps1')

function Show-Attrs($obj, $label) {
    Write-Host "--- $label [$($obj.GetType().FullName)]"
    try {
        foreach ($a in $obj.GetAttributeInfos()) {
            $v = try { $obj.GetAttribute($a.Name) } catch { '<err>' }
            Write-Host ("   {0} = {1}  ({2})" -f $a.Name, $v, $a.AccessMode)
        }
    } catch { Write-Host "   (no attribute infos)" }
    foreach ($p in $obj.GetType().GetProperties()) { Write-Host "   .prop $($p.Name) : $($p.PropertyType.Name)" }
}

$tia = Connect-Tia
try {
    $hmi = (Get-HmiSoftware $tia.Projects[0]).Software
    Write-Host "== Alarm classes"
    foreach ($ac in $hmi.AlarmClasses) { Write-Host "   $($ac.Name)" }
    if ($hmi.AlarmClasses.Count -gt 0) { Show-Attrs $hmi.AlarmClasses[0] 'AlarmClass[0]' }
    $m = $hmi.AlarmClasses.GetType().GetMethods() | Where-Object Name -eq 'Create'
    foreach ($x in $m) { Write-Host "   Create($(($x.GetParameters() | ForEach-Object { $_.ParameterType.Name + ' ' + $_.Name }) -join ', '))" }

    $s = $hmi.Screens.Find('03_Trends')
    $tc = $s.ScreenItems.Find('Trend control_1')
    Show-Attrs $tc 'TrendControl'
    $area = $tc.TrendAreas[0]
    Show-Attrs $area 'TrendArea[0]'
    Write-Host "   trends in area: $($area.Trends.Count)"
    foreach ($x in ($area.Trends.GetType().GetMethods() | Where-Object Name -eq 'Create')) { Write-Host "   Trends.Create($(($x.GetParameters() | ForEach-Object { $_.ParameterType.Name }) -join ', '))" }
    foreach ($x in ($tc.TrendAreas.GetType().GetMethods() | Where-Object Name -eq 'Create')) { Write-Host "   TrendAreas.Create($(($x.GetParameters() | ForEach-Object { $_.ParameterType.Name }) -join ', '))" }
    Show-Attrs $area.Trends[0] 'Trend[0]'

    $f = $hmi.Screens.Find('Screen Window')
    $al = $f.ScreenItems.Find('Alarm line_1')
    Show-Attrs $al 'AlarmLine'
    $s4 = $hmi.Screens.Find('04_Alarms')
    $ac2 = $s4.ScreenItems.Find('Alarm control_1')
    Show-Attrs $ac2 'AlarmControl'
}
finally { $tia.Dispose() }
