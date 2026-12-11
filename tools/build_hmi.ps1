# Builds the WinCC Unified HMI for the Nhom10 sorting station through TIA Openness.
# Layout and style follow the reference project ("project (1).zip"):
#  - Frame "Screen Window" 1280x800 (fixed on every page):
#      header 0-50 (title | mode | user | clock),
#      status bar 50-100 (machine state, step, command answer, counters,
#                         Start / Stop / Reset, PLC link),
#      alarm line 100-136, "Bang dieu huong" + 4 nav buttons on the left,
#      "Screen window_1" 1120x664 at (160,136)
#  - Content screens (slides, Bang 4.1): 01_Overview, 02_Control, 03_Trends, 04_Alarms,
#    05_Settings (1120x664), nav buttons TONG QUAN / DIEU KHIEN / DO THI / CANH BAO / CAI DAT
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
# Five content screens and nav buttons as in the slides (Bang 4.1)
$PAGES = [ordered]@{ Overview = '01_Overview'; Control = '02_Control'; Trends = '03_Trends'; Alarms = '04_Alarms'; Settings = '05_Settings' }

# ---------------------------------------------------------------- colours (reference style)
$C = @{
    Screen = '#C0C0C0'; HeaderBorder = '#969696'; Panel = '#C8CDD7'; PanelBorder = '#7D7D85'
    TitleBar = '#C0C0C0'; TitleBorder = '#64646A'; Button = '#F2F4FF'; Text = '#000000'; Muted = '#404850'
    White = '#FFFFFF'; Run = '#2E7D32'; Off = '#8C949C'; Fault = '#C62828'; Warn = '#F9A825'
    Short = '#1565C0'; Tall = '#EF6C00'; Reject = '#616161'; Beam = '#E53935'; BeltOff = '#9AA3AB'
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
# Interface DB "DB_HMI_IF" (phase 2). HMI tag name = <Direction>_<Member>
$HmiToPlc = @('Hb_Hmi', 'Cmd_ReqId', 'Cmd_Code', 'Par_Mode', 'Par_TargetTall', 'Par_TargetShort',
    'Par_PalletHeight', 'Par_ShortMax', 'Par_TallMax')
$PlcToHmi = @('Hb_Plc', 'Sts_HmiLinkOk', 'Ack_ReqId', 'Ack_Code', 'Ack_Result', 'Sts_MachineState', 'Sts_Mode',
    'Sts_Step', 'Sts_FaultActive', 'Sts_FaultCode', 'Sts_BatchDone', 'Sts_HeightRaw', 'Sts_HeightPeak',
    'Sts_BoxHeight', 'Sts_BoxClass', 'Act_TargetTall', 'Act_TargetShort', 'Act_PalletHeight', 'Act_ShortMax',
    'Act_TallMax', 'Cnt_Tall', 'Cnt_Short', 'Cnt_Reject', 'Cnt_Total', 'Alm_101_BackLimit', 'Alm_102_Limit90',
    'Alm_103_Limit0', 'Alm_104_Measure', 'Alm_107_HmiLink', 'Alm_BatchDone')
# HMI-internal tags for the PLC watchdog and the command timeout
$InternalTags = @('HMI_PlcHbLast', 'HMI_PlcHbAge', 'HMI_PendAge')
# Tags from earlier builds that are no longer used
$ObsoleteTags = @('B1_state', 'B1_height', 'B1_box_height', 'B1_box_class', 'B1_fault', 'B1_fault_state',
    'B1_PALLET_HEIGHT', 'B1_SHORT_MAX', 'B1_TALL_MAX', 'B1_TALL_ROLL_PLUS', 'target_tallBox', 'target_shortBox')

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
    foreach ($k in $InternalTags) {
        if (-not $hmi.Tags.Find($k)) { $t = $hmi.Tags.Create($k); Try-Set $t 'DataType' 'Int' }
    }
    $bad = @()
    foreach ($t in $hmi.Tags) { if ($t.Connection -eq 'HMI_Connection_1' -and -not $t.DataType) { $bad += $t.Name } }
    Write-Host "   $($hmi.Tags.Count) tags$(if ($bad) { '; unresolved: ' + ($bad -join ', ') })"
}

