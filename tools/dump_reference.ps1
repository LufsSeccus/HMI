# Opens a reference TIA project in a hidden TIA instance (read-only, never saved)
# and dumps every WinCC Unified screen item: geometry, colours, texts, fonts,
# dynamizations and event scripts.
# Usage: powershell.exe -ExecutionPolicy Bypass -File dump_reference.ps1 <project.ap21> <output.txt>
param([string]$ProjectPath, [string]$OutFile)
. (Join-Path $PSScriptRoot 'openness_common.ps1')

$out = New-Object System.Collections.Generic.List[string]
function W([string]$s) { $out.Add($s) }

function Text-Of($mt) {
    try { return (($mt.Items | ForEach-Object { $_.Text }) -join ' | ') -replace '<[^>]+>', '' } catch { return '' }
}

function Dump-Item($it, [string]$indent) {
    $a = @{}
    foreach ($info in $it.GetAttributeInfos()) {
        try { $a[$info.Name] = $it.GetAttribute($info.Name) } catch {}
    }
    $line = "$indent- $($it.Name) [$($it.GetType().Name)] L=$($a['Left']) T=$($a['Top']) W=$($a['Width']) H=$($a['Height'])"
    foreach ($k in 'BackColor', 'ForeColor', 'BorderColor', 'BorderWidth', 'AlternateBackColor', 'Screen', 'ProcessValue', 'OutputFormat', 'IOFieldType', 'RotationAngle') {
        if ($a.ContainsKey($k) -and $a[$k] -ne $null -and "$($a[$k])" -ne '') {
            $v = $a[$k]
            if ($v -is [System.Drawing.Color]) { $v = '#{0:X2}{1:X2}{2:X2}' -f $v.R, $v.G, $v.B }
            $line += " $k=$v"
        }
    }
    W $line
    foreach ($k in 'Text', 'Caption') {
        if ($a.ContainsKey($k) -and $a[$k] -is [Siemens.Engineering.MultilingualText]) {
            $t = Text-Of $a[$k]; if ($t) { W "$indent    ${k}: $t" }
        }
    }
    if ($a.ContainsKey('Font') -and $a['Font']) {
        $f = $a['Font']; $fs = @()
        foreach ($fi in $f.GetAttributeInfos()) { try { $fs += "$($fi.Name)=$($f.GetAttribute($fi.Name))" } catch {} }
        W "$indent    Font: $($fs -join ', ')"
    }
    try {
        foreach ($d in $it.Dynamizations) {
            $desc = "$indent    Dyn $($d.PropertyName) [$($d.GetType().Name)]"
            try { if ($d.Tag) { $desc += " tag=$($d.Tag)" } } catch {}
            W $desc
            try { if ($d.ScriptCode) { W ("$indent      script: " + ($d.ScriptCode -replace "`r?`n", ' ')) } } catch {}
        }
    } catch {}
    try {
        foreach ($e in $it.EventHandlers) {
            W "$indent    Event $($e.EventType)"
            try { if ($e.Script.ScriptCode) { W ("$indent      script: " + ($e.Script.ScriptCode -replace "`r?`n", ' ')) } } catch {}
        }
    } catch {}
}

Write-Host 'Starting hidden TIA instance (this takes a while)...'
$tia = New-Object Siemens.Engineering.TiaPortal([Siemens.Engineering.TiaPortalMode]::WithoutUserInterface)
try {
    $project = $tia.Projects.Open((New-Object System.IO.FileInfo($ProjectPath)))
    try {
        W "PROJECT $($project.Name)"
        foreach ($dev in $project.Devices) {
            W "DEVICE $($dev.Name) type=$($dev.TypeIdentifier)"
        }
        $scType = [Siemens.Engineering.HW.Features.SoftwareContainer]
        foreach ($dev in $project.Devices) {
            foreach ($di in (Get-AllDeviceItems $dev.DeviceItems)) {
                $sc = Invoke-Generic $di 'GetService' $scType @()
                if (-not $sc -or -not ($sc.Software -is [Siemens.Engineering.HmiUnified.HmiSoftware])) { continue }
                $hmi = $sc.Software
                W ''
                W "=== HMI $($dev.Name) / $($hmi.Name)"
                W "TAGS:"
                foreach ($t in $hmi.Tags) { W "  $($t.Name) conn=$($t.Connection) plc=$($t.PlcTag) type=$($t.DataType)" }
                W "TEXTLISTS:"
                foreach ($tl in $hmi.HmiTextLists) { W "  $($tl.Name)" }
                foreach ($s in $hmi.Screens) {
                    W ''
                    $bc = $s.GetAttribute('BackColor')
                    W ("SCREEN '{0}' {1}x{2} back=#{3:X2}{4:X2}{5:X2} items={6}" -f $s.Name, $s.Width, $s.Height, $bc.R, $bc.G, $bc.B, $s.ScreenItems.Count)
                    foreach ($it in $s.ScreenItems) { Dump-Item $it '  ' }
                }
            }
        }
    }
    finally { $project.Close() }
}
finally {
    $tia.Dispose()
    [System.IO.File]::WriteAllLines($OutFile, $out, (New-Object System.Text.UTF8Encoding($true)))
    Write-Host "Wrote $OutFile ($($out.Count) lines)"
}
