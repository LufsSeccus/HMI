# Builds the WinCC Unified HMI for the Nhom10 sorting station through TIA Openness.
# Layout and style follow the reference project ("project (1).zip"):
#  - Frame "Screen Window" 1280x800 (fixed on every page):
#      header 0-50 (title | mode | user | clock),
#      status bar 50-100 (machine state, step, command answer, counters,
#                         Start / Stop / emergency stop / Reset, PLC link),
#      alarm line 100-136, "Screen window_1" 1120x664 at (0,136),
#      "Bang dieu huong" + 5 nav buttons on the RIGHT (x 1120-1280)
#  - Content screens (1120x664): 01_Overview, 02_Control (manual mode), 03_Trends,
#    04_Alarms, 05_Recipe; nav buttons TONG QUAN / DIEU KHIEN / DO THI / CANH BAO / CONG THUC
#  - Vietnamese alarm classes (Loi / Canh bao / Thong bao) and alarm view columns
#  - Grey panels (#C8CDD7, border #7D7D85 3 px) with grey title bars, Arial
# Phase 2: all PLC data goes through the interface DB "DB_HMI_IF" (HmiToPlc_* / PlcToHmi_* tags);
# every command uses the ReqId/Ack handshake, the HMI and PLC exchange heartbeats.
# Re-running deletes and rebuilds these screens and updates tags/alarms.
# Run with Windows PowerShell 5.1:  powershell.exe -ExecutionPolicy Bypass -File build_hmi.ps1
# This file must stay saved as UTF-8 with BOM (Vietnamese text).

. (Join-Path $PSScriptRoot 'openness_common.ps1')
$U = 'Siemens.Engineering.HmiUnified.UI'
$Enum = 'Siemens.Engineering.HmiUnified.UI.Enum'

$FRAME = 'Screen Window'
$WIN = 'Screen window_1'
# Five content screens and nav buttons
$PAGES = [ordered]@{ Overview = '01_Overview'; Control = '02_Control'; Trends = '03_Trends'; Alarms = '04_Alarms'; Recipe = '05_Recipe'; Info = '06_Info' }

# Group members shown on the info page (name, student ID) - edit here, then re-run the script
$MEMBERS = @(
    @('Thành viên 1', '20xxxxxx'),
    @('Thành viên 2', '20xxxxxx'),
    @('Thành viên 3', '20xxxxxx'),
    @('Thành viên 4', '20xxxxxx'),
    @('Thành viên 5', '20xxxxxx')
)

# ---------------------------------------------------------------- colours (reference style)
$C = @{
    Screen = '#C0C0C0'; HeaderBorder = '#969696'; Panel = '#C8CDD7'; PanelBorder = '#7D7D85'
    TitleBar = '#C0C0C0'; TitleBorder = '#64646A'; Button = '#F2F4FF'; Text = '#000000'; Muted = '#404850'
    White = '#FFFFFF'; Run = '#2E7D32'; Off = '#8C949C'; Fault = '#C62828'; Warn = '#F9A825'
    Short = '#1565C0'; Tall = '#EF6C00'; Reject = '#616161'; Beam = '#E53935'; BeltOff = '#9AA3AB'
    Manual = '#00838F'; ManOn = '#A5D6A7'; Select = '#90CAF9'
}
function JsColor([string]$hex) { return '0xFF' + $hex.TrimStart('#') }