function Build-Alarms($hmi) {
    Write-Host 'Alarms...'
    $old = $hmi.DiscreteAlarms.Find('Loi_tram'); if ($old) { $old.Delete() }
    $defs = @(
        @('ALM_101', 'PlcToHmi_Alm_101_BackLimit', 'Alarm', '101 · Thùng không tới Back Limit trên bàn xoay'),
        @('ALM_102', 'PlcToHmi_Alm_102_Limit90', 'Alarm', '102 · Bàn xoay không tới 90°'),
        @('ALM_103', 'PlcToHmi_Alm_103_Limit0', 'Alarm', '103 · Bàn xoay không về 0°'),
        @('ALM_104', 'PlcToHmi_Alm_104_Measure', 'Alarm', '104 · Vật kẹt tại cảm biến chiều cao'),
        @('ALM_107', 'PlcToHmi_Alm_107_HmiLink', 'Warning', '107 · PLC không nhận được nhịp tim HMI'),
        @('ALM_BATCH', 'PlcToHmi_Alm_BatchDone', 'Notification', 'Hoàn tất mẻ – đã đạt mục tiêu')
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
$CanSendTags = @('PlcToHmi_Ack_ReqId', 'HmiToPlc_Cmd_ReqId', 'HMI_PlcHbAge', 'PlcToHmi_Sts_MachineState', 'PlcToHmi_Sts_Mode')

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
var names = ["", "Khởi động", "Dừng chu kỳ", "Đặt lại", "Chọn chế độ", "Gửi mục tiêu", "Xóa bộ đếm", "Gửi thông số"];
var c = Tags("PlcToHmi_Ack_Code").Read();
var n = (c >= 1 && c <= 7) ? names[c] : "Lệnh " + c;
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

$JsMachineText = @'
switch (Tags("PlcToHmi_Sts_MachineState").Read()) {
  case 0: return "DỪNG";
  case 1: return "ĐANG CHẠY";
  case 2: return "DỪNG SAU VẬT NÀY";
  case 3: return "HOÀN TẤT MẺ";
  case 4: return "LỖI " + Tags("PlcToHmi_Sts_FaultCode").Read();
  default: return "?";
}
'@
$JsMachineColor = "switch (Tags(`"PlcToHmi_Sts_MachineState`").Read()) { case 1: return $(JsColor $C.Run); case 2: return $(JsColor $C.Warn); case 3: return $(JsColor $C.Short); case 4: return $(JsColor $C.Fault); default: return $(JsColor $C.Off); }"
$JsStepText = @'
var s = Tags("PlcToHmi_Sts_Step").Read();
var t = {0: "Chờ vật", 1: "Đang đo chiều cao", 2: "Đưa lên bàn xoay", 4: "Xuất thẳng (loại)", 5: "Xoay 90°", 6: "Xuất cửa bên", 7: "Trả bàn về 0°", 99: "Dừng do lỗi"};
return "Bước " + s + ": " + (t[s] !== undefined ? t[s] : "?");
'@
$JsClassText = @'
var c = Tags("PlcToHmi_Sts_BoxClass").Read();
if (c === 1) return "Ngắn → cửa trên";
if (c === 2) return "Cao → cửa dưới";
return "Loại → đi thẳng";
'@
$JsClassColor = "var c = Tags(`"PlcToHmi_Sts_BoxClass`").Read(); return c === 1 ? $(JsColor $C.Short) : (c === 2 ? $(JsColor $C.Tall) : $(JsColor $C.Reject));"
$JsFaultText = @'
if (!Tags("PlcToHmi_Sts_FaultActive").Read()) return "Không có lỗi";
switch (Tags("PlcToHmi_Sts_FaultCode").Read()) {
  case 101: return "101 · Thùng không tới Back Limit trên bàn xoay";
  case 102: return "102 · Bàn xoay không tới 90°";
  case 103: return "103 · Bàn xoay không về 0°";
  case 104: return "104 · Vật kẹt tại cảm biến chiều cao";
  default: return "Lỗi " + Tags("PlcToHmi_Sts_FaultCode").Read();
}
'@
$JsFaultHelp = @'
if (!Tags("PlcToHmi_Sts_FaultActive").Read()) return "Trạm hoạt động bình thường.";
switch (Tags("PlcToHmi_Sts_FaultCode").Read()) {
  case 101: return "Kiểm tra hướng con lăn bàn xoay (Roll) và cảm biến Back Limit %I0.0.";
  case 102: return "So sánh lệnh Turn %Q0.2 với Limit 90 %I0.1, kiểm tra ánh xạ trong Factory I/O.";
  case 103: return "Kiểm tra Limit 0 %I0.2 và vị trí bàn xoay.";
  case 104: return "Kiểm tra vật trong vùng mảng quang, băng tải 6m và băng tải 2m 0.";
  default: return "Xem Watch table: DB_HMI_IF, Block_1_DB.";
}
'@
$JsLinkText = @'
if (Tags("HMI_PlcHbAge").Read() >= 3) return "Kết nối PLC: MẤT (107)";
return Tags("PlcToHmi_Sts_HmiLinkOk").Read() ? "Kết nối HMI ↔ PLC: tốt" : "PLC chưa thấy nhịp tim HMI (107)";
'@
$JsLinkColor = "return (Tags(`"HMI_PlcHbAge`").Read() < 3 && Tags(`"PlcToHmi_Sts_HmiLinkOk`").Read()) ? $(JsColor $C.Run) : $(JsColor $C.Fault);"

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
function Add-CmdButton($screen, $name, $l, $t, $w, $h, $text, [int]$code, [string]$cond, [string]$pre = '', $size = 21) {
    $b = Add-Button $screen $name $l $t $w $h $text (Js-Send $code $pre) $true $size
    Add-ScriptDyn $b 'Enabled' "var ms = Tags(`"PlcToHmi_Sts_MachineState`").Read(); var md = Tags(`"PlcToHmi_Sts_Mode`").Read(); return ($JsCanSend) && ($cond);" $CanSendTags
    return $b
}

