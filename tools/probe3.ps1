# Probe: attribute names of circle, clock, trend, alarm controls, text box, discrete alarm.
. (Join-Path $PSScriptRoot 'openness_common.ps1')
$U = 'Siemens.Engineering.HmiUnified.UI'

function Show-Attrs($obj, $label) {
    Write-Host "---- $label [$($obj.GetType().Name)]"
    foreach ($a in $obj.GetAttributeInfos()) {
        $v = $null
        try { $v = $obj.GetAttribute($a.Name) } catch { $v = '<err>' }
        $vt = if ($v -ne $null) { $v.GetType().Name } else { 'null' }
        Write-Host ("   {0,-30} {1,-26} {2}" -f $a.Name, $vt, "$v")
    }
}

$tia = Connect-Tia
try {
    $hmi = (Get-HmiSoftware $tia.Projects[0]).Software
    $scr = $hmi.Screens.Create('zz_probe3')
    try {
        $c = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Shapes.HmiCircle") @('c1'); Show-Attrs $c 'circle'
        $k = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Widgets.HmiClock") @('k1'); Show-Attrs $k 'clock'
        $tb = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Widgets.HmiTextBox") @('tb1'); Show-Attrs $tb 'textbox'
        $al = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Controls.HmiAlarmLineControl") @('al1'); Show-Attrs $al 'alarmline'
        $ac = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Controls.HmiAlarmControl") @('ac1'); Show-Attrs $ac 'alarmcontrol'
        $tc = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Controls.HmiTrendControl") @('tc1'); Show-Attrs $tc 'trendcontrol'
        Write-Host "trend areas: $($tc.TrendAreas.Count)"
        $area = if ($tc.TrendAreas.Count -gt 0) { $tc.TrendAreas[0] } else { $tc.TrendAreas.Create('Trend area_1') }
        Show-Attrs $area 'trendarea'
        Write-Host "trends in area: $($area.Trends.Count)"
        $tr = if ($area.Trends.Count -gt 0) { $area.Trends[0] } else { $area.Trends.Create() }
        Show-Attrs $tr 'trend'
        try { $ds = $tr.GetAttribute('DataSourceY'); if ($ds) { Show-Attrs $ds 'trend.DataSourceY' } } catch { Write-Host "no DataSourceY: $_" }
    }
    finally { $scr.Delete(); Write-Host 'probe screen deleted' }

    $da = $hmi.DiscreteAlarms.Create('zz_probe_alarm')
    try { Show-Attrs $da 'discretealarm' } finally { $da.Delete() }
    Write-Host "alarm classes:"; foreach ($ac in $hmi.AlarmClasses) { Write-Host "   $($ac.Name)" }
}
finally { $tia.Dispose() }