# ---------------------------------------------------------------- helpers
function To-Color([string]$hex) {
    $h = $hex.TrimStart('#')
    return [System.Drawing.Color]::FromArgb(255, [Convert]::ToInt32($h.Substring(0, 2), 16),
        [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
}

function Get-EnumValue([string]$enumName, [string]$value) {
    try { return [Enum]::Parse([type]"$Enum.$enumName", $value) }
    catch { Write-Host "   (warn) enum $enumName.$value not found"; return $null }
}

function Try-Set($obj, [string]$attr, $value) {
    if ($null -eq $value) { return }
    try { $obj.SetAttribute($attr, $value) }
    catch { Write-Host "   (warn) $($obj.GetType().Name).$attr not set: $($_.Exception.InnerException.Message)" }
}

function New-ScreenItem($screen, [string]$type, [string]$name) {
    return Invoke-Generic $screen.ScreenItems 'Create' ([type]"$U.$type") @($name)
}

function Add-Item($screen, [string]$type, [string]$name, [int]$l, [int]$t, [int]$w, [int]$h) {
    $it = New-ScreenItem $screen $type $name
    $it.SetAttribute('Left', [int]$l)
    $it.SetAttribute('Top', [int]$t)
    $it.SetAttribute('Width', [uint32]$w)
    $it.SetAttribute('Height', [uint32]$h)
    return $it
}

function Escape-Xml([string]$s) { return $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;') }

function Set-Text($item, [string]$text, [string]$attr = 'Text') {
    $mt = $item.GetAttribute($attr)
    foreach ($i in $mt.Items) { $i.Text = '<body><p>' + (Escape-Xml $text) + '</p></body>' }
}

function Set-Font($item, [double]$size, [bool]$bold = $false) {
    $f = $item.GetAttribute('Font')
    Try-Set $f 'Name' (Get-EnumValue 'HmiFontName' 'Arial')
    $ok = $false
    foreach ($t in @([single], [double], [uint32], [uint16], [int])) {
        try { $f.SetAttribute('Size', ($size -as $t)); $ok = $true; break } catch {}
    }
    if (-not $ok) { Write-Host "   (warn) font size not set on $($item.Name)" }
    $w = if ($bold) { 'Bold' } else { 'Normal' }
    Try-Set $f 'Weight' (Get-EnumValue 'HmiFontWeight' $w)
}

function Set-Align($item, [string]$h) { Try-Set $item 'HorizontalTextAlignment' (Get-EnumValue 'HmiHorizontalAlignment' $h) }

function Add-Rect($screen, $name, $l, $t, $w, $h, $fill, $border = $null, $bw = 1) {
    $r = Add-Item $screen 'Shapes.HmiRectangle' $name $l $t $w $h
    $r.SetAttribute('BackColor', (To-Color $fill))
    $b = if ($border) { $border } else { $fill }
    $r.SetAttribute('BorderColor', (To-Color $b))
    Try-Set $r 'BorderWidth' ([byte]$bw)
    return $r
}

function Add-Label($screen, $name, $l, $t, $w, $h, $text, $size = 20, $bold = $false, $color = $C.Text, $align = 'Left') {
    $x = Add-Item $screen 'Shapes.HmiText' $name $l $t $w $h
    Set-Text $x $text
    Set-Font $x $size $bold
    $x.SetAttribute('ForeColor', (To-Color $color))
    Set-Align $x $align
    return $x
}

# Multi-line note (text box, wraps)
function Add-Note($screen, $name, $l, $t, $w, $h, $text, $size = 14, $color = $C.Muted) {
    $x = Add-Item $screen 'Widgets.HmiTextBox' $name $l $t $w $h
    Set-Text $x $text
    Set-Font $x $size
    $x.SetAttribute('ForeColor', (To-Color $color))
    Try-Set $x 'BackColor' ([System.Drawing.Color]::FromArgb(0, 255, 255, 255))
    Try-Set $x 'BorderWidth' ([byte]0)
    Try-Set $x 'TextWrapping' (Get-EnumValue 'HmiTextWrapping' 'WordWrap')
    Set-Align $x 'Left'
    Try-Set $x 'VerticalTextAlignment' (Get-EnumValue 'HmiVerticalAlignment' 'Top')
    return $x
}

# Reference-style panel: rectangle + grey title bar text box
function Add-Panel($screen, $name, $l, $t, $w, $h, $title, $titleH = 60) {
    [void](Add-Rect $screen "Pnl_$name" $l $t $w $h $C.Panel $C.PanelBorder 3)
    $tb = Add-Item $screen 'Widgets.HmiTextBox' "Title_$name" $l $t $w $titleH
    Set-Text $tb ('   ' + $title)
    Set-Font $tb 23
    $tb.SetAttribute('BackColor', (To-Color $C.TitleBar))
    $tb.SetAttribute('BorderColor', (To-Color $C.TitleBorder))
    Try-Set $tb 'BorderWidth' ([byte]3)
    Set-Align $tb 'Left'
}

function Add-Button($screen, $name, $l, $t, $w, $h, $text, $script = $null, $enabled = $true, $size = 23) {
    $b = Add-Item $screen 'Widgets.HmiButton' $name $l $t $w $h
    Set-Text $b $text
    Set-Font $b $size
    $b.SetAttribute('BackColor', (To-Color $C.Button))
    if ($script) {
        $ev = $b.EventHandlers.Create((Get-EnumValue 'HmiButtonEventType' 'Tapped'))
        $ev.Script.ScriptCode = $script
    }
    if (-not $enabled) { $b.SetAttribute('Enabled', $false) }
    return $b
}

function Add-Output($screen, $name, $l, $t, $w, $h, $tag, $size = 20) {
    $io = Add-Item $screen 'Widgets.HmiIOField' $name $l $t $w $h
    Try-Set $io 'IOFieldType' (Get-EnumValue 'HmiIOFieldType' 'Output')
    Set-Font $io $size $true
    Set-Align $io 'Right'
    Add-TagDyn $io 'ProcessValue' $tag
    return $io
}

function Add-TagDyn($item, [string]$prop, [string]$tag) {
    $d = Invoke-Generic $item.Dynamizations 'Create' ([type]"$U.Dynamization.TagDynamization") @($prop)
    $d.Tag = $tag
}

function Add-ScriptDyn($item, [string]$prop, [string]$code, [string[]]$tags, [string]$cycle = 'T500ms') {
    $d = Invoke-Generic $item.Dynamizations 'Create' ([type]"$U.Dynamization.Script.ScriptDynamization") @($prop)
    $d.ScriptCode = $code
    $trig = $d.Trigger
    $set = $false
    if ($tags -and $tags.Count -gt 0) {
        try {
            $trig.Type = [Siemens.Engineering.HmiUnified.UI.Dynamization.Script.TriggerType]::Tags
            $list = $trig.Tags
            $list.Clear()
            foreach ($t in $tags) { $list.Add($t) }
            $trig.Tags = $list
            $set = $true
        } catch { Write-Host "   (warn) tag trigger failed on $($item.Name).$prop, using cycle" }
    }
    if (-not $set) { $trig.Type = [Enum]::Parse([Siemens.Engineering.HmiUnified.UI.Dynamization.Script.TriggerType], $cycle) }
    $chk = $d.SyntaxCheck()
    if ($chk.Errors -and $chk.Errors.Count -gt 0) { Write-Host "   (ERROR) script on $($item.Name).$prop : $($chk.Errors | Out-String)" }
}

# Circle lamp with label; colours driven by a Bool tag
function Add-Lamp($screen, $name, $l, $t, $tag, $label, $onHex = $C.Run, $offHex = $C.Off, $labelWidth = 130, $size = 16) {
    $circ = New-ScreenItem $screen 'Shapes.HmiCircle' "Lamp_$name"
    $circ.SetAttribute('CenterX', [int]($l + 12))
    $circ.SetAttribute('CenterY', [int]($t + 12))
    $circ.SetAttribute('Radius', [uint32]12)
    $circ.SetAttribute('BackColor', (To-Color $offHex))
    $circ.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
    Add-ScriptDyn $circ 'BackColor' "return Tags(`"$tag`").Read() ? $(JsColor $onHex) : $(JsColor $offHex);" @($tag)
    [void](Add-Label $screen "LampTxt_$name" ($l + 32) ($t - 6) $labelWidth 36 $label $size)
}

# Conveyor: rectangle that turns green when its output is on
function Add-Belt($screen, $name, $l, $t, $w, $h, $tag) {
    $r = Add-Rect $screen "Belt_$name" $l $t $w $h $C.BeltOff $C.PanelBorder 2
    Add-ScriptDyn $r 'BackColor' "return Tags(`"$tag`").Read() ? $(JsColor $C.Run) : $(JsColor $C.BeltOff);" @($tag)
}

function New-ContentScreen($hmi, [string]$name) {
    $old = $hmi.Screens.Find($name)
    if ($old) { $old.Delete() }
    $s = $hmi.Screens.Create($name)
    $s.SetAttribute('Width', [uint32]1120)
    $s.SetAttribute('Height', [uint32]664)
    $s.SetAttribute('BackColor', (To-Color $C.Screen))
    return $s
}

# ---------------------------------------------------------------- tags
# Direct I/O (read-only monitoring)
$IoTags = [ordered]@{
    'Height_Sensor' = 'Height_Sensor'; 'Back_Limit' = 'Back_Limit'; 'Limit_90' = 'Limit_90'; 'Limit_0' = 'Limit_0'
    'Roll_Minus' = 'Roll_Minus'; 'Roll_Plus' = 'Roll_Plus'; 'Turn' = 'Turn'
    'Conv0' = 'Conv0'; 'Conv1' = 'Conv1'; 'Conv2' = 'Conv2'; 'Conv3' = 'Conv3'; 'Conv6m' = 'Conv6m'
}
# Interface DB "DB_HMI_IF". HMI tag name = <Direction>_<Member>
$HmiToPlc = @('Hb_Hmi', 'Cmd_ReqId', 'Cmd_Code', 'Cmd_EStop', 'Par_Mode', 'Par_TargetTall', 'Par_TargetShort',
    'Par_PalletHeight', 'Par_ShortMax', 'Par_TallMax', 'Par_ExitTall', 'Par_ExitShort', 'Par_ExitReject',
    'Par_RecipeNo', 'Par_RecipeName',
    'Man_Conv6m', 'Man_Conv0', 'Man_Conv1', 'Man_Conv2', 'Man_Conv3', 'Man_Turn', 'Man_RollPlus', 'Man_RollMinus')
$PlcToHmi = @('Hb_Plc', 'Sts_HmiLinkOk', 'Ack_ReqId', 'Ack_Code', 'Ack_Result', 'Sts_MachineState', 'Sts_Mode',
    'Sts_EStop', 'Sts_ManualActive', 'Sts_Step', 'Sts_FaultActive', 'Sts_FaultCode', 'Sts_BatchDone',
    'Sts_HeightRaw', 'Sts_HeightPeak', 'Sts_BoxHeight', 'Sts_BoxClass', 'Sts_BoxExit', 'Sts_RecipeNo', 'Sts_RecipeName',
    'Act_TargetTall', 'Act_TargetShort', 'Act_PalletHeight', 'Act_ShortMax', 'Act_TallMax',
    'Act_ExitTall', 'Act_ExitShort', 'Act_ExitReject',
    'Cnt_Tall', 'Cnt_Short', 'Cnt_Reject', 'Cnt_Total', 'Cnt_Fault',
    'Alm_101_BackLimit', 'Alm_102_Limit90', 'Alm_103_Limit0', 'Alm_104_Measure', 'Alm_105_EStop',
    'Alm_107_HmiLink', 'Alm_BatchDone')
# Stored recipes "DB_Recipe".Slot[1..5] (read-only for the HMI): tag Rcp_<n>_<field>
$RECIPES = 5
$RcpFields = @('Used', 'RcpName', 'PalletHeight', 'ShortMax', 'TallMax', 'TargetTall', 'TargetShort',
    'ExitTall', 'ExitShort', 'ExitReject')
# HMI-internal tags for the PLC watchdog and the command timeout
$InternalTags = @('HMI_PlcHbLast', 'HMI_PlcHbAge', 'HMI_PendAge')
# Tags from earlier builds that are no longer used
$ObsoleteTags = @('B1_state', 'B1_height', 'B1_box_height', 'B1_box_class', 'B1_fault', 'B1_fault_state',
    'B1_PALLET_HEIGHT', 'B1_SHORT_MAX', 'B1_TALL_MAX', 'B1_TALL_ROLL_PLUS', 'target_tallBox', 'target_shortBox')
$ManTags = @('HmiToPlc_Man_Conv6m', 'HmiToPlc_Man_Conv0', 'HmiToPlc_Man_Conv1', 'HmiToPlc_Man_Conv2',
    'HmiToPlc_Man_Conv3', 'HmiToPlc_Man_Turn', 'HmiToPlc_Man_RollPlus', 'HmiToPlc_Man_RollMinus')

function Set-PlcTag($hmi, [string]$name, [string]$plcTag) {
    $t = $hmi.Tags.Find($name)
    if (-not $t) { $t = $hmi.Tags.Create($name) }
    try { $t.Connection = 'HMI_Connection_1'; $t.PlcTag = $plcTag }
    catch { Write-Host "   (ERROR) tag $name -> $plcTag : $($_.Exception.InnerException.Message)" }
}

function Build-Tags($hmi) {
    Write-Host 'Tags...'
    foreach ($n in $ObsoleteTags) { $t = $hmi.Tags.Find($n); if ($t) { $t.Delete() } }
    foreach ($k in $IoTags.Keys) { Set-PlcTag $hmi $k $IoTags[$k] }
    foreach ($m in $HmiToPlc) { Set-PlcTag $hmi "HmiToPlc_$m" "`"DB_HMI_IF`".HmiToPlc.$m" }
    foreach ($m in $PlcToHmi) { Set-PlcTag $hmi "PlcToHmi_$m" "`"DB_HMI_IF`".PlcToHmi.$m" }
    for ($n = 1; $n -le $RECIPES; $n++) {
        foreach ($f in $RcpFields) { Set-PlcTag $hmi "Rcp_${n}_$f" "`"DB_Recipe`".Slot[$n].$f" }
    }
    foreach ($k in $InternalTags) {
        if (-not $hmi.Tags.Find($k)) { $t = $hmi.Tags.Create($k); Try-Set $t 'DataType' 'Int' }
    }
    $bad = @()
    foreach ($t in $hmi.Tags) { if ($t.Connection -eq 'HMI_Connection_1' -and -not $t.DataType) { $bad += $t.Name } }
    Write-Host "   $($hmi.Tags.Count) tags$(if ($bad) { '; unresolved: ' + ($bad -join ', ') })"
}

# ---------------------------------------------------------------- alarm classes + alarms
# Vietnamese alarm classes, copied from the system classes (state machine, priority, colours)
$AlarmClassMap = [ordered]@{ 'Lỗi' = 'Alarm'; 'Cảnh báo' = 'Warning'; 'Thông báo' = 'Notification' }

function Find-AlarmClass($hmi, [string]$name) {
    foreach ($ac in $hmi.AlarmClasses) { if ($ac.Name -eq $name) { return $ac } }
    return $null
}

function Copy-Part($src, $dst) {
    foreach ($a in $src.GetAttributeInfos()) {
        if ("$($a.AccessMode)" -match 'Write') { try { $dst.SetAttribute($a.Name, $src.GetAttribute($a.Name)) } catch {} }
    }
}

function Build-AlarmClasses($hmi) {
    Write-Host 'Alarm classes...'
    foreach ($k in $AlarmClassMap.Keys) {
        $src = Find-AlarmClass $hmi $AlarmClassMap[$k]
        $cls = Find-AlarmClass $hmi $k
        if (-not $cls) { $cls = $hmi.AlarmClasses.Create($k) }
        if (-not $src) { continue }
        foreach ($a in 'StateMachine', 'Priority', 'Log') { try { $cls.SetAttribute($a, $src.GetAttribute($a)) } catch {} }
        foreach ($p in 'RaisedState', 'AcknowledgedState', 'ClearedState', 'AcknowledgedClearedState') {
            try { Copy-Part $src.GetAttribute($p) $cls.GetAttribute($p) } catch {}
        }
    }
}

function Build-Alarms($hmi) {
    Write-Host 'Alarms...'
    $old = $hmi.DiscreteAlarms.Find('Loi_tram'); if ($old) { $old.Delete() }
    $defs = @(
        @('ALM_101', 'PlcToHmi_Alm_101_BackLimit', 'Lỗi', '101 · Thùng không tới cảm biến cuối bàn xoay'),
        @('ALM_102', 'PlcToHmi_Alm_102_Limit90', 'Lỗi', '102 · Bàn xoay không tới vị trí 90°'),
        @('ALM_103', 'PlcToHmi_Alm_103_Limit0', 'Lỗi', '103 · Bàn xoay không về vị trí 0°'),
        @('ALM_104', 'PlcToHmi_Alm_104_Measure', 'Lỗi', '104 · Vật kẹt tại cảm biến chiều cao'),
        @('ALM_105', 'PlcToHmi_Alm_105_EStop', 'Lỗi', '105 · Dừng khẩn cấp – đã nhấn nút DỪNG KHẨN'),
        @('ALM_107', 'PlcToHmi_Alm_107_HmiLink', 'Cảnh báo', '107 · PLC không nhận được nhịp tim HMI'),
        @('ALM_BATCH', 'PlcToHmi_Alm_BatchDone', 'Thông báo', 'Hoàn tất mẻ – đã đạt mục tiêu')
    )
    foreach ($d in $defs) {
        $a = $hmi.DiscreteAlarms.Find($d[0])
        if (-not $a) { $a = $hmi.DiscreteAlarms.Create($d[0]) }
        Try-Set $a 'RaisedStateTag' $d[1]
        Try-Set $a 'RaisedStateTagBitNumber' ([uint32]0)
        Try-Set $a 'AlarmClass' $d[2]
        Try-Set $a 'Origin' 'Trạm phân loại'
        try { foreach ($i in $a.EventText.Items) { $i.Text = '<body><p>' + (Escape-Xml $d[3]) + '</p></body>' } }
        catch { Write-Host "   (warn) alarm text not set on $($d[0])" }
    }
}

# ---------------------------------------------------------------- JS snippets
$JsCanSend = 'Tags("PlcToHmi_Ack_ReqId").Read() === Tags("HmiToPlc_Cmd_ReqId").Read() && Tags("HMI_PlcHbAge").Read() < 3'
$CanSendTags = @('PlcToHmi_Ack_ReqId', 'HmiToPlc_Cmd_ReqId', 'HMI_PlcHbAge', 'PlcToHmi_Sts_MachineState', 'PlcToHmi_Sts_Mode', 'PlcToHmi_Sts_EStop')

# Command send: only when nothing is pending; parameters/code first, request number LAST
function Js-Send([int]$code, [string]$pre = '') {
    return @"
if (Tags("PlcToHmi_Ack_ReqId").Read() !== Tags("HmiToPlc_Cmd_ReqId").Read()) return;
if (Tags("HMI_PlcHbAge").Read() >= 3) return;
$pre
Tags("HmiToPlc_Cmd_Code").Write($code);
var id = Tags("HmiToPlc_Cmd_ReqId").Read();
Tags("HmiToPlc_Cmd_ReqId").Write(id >= 2147483646 ? 1 : id + 1);
"@
}

$JsFeedback = @'
if (Tags("HMI_PlcHbAge").Read() >= 3) return "107 · Mất kết nối PLC – không gửi được lệnh";
var pending = Tags("PlcToHmi_Ack_ReqId").Read() !== Tags("HmiToPlc_Cmd_ReqId").Read();
if (pending) return Tags("HMI_PendAge").Read() >= 3 ? "108 · PLC chưa phản hồi lệnh" : "Đang chờ PLC phản hồi…";
if (Tags("PlcToHmi_Ack_ReqId").Read() === 0) return "Chưa gửi lệnh";
var names = ["", "Khởi động", "Dừng chu kỳ", "Đặt lại", "Chọn chế độ", "Gửi mục tiêu", "Xóa bộ đếm", "Áp dụng công thức", "Lưu công thức", "Tải công thức"];
var c = Tags("PlcToHmi_Ack_Code").Read();
var n = (c >= 1 && c <= 9) ? names[c] : "Lệnh " + c;
switch (Tags("PlcToHmi_Ack_Result").Read()) {
  case 1: return n + ": PLC đã nhận";
  case 2: return n + ": bị từ chối (sai trạng thái máy)";
  case 3: return n + ": bị từ chối (giá trị không hợp lệ)";
  case 4: return n + ": lệnh không hợp lệ";
  default: return "";
}
'@
$FeedbackTags = @('HMI_PlcHbAge', 'HMI_PendAge', 'PlcToHmi_Ack_ReqId', 'HmiToPlc_Cmd_ReqId', 'PlcToHmi_Ack_Code', 'PlcToHmi_Ack_Result')
$JsFeedbackColor = "var r = Tags(`"PlcToHmi_Ack_Result`").Read(); if (Tags(`"HMI_PlcHbAge`").Read() >= 3 || Tags(`"HMI_PendAge`").Read() >= 3) return $(JsColor $C.Fault); return (r === 2 || r === 3 || r === 4) ? $(JsColor $C.Fault) : $(JsColor $C.Text);"

$MachineTags = @('PlcToHmi_Sts_MachineState', 'PlcToHmi_Sts_FaultCode', 'PlcToHmi_Sts_Mode')
$JsMachineText = @'
var md = Tags("PlcToHmi_Sts_Mode").Read();
switch (Tags("PlcToHmi_Sts_MachineState").Read()) {
  case 0: return md === 1 ? "THỦ CÔNG" : "DỪNG";
  case 1: return "ĐANG CHẠY";
  case 2: return "DỪNG SAU VẬT NÀY";
  case 3: return "HOÀN TẤT MẺ";
  case 4: return "LỖI " + Tags("PlcToHmi_Sts_FaultCode").Read();
  case 5: return "DỪNG KHẨN CẤP";
  default: return "?";
}
'@
$JsMachineColor = "var md = Tags(`"PlcToHmi_Sts_Mode`").Read(); switch (Tags(`"PlcToHmi_Sts_MachineState`").Read()) { case 0: return md === 1 ? $(JsColor $C.Manual) : $(JsColor $C.Off); case 1: return $(JsColor $C.Run); case 2: return $(JsColor $C.Warn); case 3: return $(JsColor $C.Short); case 4: return $(JsColor $C.Fault); case 5: return $(JsColor $C.Fault); default: return $(JsColor $C.Off); }"
$JsStepText = @'
var s = Tags("PlcToHmi_Sts_Step").Read();
var t = {0: "Chờ vật", 1: "Đang đo chiều cao", 2: "Đưa lên bàn xoay", 4: "Xuất thẳng", 5: "Xoay 90°", 6: "Xuất cửa bên", 7: "Trả bàn về 0°", 99: "Dừng do lỗi"};
return "Bước " + s + ": " + (t[s] !== undefined ? t[s] : "?");
'@
$ClassTags = @('PlcToHmi_Sts_BoxClass', 'PlcToHmi_Sts_BoxExit')
$JsClassText = @'
var c = Tags("PlcToHmi_Sts_BoxClass").Read(), e = Tags("PlcToHmi_Sts_BoxExit").Read();
var n = c === 1 ? "Thùng thấp" : (c === 2 ? "Thùng cao" : "Loại");
var x = e === 1 ? "cửa trên" : (e === 2 ? "cửa dưới" : "đi thẳng");
return n + " → " + x;
'@
$JsClassColor = "var c = Tags(`"PlcToHmi_Sts_BoxClass`").Read(); return c === 1 ? $(JsColor $C.Short) : (c === 2 ? $(JsColor $C.Tall) : $(JsColor $C.Reject));"
$FaultTags = @('PlcToHmi_Sts_FaultActive', 'PlcToHmi_Sts_FaultCode', 'PlcToHmi_Sts_MachineState', 'PlcToHmi_Sts_EStop')
$JsFaultText = @'
if (Tags("PlcToHmi_Sts_MachineState").Read() === 5)
  return Tags("PlcToHmi_Sts_EStop").Read() ? "105 · Dừng khẩn cấp đang tác động" : "105 · Đã nhả dừng khẩn – bấm Đặt lại";
if (!Tags("PlcToHmi_Sts_FaultActive").Read()) return "Không có lỗi";
switch (Tags("PlcToHmi_Sts_FaultCode").Read()) {
  case 101: return "101 · Thùng không tới cảm biến cuối bàn xoay";
  case 102: return "102 · Bàn xoay không tới vị trí 90°";
  case 103: return "103 · Bàn xoay không về vị trí 0°";
  case 104: return "104 · Vật kẹt tại cảm biến chiều cao";
  default: return "Lỗi " + Tags("PlcToHmi_Sts_FaultCode").Read();
}
'@
$JsFaultHelp = @'
if (Tags("PlcToHmi_Sts_MachineState").Read() === 5)
  return "Kiểm tra an toàn, nhả nút DỪNG KHẨN rồi bấm Đặt lại. Lấy vật kẹt ra bằng chế độ Thủ công.";
if (!Tags("PlcToHmi_Sts_FaultActive").Read()) return "Trạm hoạt động bình thường.";
switch (Tags("PlcToHmi_Sts_FaultCode").Read()) {
  case 101: return "Kiểm tra chiều quay con lăn bàn xoay và cảm biến cuối bàn xoay %I0.0.";
  case 102: return "So sánh lệnh xoay %Q0.2 với cảm biến 90° %I0.1, kiểm tra gán tín hiệu trong Factory I/O.";
  case 103: return "Kiểm tra cảm biến 0° %I0.2 và vị trí bàn xoay.";
  case 104: return "Kiểm tra vật trong vùng mảng quang, băng tải 6m và băng tải 2m cấp.";
  default: return "Xem bảng theo dõi: DB_HMI_IF, Block_1_DB.";
}
'@
$JsFaultColor = "return (Tags(`"PlcToHmi_Sts_FaultActive`").Read() || Tags(`"PlcToHmi_Sts_MachineState`").Read() === 5) ? $(JsColor $C.Fault) : $(JsColor $C.Run);"
$JsLinkText = @'
if (Tags("HMI_PlcHbAge").Read() >= 3) return "Kết nối PLC: MẤT (107)";
return Tags("PlcToHmi_Sts_HmiLinkOk").Read() ? "Kết nối HMI ↔ PLC: tốt" : "PLC chưa thấy nhịp tim HMI (107)";
'@
$JsLinkColor = "return (Tags(`"HMI_PlcHbAge`").Read() < 3 && Tags(`"PlcToHmi_Sts_HmiLinkOk`").Read()) ? $(JsColor $C.Run) : $(JsColor $C.Fault);"

# Exit names (0 straight, 1 top, 2 bottom)
function JsExitName([string]$tag) {
    return "var e = Tags(`"$tag`").Read(); return e === 1 ? `"Cửa trên`" : (e === 2 ? `"Cửa dưới`" : `"Thẳng`");"
}
$ExitActTags = @('PlcToHmi_Act_ExitTall', 'PlcToHmi_Act_ExitShort', 'PlcToHmi_Act_ExitReject')
# Diagram label of one exit: which classes go there (from the recipe in use)
function JsExitLabel([int]$e, [string]$prefix) {
    return @"
var a = [];
if (Tags("PlcToHmi_Act_ExitTall").Read() === $e) a.push("CAO");
if (Tags("PlcToHmi_Act_ExitShort").Read() === $e) a.push("THẤP");
if (Tags("PlcToHmi_Act_ExitReject").Read() === $e) a.push("LOẠI");
return "$prefix – " + (a.length ? a.join(", ") : "(không dùng)");
"@
}

# HMI heartbeat (+1/s to the PLC) and watchdogs, started when the frame is loaded
$JsHeartbeat = @'
// The HMI counter lives in the script (a Read() of a tag nobody displays can return a stale cache value)
var hbCount = 0;
HMIRuntime.Timers.SetInterval(function () {
  hbCount = (hbCount + 1) % 32000;
  Tags("HmiToPlc_Hb_Hmi").Write(hbCount);
  var p = Tags("PlcToHmi_Hb_Plc").Read();
  if (p !== Tags("HMI_PlcHbLast").Read()) {
    Tags("HMI_PlcHbLast").Write(p);
    Tags("HMI_PlcHbAge").Write(0);
  } else {
    Tags("HMI_PlcHbAge").Write(Math.min(Tags("HMI_PlcHbAge").Read() + 1, 99));
  }
  var pending = Tags("PlcToHmi_Ack_ReqId").Read() !== Tags("HmiToPlc_Cmd_ReqId").Read();
  Tags("HMI_PendAge").Write(pending ? Math.min(Tags("HMI_PendAge").Read() + 1, 99) : 0);
}, 1000);
'@

# Command button: enabled only when nothing is pending, the PLC link is alive and $cond holds
# (variables in $cond: ms = machine state, md = mode, es = emergency stop pressed)
function Add-CmdButton($screen, $name, $l, $t, $w, $h, $text, [int]$code, [string]$cond, [string]$pre = '', $size = 21) {
    $b = Add-Button $screen $name $l $t $w $h $text (Js-Send $code $pre) $true $size
    Add-ScriptDyn $b 'Enabled' "var ms = Tags(`"PlcToHmi_Sts_MachineState`").Read(); var md = Tags(`"PlcToHmi_Sts_Mode`").Read(); var es = Tags(`"PlcToHmi_Sts_EStop`").Read(); return ($JsCanSend) && ($cond);" $CanSendTags
    return $b
}

function Add-Feedback($screen, $name, $l, $t, $w, $h, $size = 15) {
    $f = Add-Label $screen $name $l $t $w $h '' $size
    Add-ScriptDyn $f 'Text' $JsFeedback $FeedbackTags
    Add-ScriptDyn $f 'ForeColor' $JsFeedbackColor @('PlcToHmi_Ack_Result', 'HMI_PlcHbAge', 'HMI_PendAge')
}

# Input field; by default editable only while the machine is stopped / complete
function Add-Input($screen, $name, $l, $t, $w, $h, $tag, $size = 18, [bool]$always = $false) {
    $io = Add-Item $screen 'Widgets.HmiIOField' $name $l $t $w $h
    Try-Set $io 'IOFieldType' (Get-EnumValue 'HmiIOFieldType' 'InputOutput')
    Set-Font $io $size
    Set-Align $io 'Right'
    Add-TagDyn $io 'ProcessValue' $tag
    if (-not $always) {
        Add-ScriptDyn $io 'Enabled' 'var ms = Tags("PlcToHmi_Sts_MachineState").Read(); return ms === 0 || ms === 3;' @('PlcToHmi_Sts_MachineState')
    }
    return $io
}

$CondStopped = '(ms === 0 || ms === 3)'
$CondReset = '(ms === 4 || ms === 3 || (ms === 5 && !es))'
$JsClearManual = ($ManTags | ForEach-Object { "Tags(`"$_`").Write(false);" }) -join ' '

# Circle whose colour follows a Bool tag
function Add-Dot($screen, $name, $cx, $cy, $r, $tag, $onHex = $C.Run, $offHex = $C.Off) {
    $circ = New-ScreenItem $screen 'Shapes.HmiCircle' $name
    $circ.SetAttribute('CenterX', [int]$cx); $circ.SetAttribute('CenterY', [int]$cy); $circ.SetAttribute('Radius', [uint32]$r)
    $circ.SetAttribute('BackColor', (To-Color $offHex)); $circ.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
    Add-ScriptDyn $circ 'BackColor' "return Tags(`"$tag`").Read() ? $(JsColor $onHex) : $(JsColor $offHex);" @($tag)
}

# Column width / header text of a data grid column (attribute types differ between versions)
function Set-ColWidth($col, [int]$w) {
    foreach ($t in @([uint32], [int], [double], [single])) { try { $col.SetAttribute('Width', ($w -as $t)); return } catch {} }
}
function Set-ColHeader($col, [string]$text) {
    $h = $col.Header
    foreach ($a in 'Text', 'Caption', 'Title') {
        try {
            $mt = $h.GetAttribute($a)
            foreach ($i in $mt.Items) {
                try { $i.Text = '<body><p>' + (Escape-Xml $text) + '</p></body>' } catch { $i.Text = $text }
            }
            return
        } catch {}
    }
    Write-Host "   (warn) header of column $($col.Name) not set"
}

# ---------------------------------------------------------------- frame
function Build-Frame($hmi) {
    Write-Host "$FRAME..."
    $s = $hmi.Screens.Find($FRAME)
    if (-not $s) {
        foreach ($old in 'Screen_Main_Shell', 'Screen_1') {
            $s = $hmi.Screens.Find($old)
            if ($s) { $s.SetAttribute('Name', $FRAME); break }
        }
        if (-not $s) { $s = $hmi.Screens.Create($FRAME) }
    }
    while ($s.ScreenItems.Count -gt 0) { $s.ScreenItems[0].Delete() }
    while ($s.EventHandlers.Count -gt 0) { $s.EventHandlers[0].Delete() }
    $s.SetAttribute('Width', [uint32]1280)
    $s.SetAttribute('Height', [uint32]800)
    $s.SetAttribute('BackColor', (To-Color $C.Screen))
    $ev = $s.EventHandlers.Create((Get-EnumValue 'HmiScreenEventType' 'Loaded'))
    $ev.Script.ScriptCode = $JsHeartbeat

    [void](Add-Rect $s 'Header_BG'   0    0 640 50 $C.Screen $C.HeaderBorder 3)
    [void](Add-Rect $s 'Header_BG_1' 640  0 238 50 $C.Screen $C.HeaderBorder 3)
    [void](Add-Rect $s 'Header_BG_2' 878  0 196 50 $C.Screen $C.HeaderBorder 3)
    [void](Add-Rect $s 'Header_BG_3' 1074 0 206 50 $C.Screen $C.HeaderBorder 3)
    [void](Add-Label $s 'Text_1' 10 0 620 50 'TRẠM PHÂN LOẠI THEO CHIỀU CAO' 25 $true $C.Text 'Center')
    [void](Add-Label $s 'Text_2' 650 0 100 50 'Chế độ:' 20)
    $mode = Add-Label $s 'Txt_Mode' 750 0 125 50 '' 20 $true
    Add-ScriptDyn $mode 'Text' 'return Tags("PlcToHmi_Sts_Mode").Read() === 1 ? "Thủ công" : "Tự động";' @('PlcToHmi_Sts_Mode')
    [void](Add-Label $s 'Text_3' 888 0 180 50 'Người dùng: Admin' 18 $false $C.Text 'Center')
    [void](Add-Label $s 'Text_4' 1080 0 95 50 'Thời gian:' 16)
    $clk = Add-Item $s 'Widgets.HmiClock' 'Clock_1' 1177 0 103 50
    Try-Set $clk 'StyleItemClass' 'HmiDigitalClock'
    Try-Set $clk 'ShowSeconds' $true
    Try-Set $clk 'BackColor' (To-Color '#808080')

    # Fixed status bar: run/stop state and commands visible on every page
    [void](Add-Rect $s 'StatusBar_BG' 0 50 1280 50 '#D5D9DE' $C.HeaderBorder 2)
    $badge = Add-Rect $s 'Sts_Badge' 8 55 250 40 $C.Off $C.PanelBorder 2
    Add-ScriptDyn $badge 'BackColor' $JsMachineColor $MachineTags
    $bt = Add-Label $s 'Sts_BadgeText' 8 55 250 40 '' 18 $true $C.White 'Center'
    Add-ScriptDyn $bt 'Text' $JsMachineText $MachineTags
    $st = Add-Label $s 'Sts_Step' 268 52 330 24 '' 15
    Add-ScriptDyn $st 'Text' $JsStepText @('PlcToHmi_Sts_Step')
    Add-Feedback $s 'Sts_Feedback' 268 75 330 24 13
    $cn = Add-Label $s 'Sts_Counts' 602 55 205 40 '' 14
    Add-ScriptDyn $cn 'Text' 'return "Cao " + Tags("PlcToHmi_Cnt_Tall").Read() + " · Thấp " + Tags("PlcToHmi_Cnt_Short").Read() + " · Loại " + Tags("PlcToHmi_Cnt_Reject").Read();' @('PlcToHmi_Cnt_Tall', 'PlcToHmi_Cnt_Short', 'PlcToHmi_Cnt_Reject')
    [void](Add-CmdButton $s 'Btn_Bar_Start' 810 55 92 40 'Khởi động' 1 'ms === 0 && md === 0' '' 15)
    [void](Add-CmdButton $s 'Btn_Bar_Stop' 906 55 92 40 'Dừng' 2 'ms === 1' '' 15)

    # Emergency stop (training only: an HMI button is not a safety function).
    # Latching: first press stops everything, second press releases; then Reset.
    $es = Add-Button $s 'Btn_Bar_EStop' 1002 55 112 40 'DỪNG KHẨN' 'var t = Tags("HmiToPlc_Cmd_EStop"); t.Write(!t.Read());' $true 15
    Set-Font $es 15 $true
    Add-ScriptDyn $es 'BackColor' "return Tags(`"HmiToPlc_Cmd_EStop`").Read() ? $(JsColor $C.Warn) : $(JsColor $C.Fault);" @('HmiToPlc_Cmd_EStop')
    Add-ScriptDyn $es 'ForeColor' "return Tags(`"HmiToPlc_Cmd_EStop`").Read() ? $(JsColor $C.Text) : $(JsColor $C.White);" @('HmiToPlc_Cmd_EStop')
    Add-ScriptDyn $es 'Text' 'return Tags("HmiToPlc_Cmd_EStop").Read() ? "NHẢ D.KHẨN" : "DỪNG KHẨN";' @('HmiToPlc_Cmd_EStop')

    [void](Add-CmdButton $s 'Btn_Bar_Reset' 1118 55 92 40 'Đặt lại' 3 $CondReset '' 15)
    $ll = New-ScreenItem $s 'Shapes.HmiCircle' 'Sts_LinkLamp'
    $ll.SetAttribute('CenterX', [int]1228); $ll.SetAttribute('CenterY', [int]75); $ll.SetAttribute('Radius', [uint32]9)
    $ll.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
    # Hb_Plc in the trigger list keeps it subscribed, so the heartbeat timer reads fresh values
    Add-ScriptDyn $ll 'BackColor' $JsLinkColor @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk', 'PlcToHmi_Hb_Plc')
    [void](Add-Label $s 'Sts_LinkText' 1240 55 40 40 'PLC' 13 $true)

    [void](Add-Item $s 'Controls.HmiAlarmLineControl' 'Alarm line_1' 0 100 1280 36)

    # Navigation on the right
    [void](Add-Rect $s 'Rectangle_1' 1120 136 160 62 $C.Screen $C.PanelBorder 3)
    [void](Add-Label $s 'Text_5' 1120 136 160 62 'Bảng điều hướng' 18 $false $C.Text 'Center')
    $nav = @(
        @('Btn_Nav_Overview', 215, 'TỔNG QUAN',  $PAGES.Overview),
        @('Btn_Nav_Control',  300, 'ĐIỀU KHIỂN', $PAGES.Control),
        @('Btn_Nav_Trends',   385, 'ĐỒ THỊ',     $PAGES.Trends),
        @('Btn_Nav_Alarms',   470, 'CẢNH BÁO',   $PAGES.Alarms),
        @('Btn_Nav_Recipe',   555, 'CÔNG THỨC',  $PAGES.Recipe),
        @('Btn_Nav_Info',     640, 'THÔNG TIN',  $PAGES.Info)
    )
    foreach ($n in $nav) {
        # ChangeScreen into the screen window (must be the last call of the event)
        [void](Add-Button $s $n[0] 1120 $n[1] 160 53 $n[2] "HMIRuntime.UI.SysFct.ChangeScreen(`"$($n[3])`", `"$WIN`");" $true 20)
    }

    $w = Add-Item $s 'Screens.HmiScreenWindow' $WIN 0 136 1120 664
    $w.SetAttribute('Screen', $PAGES.Overview)
    Try-Set $w 'WindowFlags' (Get-EnumValue 'HmiWindowFlag' 'None')
    Try-Set $w 'HorizontalScrollBarVisibility' (Get-EnumValue 'HmiScrollBarVisibility' 'Collapsed')
    Try-Set $w 'VerticalScrollBarVisibility' (Get-EnumValue 'HmiScrollBarVisibility' 'Collapsed')
    Try-Set $w 'InteractiveZooming' $false
    Try-Set $w 'InteractivePanning' $false
}

# ---------------------------------------------------------------- shared parts
# Process diagram (top view, flow right -> left). $dy shifts it vertically.
function Add-ProcessDiagram($s, [int]$dy) {
    Add-Belt $s 'Straight' 60 (255 + $dy) 180 50 'Conv1'
    Add-Belt $s 'Top' 275 (80 + $dy) 50 140 'Conv2'
    Add-Belt $s 'Bottom' 275 (340 + $dy) 50 140 'Conv3'
    Add-Belt $s 'Feed' 360 (255 + $dy) 170 50 'Conv0'
    Add-Belt $s 'Infeed' 538 (255 + $dy) 480 50 'Conv6m'
    [void](Add-Rect $s 'Feeder' 1020 (245 + $dy) 60 70 '#7D8790' $C.PanelBorder 2)
    [void](Add-Label $s 'Txt_Feeder' 990 (320 + $dy) 120 26 'Máy cấp' 15 $false $C.Text 'Center')
    $tt = Add-Rect $s 'Turntable' 240 (220 + $dy) 120 120 '#B0BEC5' '#455A64' 3
    Add-ScriptDyn $tt 'RotationAngle' 'return Tags("Turn").Read() ? 90 : 0;' @('Turn')
    $ttr = Add-Rect $s 'Turntable_Rollers' 250 (268 + $dy) 100 24 '#78909C' '#78909C'
    Add-ScriptDyn $ttr 'RotationAngle' 'return Tags("Turn").Read() ? 90 : 0;' @('Turn')
    $beam = Add-Rect $s 'LightArray' 530 (225 + $dy) 8 110 $C.Off $C.PanelBorder
    Add-ScriptDyn $beam 'BackColor' "return Tags(`"Height_Sensor`").Read() > 0 ? $(JsColor $C.Beam) : $(JsColor $C.Off);" @('Height_Sensor')
    $l0 = Add-Label $s 'Txt_Straight' 20 (310 + $dy) 230 26 '' 15 $false $C.Text 'Center'
    Add-ScriptDyn $l0 'Text' (JsExitLabel 0 'Thẳng') $ExitActTags
    $l1 = Add-Label $s 'Txt_Top' 335 (95 + $dy) 260 26 '' 15
    Add-ScriptDyn $l1 'Text' (JsExitLabel 1 'Cửa trên') $ExitActTags
    $l2 = Add-Label $s 'Txt_Bottom' 335 (445 + $dy) 260 26 '' 15
    Add-ScriptDyn $l2 'Text' (JsExitLabel 2 'Cửa dưới') $ExitActTags
    [void](Add-Label $s 'Txt_Feed' 360 (310 + $dy) 170 26 'Băng 2m cấp' 15 $false $C.Text 'Center')
    [void](Add-Label $s 'Txt_Light' 480 (195 + $dy) 110 26 'Mảng quang' 15 $false $C.Text 'Center')
    [void](Add-Label $s 'Txt_Infeed' 538 (310 + $dy) 480 26 'Băng 6m' 15 $false $C.Text 'Center')
    [void](Add-Label $s 'Txt_Turntable' 150 (345 + $dy) 110 26 'Bàn xoay' 15)

    # Item marker: position by step and exit, colour by class
    $box = Add-Rect $s 'Item_Marker' 545 (265 + $dy) 30 30 $C.Reject '#263238' 2
    $posL = @'
var s = Tags("PlcToHmi_Sts_Step").Read();
if (s === 1) return 545;
if (s === 2 || s === 5 || s === 6) return 285;
if (s === 4) return 120;
return 545;
'@
    $posT = @"
var s = Tags("PlcToHmi_Sts_Step").Read(), e = Tags("PlcToHmi_Sts_BoxExit").Read();
if (s === 6) return (e === 1) ? $(120 + $dy) : $(410 + $dy);
return $(265 + $dy);
"@
    Add-ScriptDyn $box 'Left' $posL @('PlcToHmi_Sts_Step')
    Add-ScriptDyn $box 'Top' $posT @('PlcToHmi_Sts_Step', 'PlcToHmi_Sts_BoxExit')
    Add-ScriptDyn $box 'Visible' 'var s = Tags("PlcToHmi_Sts_Step").Read(); return s === 1 || s === 2 || s === 4 || s === 5 || s === 6;' @('PlcToHmi_Sts_Step')
    Add-ScriptDyn $box 'BackColor' ("if (Tags(`"PlcToHmi_Sts_Step`").Read() === 1) return $(JsColor $C.Warn); " + $JsClassColor) @('PlcToHmi_Sts_BoxClass', 'PlcToHmi_Sts_Step')

    # Measured values (bottom right)
    [void](Add-Label $s 'Lbl_Live' 620 (350 + $dy) 200 34 'Cảm biến' 17)
    [void](Add-Output $s 'IO_Live' 830 (350 + $dy) 120 34 'PlcToHmi_Sts_HeightRaw' 17)
    [void](Add-Label $s 'Lbl_Peak' 620 (386 + $dy) 200 34 'Giá trị đỉnh' 17)
    [void](Add-Output $s 'IO_Peak' 830 (386 + $dy) 120 34 'PlcToHmi_Sts_HeightPeak' 17)
    [void](Add-Label $s 'Lbl_BoxH' 620 (422 + $dy) 200 34 'Chiều cao thùng' 17)
    [void](Add-Output $s 'IO_BoxH' 830 (422 + $dy) 120 34 'PlcToHmi_Sts_BoxHeight' 17)
    [void](Add-Label $s 'Lbl_Class' 620 (458 + $dy) 120 34 'Phân loại' 17)
    $cl = Add-Label $s 'Txt_Class' 740 (458 + $dy) 370 34 '' 17 $true
    Add-ScriptDyn $cl 'Text' $JsClassText $ClassTags
    Add-ScriptDyn $cl 'ForeColor' $JsClassColor @('PlcToHmi_Sts_BoxClass')
}

# ---------------------------------------------------------------- 01 TỔNG QUAN
function Build-PageOverview($hmi) {
    Write-Host "$($PAGES.Overview)..."
    $s = New-ContentScreen $hmi $PAGES.Overview

    Add-Panel $s 'Status' 0 0 400 200 'Trạng thái hệ thống' 60
    $lamp = New-ScreenItem $s 'Shapes.HmiCircle' 'Lamp_Machine'
    $lamp.SetAttribute('CenterX', [int]40); $lamp.SetAttribute('CenterY', [int]92); $lamp.SetAttribute('Radius', [uint32]18)
    $lamp.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
    Add-ScriptDyn $lamp 'BackColor' $JsMachineColor $MachineTags
    $mt = Add-Label $s 'Txt_Machine' 70 70 320 44 '' 22 $true
    Add-ScriptDyn $mt 'Text' $JsMachineText $MachineTags
    $stp = Add-Label $s 'Txt_Step' 20 116 370 36 '' 17
    Add-ScriptDyn $stp 'Text' $JsStepText @('PlcToHmi_Sts_Step')
    $lk = Add-Label $s 'Txt_Link' 20 154 370 36 '' 15
    Add-ScriptDyn $lk 'Text' $JsLinkText @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')
    Add-ScriptDyn $lk 'ForeColor' $JsLinkColor @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')

    Add-Panel $s 'Values' 401 0 719 200 'Giá trị hiện tại' 60
    $cnt = @(
        @('Tall', 'Thùng cao', 415, 72), @('Short', 'Thùng thấp', 650, 72), @('Reject', 'Thùng loại', 885, 72),
        @('Total', 'Tổng', 415, 130), @('Fault', 'Sự cố máy', 650, 130)
    )
    foreach ($q in $cnt) {
        [void](Add-Label $s "Lbl_Cnt$($q[0])" $q[2] $q[3] 125 44 $q[1] 18)
        [void](Add-Output $s "IO_Cnt$($q[0])" ($q[2] + 125) $q[3] 100 44 "PlcToHmi_Cnt_$($q[0])" 20)
    }

    Add-Panel $s 'Process' 0 200 1120 464 'Sơ đồ quy trình' 50
    Add-ProcessDiagram $s 172
    [void](Add-Note $s 'Note_Legend' 620 255 490 44 'Thùng: vàng = đang đo, xanh dương = thấp, cam = cao, xám = loại. Băng tải xanh lá = đang chạy.' 13)
}

# ---------------------------------------------------------------- 02 ĐIỀU KHIỂN (manual mode)
function Add-ManButton($s, $name, $l, $t, $text, $manTag, $outTag, $otherTag = $null) {
    $script = "var t = Tags(`"$manTag`"); var v = !t.Read();"
    if ($otherTag) { $script += " if (v) Tags(`"$otherTag`").Write(false);" }
    $script += ' t.Write(v);'
    $b = Add-Button $s $name $l $t 195 56 $text $script $true 18
    Add-ScriptDyn $b 'BackColor' "return Tags(`"$manTag`").Read() ? $(JsColor $C.ManOn) : $(JsColor $C.Button);" @($manTag)
    Add-ScriptDyn $b 'Enabled' 'return Tags("PlcToHmi_Sts_ManualActive").Read() && Tags("HMI_PlcHbAge").Read() < 3;' @('PlcToHmi_Sts_ManualActive', 'HMI_PlcHbAge')
    Add-Dot $s "Out_$name" ($l + 222) ($t + 28) 14 $outTag
}

function Build-PageControl($hmi) {
    Write-Host "$($PAGES.Control)..."
    $s = New-ContentScreen $hmi $PAGES.Control

    Add-Panel $s 'Mode' 0 0 1120 140 'Chế độ vận hành' 50
    [void](Add-CmdButton $s 'Btn_Auto' 20 70 200 54 'Tự động' 4 "$CondStopped && md !== 0" "$JsClearManual Tags(`"HmiToPlc_Par_Mode`").Write(0);" 20)
    [void](Add-CmdButton $s 'Btn_Manual' 235 70 200 54 'Thủ công' 4 "$CondStopped && md !== 1" "$JsClearManual Tags(`"HmiToPlc_Par_Mode`").Write(1);" 20)
    $mn = Add-Label $s 'Txt_ModeNow' 455 62 300 34 '' 19 $true
    Add-ScriptDyn $mn 'Text' 'return "Đang: " + (Tags("PlcToHmi_Sts_Mode").Read() === 1 ? "Thủ công" : "Tự động");' @('PlcToHmi_Sts_Mode')
    Add-Feedback $s 'Txt_Feedback' 455 98 650 30 14
    [void](Add-Note $s 'Note_Mode' 760 58 350 44 'Tự động: trạm tự phân loại (Khởi động / Dừng ở thanh trên). Thủ công: bật / tắt từng cơ cấu bên dưới. Chỉ đổi chế độ khi máy dừng.' 12)

    Add-Panel $s 'Manual' 0 140 1120 360 'Điều khiển bằng tay (chế độ Thủ công)' 50
    $items = @(
        @('Btn_Man_Conv6m', 'Băng tải 6m', 'HmiToPlc_Man_Conv6m', 'Conv6m', $null),
        @('Btn_Man_Conv0', 'Băng 2m cấp', 'HmiToPlc_Man_Conv0', 'Conv0', $null),
        @('Btn_Man_Turn', 'Xoay bàn 90°', 'HmiToPlc_Man_Turn', 'Turn', $null),
        @('Btn_Man_RollPlus', 'Con lăn (+)', 'HmiToPlc_Man_RollPlus', 'Roll_Plus', 'HmiToPlc_Man_RollMinus'),
        @('Btn_Man_Conv1', 'Băng ra thẳng', 'HmiToPlc_Man_Conv1', 'Conv1', $null),
        @('Btn_Man_Conv2', 'Băng ra cửa trên', 'HmiToPlc_Man_Conv2', 'Conv2', $null),
        @('Btn_Man_Conv3', 'Băng ra cửa dưới', 'HmiToPlc_Man_Conv3', 'Conv3', $null),
        @('Btn_Man_RollMinus', 'Con lăn (−)', 'HmiToPlc_Man_RollMinus', 'Roll_Minus', 'HmiToPlc_Man_RollPlus')
    )
    $i = 0
    foreach ($it in $items) {
        $l = 20 + ($i % 4) * 275
        $t = 210 + [math]::Floor($i / 4) * 90
        Add-ManButton $s $it[0] $l $t $it[1] $it[2] $it[3] $it[4]
        $i++
    }
    $off = Add-Button $s 'Btn_Man_AllOff' 20 395 250 54 'Tắt tất cả' $JsClearManual $true 19
    Add-ScriptDyn $off 'Enabled' 'return Tags("PlcToHmi_Sts_ManualActive").Read() && Tags("HMI_PlcHbAge").Read() < 3;' @('PlcToHmi_Sts_ManualActive', 'HMI_PlcHbAge')
    $ma = Add-Label $s 'Txt_ManActive' 295 395 300 54 '' 17 $true
    Add-ScriptDyn $ma 'Text' 'return Tags("PlcToHmi_Sts_ManualActive").Read() ? "Đang điều khiển bằng tay" : "Không ở chế độ Thủ công";' @('PlcToHmi_Sts_ManualActive')
    Add-ScriptDyn $ma 'ForeColor' "return Tags(`"PlcToHmi_Sts_ManualActive`").Read() ? $(JsColor $C.Run) : $(JsColor $C.Muted);" @('PlcToHmi_Sts_ManualActive')
    [void](Add-Note $s 'Note_Manual' 610 390 500 105 'Nút xanh = đang yêu cầu bật, đèn tròn = ngõ ra thực tế của PLC. Con lăn (+) và (−) không bật cùng lúc. Dừng khẩn tắt tất cả ngõ ra. Khi đổi chế độ, các yêu cầu bằng tay được xóa.' 13)

    Add-Panel $s 'Sensors' 0 500 1120 164 'Cảm biến' 50
    Add-Lamp $s 'Sen_Back' 20 585 'Back_Limit' 'Cuối bàn xoay' $C.Run $C.Off 170
    Add-Lamp $s 'Sen_L0' 240 585 'Limit_0' 'Bàn ở 0°' $C.Run $C.Off 140
    Add-Lamp $s 'Sen_L90' 430 585 'Limit_90' 'Bàn ở 90°' $C.Run $C.Off 140
    [void](Add-Label $s 'Lbl_Height' 640 575 220 44 'Cảm biến chiều cao' 18)
    [void](Add-Output $s 'IO_Height' 865 578 120 40 'Height_Sensor' 18)
}