function Add-Feedback($screen, $name, $l, $t, $w, $h, $size = 15) {
    $f = Add-Label $screen $name $l $t $w $h '' $size
    Add-ScriptDyn $f 'Text' $JsFeedback $FeedbackTags
    Add-ScriptDyn $f 'ForeColor' $JsFeedbackColor @('PlcToHmi_Ack_Result', 'HMI_PlcHbAge', 'HMI_PendAge')
}

function Add-Input($screen, $name, $l, $t, $w, $h, $tag, $size = 18) {
    $io = Add-Item $screen 'Widgets.HmiIOField' $name $l $t $w $h
    Try-Set $io 'IOFieldType' (Get-EnumValue 'HmiIOFieldType' 'InputOutput')
    Set-Font $io $size
    Set-Align $io 'Right'
    Add-TagDyn $io 'ProcessValue' $tag
    # Parameters can only be edited while the machine is stopped / complete
    Add-ScriptDyn $io 'Enabled' 'var ms = Tags("PlcToHmi_Sts_MachineState").Read(); return ms === 0 || ms === 3;' @('PlcToHmi_Sts_MachineState')
    return $io
}

$CondStopped = '(ms === 0 || ms === 3)'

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
    [void](Add-Label $s 'Text_3' 888 0 180 50 'User: Admin' 20 $false $C.Text 'Center')
    [void](Add-Label $s 'Text_4' 1080 0 95 50 'Thời gian:' 16)
    $clk = Add-Item $s 'Widgets.HmiClock' 'Clock_1' 1177 0 103 50
    Try-Set $clk 'StyleItemClass' 'HmiDigitalClock'
    Try-Set $clk 'ShowSeconds' $true
    Try-Set $clk 'BackColor' (To-Color '#808080')

    # Fixed status bar: run/stop state and commands visible on every page
    [void](Add-Rect $s 'StatusBar_BG' 0 50 1280 50 '#D5D9DE' $C.HeaderBorder 2)
    $badge = Add-Rect $s 'Sts_Badge' 8 55 280 40 $C.Off $C.PanelBorder 2
    Add-ScriptDyn $badge 'BackColor' $JsMachineColor @('PlcToHmi_Sts_MachineState')
    $bt = Add-Label $s 'Sts_BadgeText' 8 55 280 40 '' 20 $true $C.White 'Center'
    Add-ScriptDyn $bt 'Text' $JsMachineText @('PlcToHmi_Sts_MachineState', 'PlcToHmi_Sts_FaultCode')
    $st = Add-Label $s 'Sts_Step' 300 52 400 24 '' 15
    Add-ScriptDyn $st 'Text' $JsStepText @('PlcToHmi_Sts_Step')
    Add-Feedback $s 'Sts_Feedback' 300 75 400 24 13
    $cn = Add-Label $s 'Sts_Counts' 705 55 195 40 '' 14
    Add-ScriptDyn $cn 'Text' 'return "Cao " + Tags("PlcToHmi_Cnt_Tall").Read() + " · Thấp " + Tags("PlcToHmi_Cnt_Short").Read() + " · Loại " + Tags("PlcToHmi_Cnt_Reject").Read();' @('PlcToHmi_Cnt_Tall', 'PlcToHmi_Cnt_Short', 'PlcToHmi_Cnt_Reject')
    [void](Add-CmdButton $s 'Btn_Bar_Start' 905 55 100 40 'Khởi động' 1 'ms === 0' '' 15)
    [void](Add-CmdButton $s 'Btn_Bar_Stop' 1010 55 100 40 'Dừng' 2 'ms === 1' '' 15)
    [void](Add-CmdButton $s 'Btn_Bar_Reset' 1115 55 90 40 'Đặt lại' 3 '(ms === 4 || ms === 3)' '' 15)
    $ll = New-ScreenItem $s 'Shapes.HmiCircle' 'Sts_LinkLamp'
    $ll.SetAttribute('CenterX', [int]1225); $ll.SetAttribute('CenterY', [int]75); $ll.SetAttribute('Radius', [uint32]10)
    $ll.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
    # Hb_Plc in the trigger list keeps it subscribed, so the heartbeat timer reads fresh values
    Add-ScriptDyn $ll 'BackColor' $JsLinkColor @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk', 'PlcToHmi_Hb_Plc')
    [void](Add-Label $s 'Sts_LinkText' 1238 55 40 40 'PLC' 14 $true)

    [void](Add-Item $s 'Controls.HmiAlarmLineControl' 'Alarm line_1' 0 100 1280 36)

    [void](Add-Rect $s 'Rectangle_1' 0 136 160 62 $C.Screen $C.PanelBorder 3)
    [void](Add-Label $s 'Text_5' 0 136 160 62 'Bảng điều hướng' 18 $false $C.Text 'Center')
    $nav = @(
        @('Btn_Nav_Overview', 215, 'TỔNG QUAN',  $PAGES.Overview),
        @('Btn_Nav_Control',  300, 'ĐIỀU KHIỂN', $PAGES.Control),
        @('Btn_Nav_Trends',   385, 'ĐỒ THỊ',     $PAGES.Trends),
        @('Btn_Nav_Alarms',   470, 'CẢNH BÁO',   $PAGES.Alarms),
        @('Btn_Nav_Settings', 555, 'CÀI ĐẶT',    $PAGES.Settings)
    )
    foreach ($n in $nav) {
        # ChangeScreen into the screen window (must be the last call of the event)
        [void](Add-Button $s $n[0] 0 $n[1] 160 53 $n[2] "HMIRuntime.UI.SysFct.ChangeScreen(`"$($n[3])`", `"$WIN`");" $true 20)
    }

    $w = Add-Item $s 'Screens.HmiScreenWindow' $WIN 160 136 1120 664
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
    [void](Add-Label $s 'Txt_Straight' 60 (310 + $dy) 180 26 'Thẳng – LOẠI' 15 $false $C.Text 'Center')
    [void](Add-Label $s 'Txt_Top' 335 (95 + $dy) 220 26 'Cửa trên – NGẮN' 15)
    [void](Add-Label $s 'Txt_Bottom' 335 (445 + $dy) 220 26 'Cửa dưới – CAO' 15)
    [void](Add-Label $s 'Txt_Feed' 360 (310 + $dy) 170 26 'Băng 2m 0' 15 $false $C.Text 'Center')
    [void](Add-Label $s 'Txt_Light' 480 (195 + $dy) 110 26 'Mảng quang' 15 $false $C.Text 'Center')
    [void](Add-Label $s 'Txt_Infeed' 538 (310 + $dy) 480 26 'Băng 6m' 15 $false $C.Text 'Center')
    [void](Add-Label $s 'Txt_Turntable' 150 (345 + $dy) 110 26 'Bàn xoay' 15)

    # Item marker: position by step, colour by class
    $box = Add-Rect $s 'Item_Marker' 545 (265 + $dy) 30 30 $C.Reject '#263238' 2
    $posL = @'
