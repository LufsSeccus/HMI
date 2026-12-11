# Probe: alarm line / alarm control column API (read-only, test columns are deleted again)
. (Join-Path $PSScriptRoot 'openness_common.ps1')

function Show-Attrs($obj, $label) {
    Write-Host "--- $label [$($obj.GetType().FullName)]"
    try {
        foreach ($a in $obj.GetAttributeInfos()) {
            $v = try { $obj.GetAttribute($a.Name) } catch { '<err>' }
            Write-Host ("   {0} = {1}  ({2})" -f $a.Name, $v, $a.AccessMode)
        }
    } catch { Write-Host "   (no attribute infos)" }
    foreach ($p in $obj.GetType().GetProperties()) {
        if ($p.PropertyType.Name -match 'Composition') { Write-Host "   .coll $($p.Name) : $($p.PropertyType.Name)" }
    }
}
function Show-Create($coll, $label) {
    foreach ($x in ($coll.GetType().GetMethods() | Where-Object Name -eq 'Create')) { Write-Host "   $label.Create($(($x.GetParameters() | ForEach-Object { $_.ParameterType.Name }) -join ', '))" }
}

$tia = Connect-Tia
try {
    $hmi = (Get-HmiSoftware $tia.Projects[0]).Software
    $al = $hmi.Screens.Find('Screen Window').ScreenItems.Find('Alarm line_1')
    Show-Create $al.AlarmLineView.AlarmLineColumns 'AlarmLineColumns'
    $al.AlarmLineView.AlarmLineColumns.GetType().GetMethods() | ForEach-Object { Write-Host "   m: $($_.Name)($(($_.GetParameters() | ForEach-Object { $_.ParameterType.Name }) -join ', '))" } | Select-Object -Unique

    $ac = $hmi.Screens.Find('04_Alarms').ScreenItems.Find('Alarm control_1')
    $av = $ac.AlarmView
    Show-Attrs $av 'AlarmView'
    foreach ($p in $av.GetType().GetProperties()) { if ($p.PropertyType.Name -match 'Composition') { $coll = $p.GetValue($av); Write-Host "   $($p.Name) count=$($coll.Count)"; Show-Create $coll $p.Name } }
    $col = $av.Columns
    if ($col) { $col.GetType().GetMethods() | ForEach-Object { Write-Host "   cm: $($_.Name)($(($_.GetParameters() | ForEach-Object { $_.ParameterType.Name }) -join ', '))" }; if ($col.Count -gt 0) { Show-Attrs $col[0] 'AlarmViewColumn0'; foreach ($k in $col) { Write-Host "   col $($k.Name)" } } }
}
finally { $tia.Dispose() }
