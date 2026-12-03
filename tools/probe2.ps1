# Test build: creates a throwaway screen and tag, prints their attributes, then deletes them.
. (Join-Path $PSScriptRoot 'openness_common.ps1')
$U = 'Siemens.Engineering.HmiUnified.UI'

function Show-Attrs($obj, $label) {
    Write-Host "---- $label [$($obj.GetType().Name)]"
    foreach ($a in $obj.GetAttributeInfos()) {
        $v = $null
        try { $v = $obj.GetAttribute($a.Name) } catch { $v = '<err>' }
        $vt = if ($v -ne $null) { $v.GetType().Name } else { 'null' }
        Write-Host ("   {0,-28} {1,-22} {2}" -f $a.Name, $vt, "$v")
    }
}

$tia = Connect-Tia
try {
    $hmi = (Get-HmiSoftware $tia.Projects[0]).Software
    $scr = $hmi.Screens.Create('zz_probe')
    try {
        $rect = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Shapes.HmiRectangle") @('r1')
        Show-Attrs $rect 'rectangle'
        $txt = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Shapes.HmiText") @('t1')
        Show-Attrs $txt 'text'
        Write-Host "text.Text type: $($txt.Text.GetType().FullName)"
        foreach ($i in $txt.Text.Items) { Write-Host "   lang $($i.Language.Culture.Name): '$($i.Text)'" }
        $btn = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Widgets.HmiButton") @('b1')
        Show-Attrs $btn 'button'
        $sw = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Screens.HmiScreenWindow") @('w1')
        Show-Attrs $sw 'screenwindow'
        $io = Invoke-Generic $scr.ScreenItems 'Create' ([type]"$U.Widgets.HmiIOField") @('io1')
        Show-Attrs $io 'iofield'

        # Try writes
        $rect.SetAttribute('Left', [int]10); $rect.SetAttribute('Top', [int]20)
        $rect.SetAttribute('Width', [uint32]100); $rect.SetAttribute('Height', [uint32]50)
        $rect.SetAttribute('BackColor', [System.Drawing.Color]::FromArgb(255, 31, 58, 95))
        Write-Host "rect after set: $($rect.GetAttribute('Left')),$($rect.GetAttribute('Top')) $($rect.GetAttribute('Width'))x$($rect.GetAttribute('Height')) $($rect.GetAttribute('BackColor'))"

        $txt.Text.Items[0].Text = '<body><p>TEST CHỮ VIỆT</p></body>'
        Write-Host "text after set: '$($txt.Text.Items[0].Text)'"

        $ev = $btn.EventHandlers.Create([Siemens.Engineering.HmiUnified.UI.Enum.HmiButtonEventType]::Tapped)
        $ev.Script.ScriptCode = 'HMIRuntime.UI.SysFct.ChangeScreen("Screen_1", "~/w1");'
        Write-Host "button event script: $($ev.Script.ScriptCode)"
        $chk = $ev.Script.SyntaxCheck(); Write-Host "syntax: $($chk | Out-String)"

        # Tag
        $tag = $hmi.Tags.Create('zz_probe_tag')
        Show-Attrs $tag 'hmitag (new)'
        try {
            $tag.Connection = 'HMI_Connection_1'
            $tag.PlcTag = '"Block_1_DB".state'
            Write-Host "tag after set: conn=$($tag.Connection) plc=$($tag.PlcTag) type=$($tag.DataType) addr=$($tag.Address)"
        } catch { Write-Host "tag set error: $_" }

        $d = Invoke-Generic $io.Dynamizations 'Create' ([type]"$U.Dynamization.TagDynamization") @('ProcessValue')
        $d.Tag = 'zz_probe_tag'
        Write-Host "iofield dyn tag: $($d.Tag)"

        $sd = Invoke-Generic $rect.Dynamizations 'Create' ([type]"$U.Dynamization.Script.ScriptDynamization") @('BackColor')
        $sd.ScriptCode = 'return Tags("zz_probe_tag").Read() > 0 ? 0xFF2E7D32 : 0xFF9E9E9E;'
        $sd.Trigger.Type = [Siemens.Engineering.HmiUnified.UI.Dynamization.Script.TriggerType]::Tags
        Show-Attrs $sd.Trigger 'trigger'
        Write-Host "script dyn syntax: $($sd.SyntaxCheck() | Out-String)"

        $tag.Delete()
    }
    finally {
        $scr.Delete()
        Write-Host 'probe screen deleted'
    }
}
finally { $tia.Dispose() }