var s = Tags("PlcToHmi_Sts_Step").Read();
if (s === 1) return 545;
if (s === 2 || s === 5 || s === 6) return 285;
if (s === 4) return 120;
return 545;
'@
    $posT = @"
var s = Tags("PlcToHmi_Sts_Step").Read(), c = Tags("PlcToHmi_Sts_BoxClass").Read();
if (s === 6) return (c === 1) ? $(120 + $dy) : $(410 + $dy);
return $(265 + $dy);
"@
    Add-ScriptDyn $box 'Left' $posL @('PlcToHmi_Sts_Step')
    Add-ScriptDyn $box 'Top' $posT @('PlcToHmi_Sts_Step', 'PlcToHmi_Sts_BoxClass')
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
    $cl = Add-Label $s 'Txt_Class' 740 (458 + $dy) 360 34 '' 17 $true
    Add-ScriptDyn $cl 'Text' $JsClassText @('PlcToHmi_Sts_BoxClass')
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
    Add-ScriptDyn $lamp 'BackColor' $JsMachineColor @('PlcToHmi_Sts_MachineState')
    $mt = Add-Label $s 'Txt_Machine' 70 70 320 44 '' 22 $true
    Add-ScriptDyn $mt 'Text' $JsMachineText @('PlcToHmi_Sts_MachineState', 'PlcToHmi_Sts_FaultCode')
    $stp = Add-Label $s 'Txt_Step' 20 116 370 36 '' 17
    Add-ScriptDyn $stp 'Text' $JsStepText @('PlcToHmi_Sts_Step')
    $lk = Add-Label $s 'Txt_Link' 20 154 370 36 '' 15
    Add-ScriptDyn $lk 'Text' $JsLinkText @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')
    Add-ScriptDyn $lk 'ForeColor' $JsLinkColor @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')

    Add-Panel $s 'Values' 401 0 719 200 'Giá trị hiện tại' 60
    [void](Add-Label $s 'Lbl_CntTall'   418 72 190 44 'Số thùng cao' 20)
    [void](Add-Output $s 'IO_CntTall'   610 72 130 44 'PlcToHmi_Cnt_Tall')
    [void](Add-Label $s 'Lbl_CntShort'  418 130 190 44 'Số thùng thấp' 20)
    [void](Add-Output $s 'IO_CntShort'  610 130 130 44 'PlcToHmi_Cnt_Short')
    [void](Add-Label $s 'Lbl_CntReject' 770 72 160 44 'Thùng loại' 20)
    [void](Add-Output $s 'IO_CntReject' 940 72 160 44 'PlcToHmi_Cnt_Reject')
    [void](Add-Label $s 'Lbl_CntTotal'  770 130 160 44 'Tổng' 20)
    [void](Add-Output $s 'IO_CntTotal'  940 130 160 44 'PlcToHmi_Cnt_Total')

    Add-Panel $s 'Process' 0 200 1120 464 'Sơ đồ quy trình' 50
    Add-ProcessDiagram $s 172
    [void](Add-Note $s 'Note_Legend' 620 255 490 44 'Thùng: vàng = đang đo, xanh dương = ngắn, cam = cao, xám = loại. Băng tải xanh lá = đang chạy.' 13)
}