# ---------------------------------------------------------------- 03 ĐỒ THỊ
function Set-Trend($tr, [string]$tag, [string]$hex, [string]$label) {
    try {
        $tr.GetAttribute('DataSourceY').SetAttribute('Source', $tag)
        $tr.SetAttribute('LineColor', (To-Color $hex))
        $tr.SetAttribute('LineWidth', [byte]2)
        foreach ($i in $tr.GetAttribute('DisplayName').Items) { $i.Text = '<body><p>' + (Escape-Xml $label) + '</p></body>' }
    } catch { Write-Host "   (warn) trend $label not configured: $($_.Exception.Message)" }
}

function Build-PageTrends($hmi) {
    Write-Host "$($PAGES.Trends)..."
    $s = New-ContentScreen $hmi $PAGES.Trends

    Add-Panel $s 'Trend' 0 0 1120 664 'Đồ thị: số lượng và chiều cao sản phẩm' 50
    [void](Add-Label $s 'Lbl_Live' 20 60 130 36 'Cảm biến' 17)
    [void](Add-Output $s 'IO_Live' 150 60 100 36 'PlcToHmi_Sts_HeightRaw' 17)
    [void](Add-Label $s 'Lbl_BoxH' 270 60 165 36 'Chiều cao thùng' 17)
    [void](Add-Output $s 'IO_BoxH' 435 60 100 36 'PlcToHmi_Sts_BoxHeight' 17)
    $cl = Add-Label $s 'Txt_Class' 555 60 555 36 '' 17 $true
    Add-ScriptDyn $cl 'Text' $JsClassText $ClassTags
    Add-ScriptDyn $cl 'ForeColor' $JsClassColor @('PlcToHmi_Sts_BoxClass')

    $tc = Add-Item $s 'Controls.HmiTrendControl' 'Trend control_1' 10 105 1100 549
    Try-Set $tc 'WindowFlags' (Get-EnumValue 'HmiWindowFlag' 'None')
    # Area 1: counts (tall, short, reject, machine faults); area 2: height of each product
    try {
        $a1 = $tc.TrendAreas[0]
        Set-Trend $a1.Trends[0] 'PlcToHmi_Cnt_Tall' $C.Tall 'Số thùng cao'
        Set-Trend ($a1.Trends.Create()) 'PlcToHmi_Cnt_Short' $C.Short 'Số thùng thấp'
        Set-Trend ($a1.Trends.Create()) 'PlcToHmi_Cnt_Reject' $C.Reject 'Số thùng loại'
        Set-Trend ($a1.Trends.Create()) 'PlcToHmi_Cnt_Fault' $C.Fault 'Số lần sự cố'
    } catch { Write-Host "   (warn) count trends: $($_.Exception.Message)" }
    try {
        $a2 = $tc.TrendAreas.Create('TrendArea_2')
        $tr = if ($a2.Trends.Count -gt 0) { $a2.Trends[0] } else { $a2.Trends.Create() }
        Set-Trend $tr 'PlcToHmi_Sts_BoxHeight' '#6A1B9A' 'Chiều cao thùng'
    } catch { Write-Host "   (warn) height trend area: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------- 04 CẢNH BÁO
function Build-PageAlarms($hmi) {
    Write-Host "$($PAGES.Alarms)..."
    $s = New-ContentScreen $hmi $PAGES.Alarms

    Add-Panel $s 'Fault' 0 0 1120 357 'Tình trạng lỗi' 57
    $circ = New-ScreenItem $s 'Shapes.HmiCircle' 'Lamp_Fault'
    $circ.SetAttribute('CenterX', [int]45); $circ.SetAttribute('CenterY', [int]100); $circ.SetAttribute('Radius', [uint32]20)
    $circ.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
    Add-ScriptDyn $circ 'BackColor' $JsFaultColor $FaultTags
    $ft = Add-Label $s 'Txt_Fault' 80 78 1020 46 '' 24 $true
    Add-ScriptDyn $ft 'Text' $JsFaultText $FaultTags
    Add-ScriptDyn $ft 'ForeColor' $JsFaultColor $FaultTags
    [void](Add-Label $s 'Lbl_Help' 25 135 220 36 'Hướng xử lý:' 18 $true)
    $fh = Add-Label $s 'Txt_Help' 245 135 860 36 '' 17
    Add-ScriptDyn $fh 'Text' $JsFaultHelp $FaultTags
    [void](Add-Label $s 'Lbl_Code' 25 185 120 36 'Mã lỗi:' 18)
    [void](Add-Output $s 'IO_Code' 150 185 90 36 'PlcToHmi_Sts_FaultCode' 18)
    $lk = Add-Label $s 'Txt_Link' 280 185 820 36 '' 17
    Add-ScriptDyn $lk 'Text' $JsLinkText @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')
    Add-ScriptDyn $lk 'ForeColor' $JsLinkColor @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')
    [void](Add-CmdButton $s 'Btn_Reset' 25 236 200 44 'Đặt lại' 3 $CondReset)
    Add-Feedback $s 'Txt_Feedback' 240 241 860 34 15
    [void](Add-Note $s 'Note_Reset' 25 290 1080 60 'Xử lý nguyên nhân và lấy vật kẹt ra trước (chế độ Thủ công), rồi bấm Đặt lại. Sau khi đặt lại trạm ở trạng thái DỪNG; bấm Khởi động để chạy tiếp.' 15)

    $ac = Add-Item $s 'Controls.HmiAlarmControl' 'Alarm control_1' 0 357 1120 307
    Try-Set $ac 'WindowFlags' (Get-EnumValue 'HmiWindowFlag' 'None')
    # Vietnamese column set
    $cols = [ordered]@{ 'ID' = @('Số', 70); 'Alarm class' = @('Loại', 130); 'Alarm text' = @('Nội dung', 520);
        'Alarm state' = @('Trạng thái', 140); 'Raise time' = @('Thời gian xuất hiện', 220) }
    try {
        foreach ($col in $ac.AlarmView.Columns) {
            if ($cols.Contains($col.Name)) {
                Try-Set $col 'Visible' $true
                Set-ColHeader $col $cols[$col.Name][0]
                Set-ColWidth $col $cols[$col.Name][1]
            } else {
                try { $col.SetAttribute('Visible', $false) } catch {}
            }
        }
    } catch { Write-Host "   (warn) alarm columns: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------- 05 CÔNG THỨC
function Add-ExitRow($s, [string]$key, [int]$y, [string]$label) {
    [void](Add-Label $s "Lbl_Exit$key" 15 $y 185 40 $label 17)
    $names = @('Thẳng', 'Trên', 'Dưới')
    for ($v = 0; $v -le 2; $v++) {
        $b = Add-Button $s "Btn_Exit${key}_$v" (205 + $v * 76) $y 72 40 $names[$v] "Tags(`"HmiToPlc_Par_Exit$key`").Write($v);" $true 15
        Add-ScriptDyn $b 'BackColor' "return Tags(`"HmiToPlc_Par_Exit$key`").Read() === $v ? $(JsColor $C.Select) : $(JsColor $C.Button);" @("HmiToPlc_Par_Exit$key")
        Add-ScriptDyn $b 'Enabled' 'var ms = Tags("PlcToHmi_Sts_MachineState").Read(); return ms === 0 || ms === 3;' @('PlcToHmi_Sts_MachineState')
    }
    $a = Add-Label $s "Txt_ActExit$key" 440 $y 110 40 '' 17 $true $C.Text 'Center'
    Add-ScriptDyn $a 'Text' (JsExitName "PlcToHmi_Act_Exit$key") @("PlcToHmi_Act_Exit$key")
}

function Build-PageRecipe($hmi) {
    Write-Host "$($PAGES.Recipe)..."
    $s = New-ContentScreen $hmi $PAGES.Recipe

    # Left: recipe values (request / in use)
    Add-Panel $s 'Params' 0 0 560 664 'Thông số công thức' 56
    [void](Add-Label $s 'Hdr_ParSet' 205 60 225 26 'Nhập' 14 $true $C.Text 'Center')
    [void](Add-Label $s 'Hdr_ParAct' 440 60 110 26 'Đang dùng' 14 $true $C.Text 'Center')
    $rows = @(
        @('Pallet', 'Chiều cao pallet', 'PalletHeight'),
        @('Short', 'Ngưỡng thùng thấp (≤)', 'ShortMax'),
        @('Tall', 'Ngưỡng thùng cao (≤)', 'TallMax'),
        @('TgTall', 'Mục tiêu thùng cao', 'TargetTall'),
        @('TgShort', 'Mục tiêu thùng thấp', 'TargetShort')
    )
    $y = 88
    foreach ($r in $rows) {
        [void](Add-Label $s "Lbl_$($r[0])" 15 $y 190 40 $r[1] 16)
        [void](Add-Input $s "IO_Set$($r[0])" 205 $y 225 40 "HmiToPlc_Par_$($r[2])" 17)
        [void](Add-Output $s "IO_Act$($r[0])" 440 $y 110 40 "PlcToHmi_Act_$($r[2])" 17)
        $y += 46
    }
    Add-ExitRow $s 'Tall' 330 'Cửa ra thùng cao'
    Add-ExitRow $s 'Short' 376 'Cửa ra thùng thấp'
    Add-ExitRow $s 'Reject' 422 'Cửa ra thùng loại'
    [void](Add-CmdButton $s 'Btn_ApplyParams' 15 478 260 46 'Áp dụng công thức' 7 $CondStopped '' 18)
    $copy = @(
        'PalletHeight', 'ShortMax', 'TallMax', 'TargetTall', 'TargetShort', 'ExitTall', 'ExitShort', 'ExitReject'
    ) | ForEach-Object { "Tags(`"HmiToPlc_Par_$_`").Write(Tags(`"PlcToHmi_Act_$_`").Read());" }
    $cp = Add-Button $s 'Btn_CopyAct' 290 478 260 46 'Lấy giá trị đang dùng' ($copy -join ' ') $true 17
    Add-ScriptDyn $cp 'Enabled' 'var ms = Tags("PlcToHmi_Sts_MachineState").Read(); return ms === 0 || ms === 3;' @('PlcToHmi_Sts_MachineState')
    Add-Feedback $s 'Txt_Feedback' 15 530 535 28 13
    [void](Add-Note $s 'Note_Params' 15 560 535 100 'Chiều cao thùng = giá trị đỉnh − chiều cao pallet. ≤ 0: loại. ≤ ngưỡng thấp: thùng thấp. ≤ ngưỡng cao: thùng cao. Lớn hơn: loại. Mục tiêu 0 = không giới hạn. Đo thực tế: pallet ≈ 128, thùng nhỏ ≈ 224, thùng lớn = 240. Chỉ sửa khi máy dừng; PLC kiểm tra giá trị.' 12)

    # Right: stored recipes (in the PLC, kept through power loss)
    Add-Panel $s 'Store' 560 0 560 664 'Lưu / tải công thức' 56
    [void](Add-Label $s 'Lbl_RcpName' 575 66 150 40 'Tên công thức' 17)
    [void](Add-Input $s 'IO_RcpName' 730 66 375 40 'HmiToPlc_Par_RecipeName' 17 $true)
    $sel = Add-Label $s 'Txt_RcpSel' 575 112 530 30 '' 15
    Add-ScriptDyn $sel 'Text' 'return "Ô đã chọn: " + Tags("HmiToPlc_Par_RecipeNo").Read() + "  (bấm số ở bảng dưới để chọn)";' @('HmiToPlc_Par_RecipeNo')
    [void](Add-CmdButton $s 'Btn_SaveRcp' 575 148 255 46 'Lưu công thức' 8 'true' '' 18)
    [void](Add-CmdButton $s 'Btn_LoadRcp' 850 148 255 46 'Tải công thức' 9 $CondStopped '' 18)

    $hdr = @(@('Số', 575, 42), @('Tên', 621, 130), @('Pallet', 755, 58), @('Thấp ≤', 817, 58),
        @('Cao ≤', 879, 74), @('MT cao', 957, 48), @('MT thấp', 1009, 48), @('Cửa C/T/L', 1061, 54))
    foreach ($h in $hdr) { [void](Add-Label $s "Hdr_Rcp_$($h[1])" $h[1] 210 $h[2] 30 $h[0] 12 $true $C.Text 'Center') }
    for ($n = 1; $n -le $RECIPES; $n++) {
        $y = 242 + ($n - 1) * 46
        $b = Add-Button $s "Btn_Slot_$n" 575 $y 42 40 "$n" "Tags(`"HmiToPlc_Par_RecipeNo`").Write($n); Tags(`"HmiToPlc_Par_RecipeName`").Write(Tags(`"Rcp_${n}_RcpName`").Read());" $true 17
        Add-ScriptDyn $b 'BackColor' "return Tags(`"HmiToPlc_Par_RecipeNo`").Read() === $n ? $(JsColor $C.Select) : $(JsColor $C.Button);" @('HmiToPlc_Par_RecipeNo')
        $nm = Add-Label $s "Txt_Slot_${n}_Name" 621 $y 130 40 '' 14
        Add-ScriptDyn $nm 'Text' "if (!Tags(`"Rcp_${n}_Used`").Read()) return `"(trống)`"; var t = Tags(`"Rcp_${n}_RcpName`").Read(); return t ? t : `"(không tên)`";" @("Rcp_${n}_Used", "Rcp_${n}_RcpName")
        [void](Add-Output $s "IO_Slot_${n}_Pallet" 755 $y 58 40 "Rcp_${n}_PalletHeight" 13)
        [void](Add-Output $s "IO_Slot_${n}_Short" 817 $y 58 40 "Rcp_${n}_ShortMax" 13)
        [void](Add-Output $s "IO_Slot_${n}_Tall" 879 $y 74 40 "Rcp_${n}_TallMax" 13)
        [void](Add-Output $s "IO_Slot_${n}_TgTall" 957 $y 48 40 "Rcp_${n}_TargetTall" 13)
        [void](Add-Output $s "IO_Slot_${n}_TgShort" 1009 $y 48 40 "Rcp_${n}_TargetShort" 13)
        $ex = Add-Label $s "Txt_Slot_${n}_Exit" 1061 $y 54 40 '' 12 $false $C.Text 'Center'
        $jsEx = "var k = function (e) { return e === 1 ? `"T`" : (e === 2 ? `"D`" : `"Th`"); }; return k(Tags(`"Rcp_${n}_ExitTall`").Read()) + `"/`" + k(Tags(`"Rcp_${n}_ExitShort`").Read()) + `"/`" + k(Tags(`"Rcp_${n}_ExitReject`").Read());"
        Add-ScriptDyn $ex 'Text' $jsEx @("Rcp_${n}_ExitTall", "Rcp_${n}_ExitShort", "Rcp_${n}_ExitReject")
    }
    $cur = Add-Label $s 'Txt_RcpNow' 575 478 530 34 '' 17 $true
    Add-ScriptDyn $cur 'Text' 'var n = Tags("PlcToHmi_Sts_RecipeNo").Read(); return n > 0 ? "Đang dùng: công thức " + n + " – " + Tags("PlcToHmi_Sts_RecipeName").Read() : "Đang dùng: giá trị nhập tay";' @('PlcToHmi_Sts_RecipeNo', 'PlcToHmi_Sts_RecipeName')
    Add-Feedback $s 'Txt_Feedback2' 575 515 530 28 13
    [void](Add-Note $s 'Note_Store' 575 548 535 112 'Lưu: ghi các giá trị ĐANG DÙNG (đã được PLC kiểm tra) cùng tên vào ô đã chọn – hãy bấm Áp dụng trước. Tải: đưa công thức của ô đã chọn vào sử dụng (khi máy dừng). Công thức nằm trong PLC (DB_Recipe), không mất khi tắt nguồn. Cửa C/T/L: cửa ra của thùng cao / thấp / loại (T = trên, D = dưới, Th = thẳng).' 12)
}

# ---------------------------------------------------------------- 06 THÔNG TIN
function Build-PageInfo($hmi) {
    Write-Host "$($PAGES.Info)..."
    $s = New-ContentScreen $hmi $PAGES.Info

    Add-Panel $s 'About' 0 0 640 664 'Giới thiệu dự án' 56
    [void](Add-Label $s 'Txt_Project' 20 66 600 40 'Trạm phân loại sản phẩm theo chiều cao' 21 $true)
    $about = @(
        'Mục tiêu: đo chiều cao từng thùng hàng (đặt trên pallet) bằng mảng cảm biến quang và phân loại thành thùng cao, thùng thấp và thùng loại; mỗi loại được bàn xoay đưa ra một cửa (thẳng, cửa trên, cửa dưới) theo công thức.',
        'Quy trình: băng tải 6m đưa thùng qua mảng quang, PLC lấy giá trị lớn nhất trừ chiều cao pallet; băng 2m đưa thùng lên bàn xoay; bàn xoay 90° (nếu cần) và con lăn đẩy thùng ra băng tải của cửa tương ứng.',
        'Chức năng HMI: giám sát trạng thái và sơ đồ quy trình, khởi động / dừng / dừng khẩn / đặt lại, chế độ tự động và thủ công (bật tắt từng cơ cấu), đồ thị số lượng và chiều cao, cảnh báo kèm hướng xử lý, công thức (lưu 5 công thức trong PLC).',
        'Giao tiếp PLC ↔ HMI: khối dữ liệu DB_HMI_IF (HmiToPlc / PlcToHmi), lệnh có số thứ tự và phản hồi của PLC, nhịp tim hai chiều.',
        'Phần cứng / phần mềm: PLC S7-1200 CPU 1214C (mô phỏng S7-PLCSIM V21), màn hình MTP1000 Unified Comfort (WinCC Unified V21), TIA Portal V21, mô hình Factory I/O.'
    )
    # One text box per paragraph (a line break inside one text is not reliable)
    $y = 112
    for ($i = 0; $i -lt $about.Count; $i++) {
        [void](Add-Note $s "Note_About_$i" 20 $y 600 104 $about[$i] 16 $C.Text)
        $y += 108
    }

    Add-Panel $s 'Team' 640 0 480 664 'Thành viên nhóm 10' 56
    [void](Add-Label $s 'Hdr_No' 660 70 50 36 'STT' 17 $true $C.Text 'Center')
    [void](Add-Label $s 'Hdr_Name' 715 70 250 36 'Họ và tên' 17 $true)
    [void](Add-Label $s 'Hdr_Id' 970 70 135 36 'MSSV' 17 $true)
    [void](Add-Rect $s 'Line_Team' 660 108 445 2 $C.PanelBorder)
    $y = 120
    for ($i = 0; $i -lt $MEMBERS.Count; $i++) {
        [void](Add-Label $s "Txt_No_$i" 660 $y 50 40 "$($i + 1)" 18 $false $C.Text 'Center')
        [void](Add-Label $s "Txt_Name_$i" 715 $y 250 40 $MEMBERS[$i][0] 18)
        [void](Add-Label $s "Txt_Id_$i" 970 $y 135 40 $MEMBERS[$i][1] 18)
        $y += 50
    }
}

# ---------------------------------------------------------------- main
$tia = Connect-Tia
try {
    $hmi = (Get-HmiSoftware $tia.Projects[0]).Software
    # Remove pages of earlier layouts, then this layout's pages (rebuilt below)
    foreach ($old in @('Tổng quan', 'Khu vực', 'Chi tiết', 'Chẩn đoán', '05_Settings') + @($PAGES.Values)) {
        $o = $hmi.Screens.Find($old); if ($o) { $o.Delete() }
    }
    $f = $hmi.Screens.Find($FRAME); if ($f) { while ($f.ScreenItems.Count -gt 0) { $f.ScreenItems[0].Delete() } }
    Build-Tags $hmi
    Build-AlarmClasses $hmi
    Build-Alarms $hmi
    Build-PageOverview $hmi
    Build-PageControl $hmi
    Build-PageTrends $hmi
    Build-PageAlarms $hmi
    Build-PageRecipe $hmi
    Build-PageInfo $hmi
    Build-Frame $hmi
    Write-Host 'DONE. Save the project in TIA (Ctrl+S), then compile the HMI.'
}
finally { $tia.Dispose() }