# ---------------------------------------------------------------- 02 ĐIỀU KHIỂN
function Build-PageControl($hmi) {
    Write-Host "$($PAGES.Control)..."
    $s = New-ContentScreen $hmi $PAGES.Control

    Add-Panel $s 'Machine' 0 0 560 260 'Điều khiển máy' 60
    [void](Add-CmdButton $s 'Btn_Start' 30 80 240 60 'Khởi động' 1 'ms === 0' '' 22)
    [void](Add-CmdButton $s 'Btn_StopCycle' 290 80 240 60 'Dừng chu kỳ' 2 'ms === 1' '' 22)
    [void](Add-CmdButton $s 'Btn_Reset' 30 160 240 60 'Đặt lại' 3 '(ms === 4 || ms === 3)' '' 22)
    [void](Add-Note $s 'Note_Machine' 290 155 260 100 'Dừng chu kỳ: thùng đang xử lý chạy xong rồi dừng. Đặt lại: chỉ khi lỗi / hoàn tất mẻ, trạm về DỪNG.' 13)

    Add-Panel $s 'Mode' 560 0 560 260 'Chọn chế độ' 60
    [void](Add-CmdButton $s 'Btn_Auto' 590 80 200 50 'Auto' 4 "$CondStopped && md !== 0" 'Tags("HmiToPlc_Par_Mode").Write(0);')
    [void](Add-CmdButton $s 'Btn_Manual' 590 150 200 50 'Manual' 4 "$CondStopped && md !== 1" 'Tags("HmiToPlc_Par_Mode").Write(1);')
    $mn = Add-Label $s 'Txt_ModeNow' 810 80 290 50 '' 20 $true
    Add-ScriptDyn $mn 'Text' 'return "Đang: " + (Tags("PlcToHmi_Sts_Mode").Read() === 1 ? "Thủ công" : "Tự động");' @('PlcToHmi_Sts_Mode')
    [void](Add-Note $s 'Note_Mode' 810 140 295 110 'Tự động: chạy liên tục. Thủ công: mỗi lần Khởi động chỉ xử lý 1 thùng. Đổi chế độ khi máy dừng.' 13)

    Add-Panel $s 'Target' 0 260 1120 200 'Mục tiêu mẻ (0 = không giới hạn)' 50
    [void](Add-Label $s 'Hdr_Set' 230 312 140 24 'Nhập' 14 $true $C.Text 'Center')
    [void](Add-Label $s 'Hdr_Act' 390 312 120 24 'Đang dùng' 14 $true $C.Text 'Center')
    [void](Add-Label $s 'Hdr_Cnt' 530 312 120 24 'Đã đếm' 14 $true $C.Text 'Center')
    [void](Add-Label $s 'Lbl_TargetTall' 20 338 200 40 'Số thùng cao' 20)
    [void](Add-Input $s 'IO_TargetTall' 230 338 140 40 'HmiToPlc_Par_TargetTall')
    [void](Add-Output $s 'IO_ActTall' 390 338 120 40 'PlcToHmi_Act_TargetTall' 18)
    [void](Add-Output $s 'IO_CntTall' 530 338 120 40 'PlcToHmi_Cnt_Tall' 18)
    [void](Add-Label $s 'Lbl_TargetShort' 20 388 200 40 'Số thùng thấp' 20)
    [void](Add-Input $s 'IO_TargetShort' 230 388 140 40 'HmiToPlc_Par_TargetShort')
    [void](Add-Output $s 'IO_ActShort' 390 388 120 40 'PlcToHmi_Act_TargetShort' 18)
    [void](Add-Output $s 'IO_CntShort' 530 388 120 40 'PlcToHmi_Cnt_Short' 18)
    [void](Add-CmdButton $s 'Btn_Send' 700 338 200 42 'Gửi mục tiêu' 5 $CondStopped '' 18)
    [void](Add-CmdButton $s 'Btn_ResetCnt' 700 388 200 42 'Xóa bộ đếm' 6 $CondStopped '' 18)
    Add-Feedback $s 'Txt_Feedback' 20 432 1080 24 13

    Add-Panel $s 'Devices' 0 460 1120 204 'Trạng thái thiết bị' 45
    $lamps = @(
        @(15, 525, 'Conv6m', 'Băng 6m'), @(200, 525, 'Conv0', 'Băng 2m 0'), @(385, 525, 'Conv1', 'Băng 2m 1'),
        @(570, 525, 'Conv2', 'Băng 2m 2'), @(755, 525, 'Conv3', 'Băng 2m 3'), @(940, 525, 'Turn', 'Xoay 90°'),
        @(15, 580, 'Roll_Minus', 'Roll (−)'), @(200, 580, 'Roll_Plus', 'Roll (+)'), @(385, 580, 'Back_Limit', 'Back Limit'),
        @(570, 580, 'Limit_0', 'Limit 0°'), @(755, 580, 'Limit_90', 'Limit 90°')
    )
    foreach ($l in $lamps) { Add-Lamp $s "Dev_$($l[2])" $l[0] $l[1] $l[2] $l[3] $C.Run $C.Off 150 }
    Add-Lamp $s 'Dev_Fault' 940 580 'PlcToHmi_Sts_FaultActive' 'Lỗi' $C.Fault $C.Off 150
}

# ---------------------------------------------------------------- 03 ĐỒ THỊ
function Build-PageTrends($hmi) {
    Write-Host "$($PAGES.Trends)..."
    $s = New-ContentScreen $hmi $PAGES.Trends

    Add-Panel $s 'Trend' 0 0 1120 664 'Đồ thị cảm biến chiều cao' 50
    [void](Add-Label $s 'Lbl_Live' 20 60 200 36 'Cảm biến (trực tiếp)' 17)
    [void](Add-Output $s 'IO_Live' 225 60 110 36 'PlcToHmi_Sts_HeightRaw' 17)
    [void](Add-Label $s 'Lbl_Peak' 360 60 140 36 'Giá trị đỉnh' 17)
    [void](Add-Output $s 'IO_Peak' 505 60 110 36 'PlcToHmi_Sts_HeightPeak' 17)
    [void](Add-Label $s 'Lbl_Class' 640 60 110 36 'Phân loại' 17)
    $cl = Add-Label $s 'Txt_Class' 750 60 355 36 '' 17 $true
    Add-ScriptDyn $cl 'Text' $JsClassText @('PlcToHmi_Sts_BoxClass')
    Add-ScriptDyn $cl 'ForeColor' $JsClassColor @('PlcToHmi_Sts_BoxClass')

    $tc = Add-Item $s 'Controls.HmiTrendControl' 'Trend control_1' 10 105 1100 549
    Try-Set $tc 'WindowFlags' (Get-EnumValue 'HmiWindowFlag' 'None')
    try {
        $tr = $tc.TrendAreas[0].Trends[0]
        $tr.GetAttribute('DataSourceY').SetAttribute('Source', 'PlcToHmi_Sts_HeightRaw')
        $tr.SetAttribute('LineColor', (To-Color $C.Short))
        $tr.SetAttribute('LineWidth', [byte]2)
        foreach ($i in $tr.GetAttribute('DisplayName').Items) { $i.Text = '<body><p>Cảm biến chiều cao</p></body>' }
    } catch { Write-Host "   (warn) trend not configured: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------- 04 CẢNH BÁO
function Build-PageAlarms($hmi) {
    Write-Host "$($PAGES.Alarms)..."
    $s = New-ContentScreen $hmi $PAGES.Alarms

    Add-Panel $s 'Fault' 0 0 1120 357 'Tình trạng lỗi' 57
    $circ = New-ScreenItem $s 'Shapes.HmiCircle' 'Lamp_Fault'
    $circ.SetAttribute('CenterX', [int]45); $circ.SetAttribute('CenterY', [int]100); $circ.SetAttribute('Radius', [uint32]20)
    $circ.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
    Add-ScriptDyn $circ 'BackColor' "return Tags(`"PlcToHmi_Sts_FaultActive`").Read() ? $(JsColor $C.Fault) : $(JsColor $C.Run);" @('PlcToHmi_Sts_FaultActive')
    $ft = Add-Label $s 'Txt_Fault' 80 78 1020 46 '' 24 $true
    Add-ScriptDyn $ft 'Text' $JsFaultText @('PlcToHmi_Sts_FaultActive', 'PlcToHmi_Sts_FaultCode')
    Add-ScriptDyn $ft 'ForeColor' "return Tags(`"PlcToHmi_Sts_FaultActive`").Read() ? $(JsColor $C.Fault) : $(JsColor $C.Run);" @('PlcToHmi_Sts_FaultActive')
    [void](Add-Label $s 'Lbl_Help' 25 135 220 36 'Hướng xử lý:' 18 $true)
    $fh = Add-Label $s 'Txt_Help' 245 135 860 36 '' 18
    Add-ScriptDyn $fh 'Text' $JsFaultHelp @('PlcToHmi_Sts_FaultActive', 'PlcToHmi_Sts_FaultCode')
    [void](Add-Label $s 'Lbl_Code' 25 185 120 36 'Mã lỗi:' 18)
    [void](Add-Output $s 'IO_Code' 150 185 90 36 'PlcToHmi_Sts_FaultCode' 18)
    $lk = Add-Label $s 'Txt_Link' 280 185 820 36 '' 17
    Add-ScriptDyn $lk 'Text' $JsLinkText @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')
    Add-ScriptDyn $lk 'ForeColor' $JsLinkColor @('HMI_PlcHbAge', 'PlcToHmi_Sts_HmiLinkOk')
    [void](Add-CmdButton $s 'Btn_Reset' 25 236 200 44 'Đặt lại' 3 '(ms === 4 || ms === 3)')
    Add-Feedback $s 'Txt_Feedback' 240 241 860 34 15
    [void](Add-Note $s 'Note_Reset' 25 290 1080 60 'Xử lý nguyên nhân và xóa vật kẹt trước, rồi bấm Đặt lại. Sau khi đặt lại trạm ở trạng thái DỪNG; bấm Khởi động để chạy tiếp.' 15)

    $ac = Add-Item $s 'Controls.HmiAlarmControl' 'Alarm control_1' 0 357 1120 307
    Try-Set $ac 'WindowFlags' (Get-EnumValue 'HmiWindowFlag' 'None')
}

# ---------------------------------------------------------------- 05 CÀI ĐẶT
function Build-PageSettings($hmi) {
    Write-Host "$($PAGES.Settings)..."
    $s = New-ContentScreen $hmi $PAGES.Settings

    Add-Panel $s 'Params' 0 0 420 664 'Thông số phân loại' 56
    [void](Add-Label $s 'Hdr_ParSet' 185 62 100 26 'Nhập' 14 $true $C.Text 'Center')
    [void](Add-Label $s 'Hdr_ParAct' 295 62 105 26 'Đang dùng' 14 $true $C.Text 'Center')
    [void](Add-Label $s 'Lbl_Pallet' 15 92 165 40 'PALLET_HEIGHT' 16)
    [void](Add-Input $s 'IO_SetPallet' 185 92 100 40 'HmiToPlc_Par_PalletHeight' 17)
    [void](Add-Output $s 'IO_ActPallet' 295 92 105 40 'PlcToHmi_Act_PalletHeight' 17)
    [void](Add-Label $s 'Lbl_Short' 15 142 165 40 'SHORT_MAX' 16)
    [void](Add-Input $s 'IO_SetShort' 185 142 100 40 'HmiToPlc_Par_ShortMax' 17)
    [void](Add-Output $s 'IO_ActShort' 295 142 105 40 'PlcToHmi_Act_ShortMax' 17)
    [void](Add-Label $s 'Lbl_Tall' 15 192 165 40 'TALL_MAX' 16)
    [void](Add-Input $s 'IO_SetTall' 185 192 100 40 'HmiToPlc_Par_TallMax' 17)
    [void](Add-Output $s 'IO_ActTall' 295 192 105 40 'PlcToHmi_Act_TallMax' 17)
    [void](Add-CmdButton $s 'Btn_ApplyParams' 15 250 385 44 'Gửi thông số' 7 $CondStopped)
    Add-Feedback $s 'Txt_Feedback' 15 300 390 30 13
    [void](Add-Note $s 'Note_Params' 15 340 390 315 'Chiều cao thùng = giá trị đỉnh − PALLET_HEIGHT. ≤ 0: loại (đi thẳng). ≤ SHORT_MAX: ngắn (cửa trên). ≤ TALL_MAX: cao (cửa dưới). Lớn hơn: loại. Đo thực tế: pallet ≈ 128, thùng nhỏ ≈ 224, thùng lớn = 240. Chỉ sửa được khi máy dừng; PLC kiểm tra giá trị và trả kết quả.' 14)

    Add-Panel $s 'List' 420 0 700 664 'Danh sách I/O' 56
    [void](Add-Label $s 'Hdr_Name' 440 64 330 36 'Thiết bị' 18 $true)
    [void](Add-Label $s 'Hdr_Addr' 800 64 140 36 'Địa chỉ' 18 $true)
    [void](Add-Label $s 'Hdr_State' 960 64 140 36 'Trạng thái' 18 $true)
    $rows = @(
        @('Height_Sensor', 'Cảm biến chiều cao (Light Array)', '%ID30'),
        @('Back_Limit', 'Bàn xoay – Back Limit', '%I0.0'), @('Limit_90', 'Bàn xoay – Limit 90°', '%I0.1'),
        @('Limit_0', 'Bàn xoay – Limit 0°', '%I0.2'), @('Roll_Minus', 'Bàn xoay – Roll (−)', '%Q0.0'),
        @('Roll_Plus', 'Bàn xoay – Roll (+)', '%Q0.1'), @('Turn', 'Bàn xoay – Xoay', '%Q0.2'),
        @('Conv0', 'Băng 2m 0 – cấp bàn xoay', '%Q0.5'), @('Conv1', 'Băng 2m 1 – thẳng (loại)', '%Q0.6'),
        @('Conv2', 'Băng 2m 2 – cửa trên', '%Q0.7'), @('Conv3', 'Băng 2m 3 – cửa dưới', '%Q1.0'),
        @('Conv6m', 'Băng 6m – từ máy cấp', '%Q1.1'), @('PlcToHmi_Sts_FaultActive', 'Lỗi trạm', 'DB_HMI_IF')
    )
    $y = 108; $i = 0
    foreach ($r in $rows) {
        [void](Add-Label $s "Row_Name_$i" 440 $y 350 36 $r[1] 17)
        [void](Add-Label $s "Row_Addr_$i" 800 $y 150 36 $r[2] 17)
        if ($r[0] -eq 'Height_Sensor') {
            [void](Add-Output $s "Row_Val_$i" 960 ($y + 2) 120 32 $r[0] 17)
        } else {
            $on = if ($r[0] -like '*Fault*') { $C.Fault } else { $C.Run }
            $circ = New-ScreenItem $s 'Shapes.HmiCircle' "Row_Lamp_$i"
            $circ.SetAttribute('CenterX', [int]980); $circ.SetAttribute('CenterY', [int]($y + 18)); $circ.SetAttribute('Radius', [uint32]12)
            $circ.SetAttribute('BackColor', (To-Color $C.Off)); $circ.SetAttribute('BorderColor', (To-Color $C.PanelBorder))
            Add-ScriptDyn $circ 'BackColor' "return Tags(`"$($r[0])`").Read() ? $(JsColor $on) : $(JsColor $C.Off);" @($r[0])
            $tx = Add-Label $s "Row_Txt_$i" 1005 $y 100 36 '' 16
            Add-ScriptDyn $tx 'Text' "return Tags(`"$($r[0])`").Read() ? `"ON`" : `"OFF`";" @($r[0])
        }
        $y += 42; $i++
    }
}

# ---------------------------------------------------------------- main
$tia = Connect-Tia
try {
    $hmi = (Get-HmiSoftware $tia.Projects[0]).Software
    # Remove pages of earlier layouts, then this layout's pages (rebuilt below)
    foreach ($old in @('Tổng quan', 'Khu vực', 'Chi tiết', 'Chẩn đoán') + @($PAGES.Values)) {
        $o = $hmi.Screens.Find($old); if ($o) { $o.Delete() }
    }
    $f = $hmi.Screens.Find($FRAME); if ($f) { while ($f.ScreenItems.Count -gt 0) { $f.ScreenItems[0].Delete() } }
    Build-Tags $hmi
    Build-Alarms $hmi
    Build-PageOverview $hmi
    Build-PageControl $hmi
    Build-PageTrends $hmi
    Build-PageAlarms $hmi
    Build-PageSettings $hmi
    Build-Frame $hmi
    Write-Host 'DONE. Save the project in TIA (Ctrl+S), then compile the HMI.'
}
finally { $tia.Dispose() }
