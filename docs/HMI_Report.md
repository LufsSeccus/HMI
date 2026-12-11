# Height Sorting Station – HMI description and build guide (Nhóm 10)

This document has two parts:

1. **How the HMI works**: screen structure, every page, and how the HMI talks to the PLC.
2. **Step by step**: how to build the whole project (Factory I/O scene, PLC, HMI) from scratch.

Hardware/software: TIA Portal V21, S7-1200 CPU 1214C DC/DC/DC simulated in S7-PLCSIM V21,
WinCC Unified V21 on an MTP1000 Unified Comfort panel (1280 × 800), Factory I/O.

---

# Part 1 – How the HMI works

## 1.1 Screen structure

The HMI follows the layout from the course slides: **one fixed frame screen** with a
**screen window** in which the content pages are swapped.

```
┌──────────────────────────────────────────────────────────────────────────┐ 0
│ Header: TRẠM PHÂN LOẠI THEO CHIỀU CAO │ Chế độ │ User │ Thời gian        │
├──────────────────────────────────────────────────────────────────────────┤ 50
│ Status bar: [state badge] step / PLC answer │ counters │ Start Stop Reset ● PLC
├──────────────────────────────────────────────────────────────────────────┤ 100
│ Alarm line (newest active alarm)                                         │
├────────────┬─────────────────────────────────────────────────────────────┤ 136
│ Bảng điều  │                                                             │
│ hướng      │                                                             │
│ TỔNG QUAN  │          Screen window_1  (1120 × 664)                      │
│ ĐIỀU KHIỂN │          shows one of the 5 content pages                   │
│ ĐỒ THỊ     │                                                             │
│ CẢNH BÁO   │                                                             │
│ CÀI ĐẶT    │                                                             │
└────────────┴─────────────────────────────────────────────────────────────┘ 800
  0          160                                                         1280
```

| Area | Position (px) | Purpose |
|---|---|---|
| Header | y 0–50 | Station title, current mode (Tự động / Thủ công), logged-in user, clock |
| Status bar | y 50–100 | Always-visible machine state and the three main commands |
| Alarm line | y 100–136 | The newest active alarm, visible on every page |
| Navigation | x 0–160 | Five buttons; each runs `HMIRuntime.UI.SysFct.ChangeScreen(page, "Screen window_1")` |
| Screen window | x 160, y 136, 1120 × 664 | Displays the selected page |

Because the header, status bar and alarm line belong to the frame and not to the pages, the
operator can **always** see whether the machine runs, whether there is an alarm and whether
the PLC link is alive, and can always Start / Stop / Reset, whatever page is open.

### Status bar in detail

| Element | Meaning |
|---|---|
| State badge | Text + colour from `Sts_MachineState`: grey **DỪNG** (stopped), green **ĐANG CHẠY** (running), yellow **DỪNG SAU VẬT NÀY** (stopping after current item), blue **HOÀN TẤT MẺ** (batch complete), red **LỖI 10x** (fault + code) |
| Step line | Current sequence step, e.g. "Bước 1: Đang đo chiều cao" |
| Feedback line | PLC answer to the last command: "Khởi động: PLC đã nhận", "bị từ chối (sai trạng thái máy)", "Đang chờ PLC phản hồi…", "108 · PLC chưa phản hồi lệnh", "107 · Mất kết nối PLC" |
| Counters | Tall · Short · Reject counts |
| Khởi động / Dừng / Đặt lại | Start / stop cycle / reset. Each is only **enabled** when the command is allowed (see 1.4) |
| PLC lamp | Green = heartbeats in both directions OK, red = link lost |

## 1.2 The five pages

### 01_Overview – TỔNG QUAN

| Panel | Contents |
|---|---|
| Trạng thái hệ thống | Machine state lamp and text, current step, link status (red text if the PLC heartbeat stops) |
| Giá trị hiện tại | Counters: tall boxes, short boxes, rejected boxes, total |
| Sơ đồ quy trình | Animated top view of the station: emitter → 6 m belt → light array → 2 m feed belt → turntable → three exits |

The process diagram is driven entirely by PLC tags:

* **Belts** turn green while their motor output (`Conv6m`, `Conv0` … `Conv3`) is ON.
* **Light array** bar turns yellow while the sensor reads a value > 0.
* **Turntable** rotates 90° on screen when `Turn` is ON.
* **Item marker** (square) moves with the sequence step: at the light array while measuring,
  on the turntable during transfer/turning, then at the straight, top or bottom exit.
  Colour: yellow while measuring, blue = short, orange = tall, grey = reject.
* **Measured values**: live sensor value, peak value, box height (= peak − pallet) and the class.

### 02_Control – ĐIỀU KHIỂN

| Panel | Contents |
|---|---|
| Điều khiển máy | Large **Khởi động**, **Dừng chu kỳ**, **Đặt lại** buttons with a short explanation |
| Chọn chế độ | **Auto** (runs continuously) / **Manual** (one box per Start). Only changeable while stopped |
| Mục tiêu mẻ | Batch targets for tall and short boxes (0 = no limit). Three columns: **Nhập** (value typed by the operator, `Par_*`), **Đang dùng** (value the PLC accepted, `Act_*`), **Đã đếm** (counted). Buttons **Gửi mục tiêu** (send targets) and **Xóa bộ đếm** (reset counters) |
| Trạng thái thiết bị | 12 lamps: 6 m belt, 2 m belts 0–3, turn, roll (−)/(+), back limit, limit 0°, limit 90°, fault |

When a target is reached the machine stops by itself in state **HOÀN TẤT MẺ**; Đặt lại returns it to DỪNG.

### 03_Trends – ĐỒ THỊ

* Live sensor value, peak value and class at the top.
* Full-size trend control of `PlcToHmi_Sts_HeightRaw`: every box appears as a step (pallet
  edge ≈ 128, then the box ≈ 224 for short or 240 for tall). This makes the classification
  thresholds easy to check and explain.

### 04_Alarms – CẢNH BÁO

| Panel | Contents |
|---|---|
| Tình trạng lỗi | Fault lamp, fault text, **how to fix it** (hướng xử lý), fault code, link status, **Đặt lại** button with PLC feedback |
| Alarm control | Full WinCC alarm view: active alarms, acknowledge, history |

Alarms (discrete alarms, triggered by PLC bits in `DB_HMI_IF.PlcToHmi`):

| No. | Class | Text | Cause |
|---|---|---|---|
| 101 | Alarm | Thùng không tới Back Limit trên bàn xoay | Box did not reach the turntable back limit in time |
| 102 | Alarm | Bàn xoay không tới 90° | Turntable did not reach the 90° limit |
| 103 | Alarm | Bàn xoay không về 0° | Turntable did not return to 0° |
| 104 | Alarm | Vật kẹt tại cảm biến chiều cao | Item stuck in the light array for 15 s |
| 107 | Warning | PLC không nhận được nhịp tim HMI | PLC sees no HMI heartbeat for 5 s |
| – | Notification | Hoàn tất mẻ – đã đạt mục tiêu | Batch target reached |

### 05_Settings – CÀI ĐẶT

| Panel | Contents |
|---|---|
| Thông số phân loại | `PALLET_HEIGHT`, `SHORT_MAX`, `TALL_MAX`, each as **Nhập** (request) and **Đang dùng** (in use), plus **Gửi thông số**. The PLC validates the values and answers |
| Danh sách I/O | All 13 signals with name, address and live state (ON/OFF lamp or value) |

Classification rule shown on the page: `box height = peak − PALLET_HEIGHT`;
≤ 0 → reject (straight), ≤ `SHORT_MAX` → short (top exit), ≤ `TALL_MAX` → tall (bottom exit), larger → reject.

## 1.3 HMI ↔ PLC interface

All HMI data goes through one global DB, **`DB_HMI_IF`**, with two structs:

* `HmiToPlc` – written **only** by the HMI
* `PlcToHmi` – written **only** by the PLC

HMI tags carry the same name: `HmiToPlc_<member>` / `PlcToHmi_<member>`. Member prefixes
follow common industrial practice:

| Prefix | Meaning | Examples |
|---|---|---|
| `Hb_` | heartbeat | `Hb_Hmi`, `Hb_Plc` |
| `Cmd_` | command | `Cmd_Code`, `Cmd_ReqId` |
| `Par_` | parameter requested by the HMI | `Par_Mode`, `Par_TargetTall`, `Par_ShortMax` |
| `Ack_` | acknowledgement by the PLC | `Ack_ReqId`, `Ack_Code`, `Ack_Result` |
| `Act_` | value actually in use | `Act_TargetTall`, `Act_ShortMax` |
| `Sts_` | status | `Sts_MachineState`, `Sts_Step`, `Sts_HeightPeak` |
| `Cnt_` | counter | `Cnt_Tall`, `Cnt_Short`, `Cnt_Reject`, `Cnt_Total` |
| `Alm_` | alarm bit | `Alm_101_BackLimit` … `Alm_107_HmiLink` |

Every HMI transmission has a matching PLC answer:

| HMI → PLC | PLC → HMI |
|---|---|
| `Hb_Hmi` (+1 every second) | `Sts_HmiLinkOk` (5 s watchdog, alarm 107) |
| `Cmd_Code`, then `Cmd_ReqId` + 1 | `Ack_Code`, `Ack_Result`, then `Ack_ReqId` = `Cmd_ReqId` |
| `Par_Mode` + SET_MODE | `Sts_Mode` |
| `Par_TargetTall/Short` + APPLY_TARGETS | `Act_TargetTall/Short` |
| `Par_PalletHeight/ShortMax/TallMax` + APPLY_PARAMS | `Act_*` (validated) |
| (HMI watchdog on PLC heartbeat) | `Hb_Plc` (+1 every second); HMI shows lost link after 3 s |

## 1.4 Command handshake

A button never writes a motor bit directly. It sends a **numbered command request**:

1. The button is enabled only if no command is pending (`Ack_ReqId = Cmd_ReqId`), the PLC
   heartbeat is alive and the machine state allows the command.
2. On click the HMI writes the parameters (if any), then `Cmd_Code`, then **last** `Cmd_ReqId + 1`.
3. The PLC (`FB_Supervisor`) sees `Cmd_ReqId ≠ Ack_ReqId`, executes the command **once**,
   writes `Ack_Code` and `Ack_Result`, and **last** `Ack_ReqId := Cmd_ReqId`.
4. The HMI shows the result in the feedback line. If there is no answer within 3 s it shows 108.

| `Cmd_Code` | Command | Allowed in | Button |
|---|---|---|---|
| 1 | START | STOPPED | Khởi động |
| 2 | STOP_CYCLE (finish current item) | RUNNING | Dừng / Dừng chu kỳ |
| 3 | RESET (always back to STOPPED) | FAULT, COMPLETE | Đặt lại |
| 4 | SET_MODE (`Par_Mode` 0 Auto, 1 Manual) | STOPPED, COMPLETE | Auto / Manual |
| 5 | APPLY_TARGETS | STOPPED, COMPLETE | Gửi mục tiêu |
| 6 | RESET_COUNTERS | STOPPED, COMPLETE | Xóa bộ đếm |
| 7 | APPLY_PARAMS | STOPPED, COMPLETE | Gửi thông số |

`Ack_Result`: 1 accepted, 2 rejected (wrong machine state), 3 rejected (invalid value), 4 unknown command.
`Sts_MachineState`: 0 STOPPED, 1 RUNNING, 2 STOPPING, 3 COMPLETE, 4 FAULT.

Why this design:

* A command is executed exactly once even if the HMI writes several times or the network is slow.
* The operator always sees whether the PLC accepted or rejected the command, and why.
* The PLC stays in control: it checks the machine state and the values, the HMI only requests.
* The HMI is **not** a safety device. Losing it gives alarm 107 but does not stop the
  machine; emergency stop must be hard-wired.

## 1.5 Heartbeats

* **HMI → PLC:** a script started in the frame's *Loaded* event increments `Hb_Hmi` every
  second. The PLC raises alarm 107 (`Sts_HmiLinkOk = FALSE`) if the value has not changed for 5 s.
* **PLC → HMI:** `FB_Supervisor` increments `Hb_Plc` every second. The HMI counts how long it
  has not changed (`HMI_PlcHbAge`); at 3 s the PLC lamp turns red, the feedback line shows
  107 and all command buttons are disabled.

---

# Part 2 – Building the project step by step

## 2.1 Software

* TIA Portal V21 with STEP 7 and WinCC Unified (engineering)
* S7-PLCSIM V21
* **WinCC Unified Runtime V21** (*SIMATIC WinCC Unified PC*). Without it the HMI cannot be simulated
* Factory I/O (with a valid licence or the trial)
* Windows PowerShell 5.1 (part of Windows) for the HMI generator script

> When installing from an ISO: if setup asks for a reboot, mount the ISO again (double-click
> it) **before** clicking *Retry*. The installer continues from the same drive letter.

## 2.2 Factory I/O scene

1. Start Factory I/O → new empty scene (or open `Nhom10_Factoryio.factoryio` and skip to step 6).
2. Place the parts in a line:
   **Emitter → Belt Conveyor (6 m) → Light Array (emitter + receiver) across the 6 m belt →
   Belt Conveyor (2 m) 0 → Turntable → three exits: Belt (2 m) 1 straight, Belt (2 m) 2 and 3 to the sides → a Remover at the end of each exit belt.**
3. Emitter: base = **pallet**, parts = **small box** and **large box** only (medium box unticked).
4. Light array: set it to output a numeric **value** (height).
5. **Force ON** the Emitter and Removers 0–2 (right-click → Force). They are not PLC controlled.
6. **File → Drivers → Siemens S7-PLCSIM**, then map:

| Factory I/O | PLC address | PLC tag |
|---|---|---|
| Turntable 0 Back Limit | `%I0.0` | `Back_Limit` |
| Turntable 0 Limit 90 | `%I0.1` | `Limit_90` |
| Turntable 0 Limit 0 | `%I0.2` | `Limit_0` |
| Turntable 0 Roll (+) | `%Q0.0` | `Roll_Minus` (swapped on purpose in this scene) |
| Turntable 0 Roll (−) | `%Q0.1` | `Roll_Plus` |
| Turntable 0 Turn | `%Q0.2` | `Turn` |
| Belt Conveyor (2 m) 0 / 1 / 2 / 3 | `%Q0.5` / `%Q0.6` / `%Q0.7` / `%Q1.0` | `Conv0` … `Conv3` |
| Belt Conveyor (6 m) 0 | `%Q1.1` | `Conv6m` |
| Light Array Emitter 0 (Value) | `%ID30` | `Height_Sensor` (DInt) |

7. Save the scene.

## 2.3 PLC project

1. Open TIA Portal V21 → open the Factory I/O S7-1200 template project
   (`FactoryIO_Template_S7-1200_V20_V21.ap21`) or create a project with a **CPU 1214C DC/DC/DC**.
2. Project → Properties → Protection: tick **Support simulation during block compilation**.
3. **PLC tags** → create the tags of the table above (same names, addresses, types: Bool, `Height_Sensor` DInt).
4. **PLC_1 → External source files → Add new external file**:
   * `plc/Block_1.scl` – sorting sequence (FB `Block_1` + instance `Block_1_DB`)
   * `plc/HMI_Interface.scl` – `DB_HMI_IF`, `FB_Supervisor`, `Supervisor_DB`, FC `Sorting_Main`

   Right-click each → **Generate blocks from source** (first `Block_1`, then `HMI_Interface`).

   > TIA copies the source into the project. After editing a `.scl` file, delete the external
   > source entry, add it again and generate again; otherwise the old code is used.
   > Generating is only possible **offline**.
5. **Main [OB1]**: add one network that calls **`Sorting_Main`** (drag it from Program blocks
   onto the empty rung). OB1 must not call `Block_1` directly any more.
6. Right-click **PLC_1 → Compile → Hardware and software (rebuild all)** → 0 errors.

### What the PLC blocks do

| Block | Task |
|---|---|
| `Block_1` (FB) | State machine: FEED → MEASURE (keep the peak) → TRANSFER → EXIT_STRAIGHT, or TURNING → EXIT_SIDE → TURN_BACK; FAULT on timeouts. Outputs belts, rollers and turn |
| `FB_Supervisor` | HMI side: heartbeats, command handshake, modes, batch targets, counters, parameters, machine state and alarm bits |
| `Sorting_Main` (FC) | Calls `Supervisor_DB`, then `Block_1_DB` with `enable`/`reset` and thresholds from the supervisor, and copies the measured values into `DB_HMI_IF` |
| `DB_HMI_IF` | The interface DB (Part 1.3) |

## 2.4 HMI device and connection

1. **Add new device → HMI → SIMATIC Unified Comfort Panel → MTP1000 Unified Comfort** (1280 × 800).
   Untick the screen wizard if offered. The device is called `HMI_1`.
2. **Devices & networks** → Network view: drag from the HMI's PROFINET port to the PLC's
   PROFINET port. Give both an IP in the same subnet (PLC `192.168.0.1`, HMI e.g. `192.168.0.2`).
3. Click **Connections** → HMI connection: drag HMI_1 to PLC_1 → this creates `HMI_Connection_1`.
4. HMI_1 → **Runtime settings → Security**: set the transfer password if the compiler asks for one.
5. **Security settings → Users and roles**: create a user with an HMI administrator role (used to log in to the runtime).

## 2.5 Generating the HMI screens (TIA Openness)

The tags, alarms and all six screens are generated by `tools/build_hmi.ps1` so the
HMI can be rebuilt identically at any time. Manual changes to the screens are overwritten
on the next run. Change the script instead.

1. Add your Windows user to the local group **Siemens TIA Openness**
   (Computer Management → Local Users and Groups → Groups), then sign out and in again.
2. Open the project in TIA Portal (the PLC blocks from 2.3 must already exist).
3. In a terminal in the repository folder run:
   ```
   powershell.exe -ExecutionPolicy Bypass -File tools\build_hmi.ps1
   ```
4. TIA shows an Openness access prompt. Click **Yes to all** quickly (it times out).
5. The script prints `Tags… Alarms… 01_Overview … 05_Settings… Screen Window… DONE`.

What the script creates:

| Step | Result |
|---|---|
| Tags | 54 HMI tags: the 12 I/O tags, every `HmiToPlc_*` / `PlcToHmi_*` member, internal tags `HMI_PlcHbLast`, `HMI_PlcHbAge`, `HMI_PendAge` |
| Alarms | Discrete alarms 101–104, 107 and batch complete |
| Pages | `01_Overview` … `05_Settings` (1120 × 664) |
| Frame | `Screen Window` (1280 × 800): header, status bar, alarm line, navigation, screen window, heartbeat script in the *Loaded* event |

To build the same HMI by hand you would create these objects in the screen editor: rectangles
and texts for the panels, I/O fields bound to the tags, buttons with a *Click left mouse
button* script, script dynamizations (trigger: tags) for colours and texts, a screen
window, an alarm line, an alarm control and a trend control.

6. **Ctrl+S**, then right-click **HMI_1 → Compile → Software (rebuild all)** → 0 errors.

## 2.6 Running the simulation

Start the components in this order:

1. **PLC:** select **PLC_1** → **Start simulation** (Online → Simulation → Start). PLCSIM opens,
   the download dialog appears: interface **PLCSIM**, **Start search**, **Load**, tick
   **Start all** → **Finish**. The CPU goes to RUN.
2. **HMI:** select **HMI_1** → **Start simulation**. The browser opens
   `https://localhost/WebRH`; accept the certificate warning and log in.
   The PLC lamp in the status bar turns green within a few seconds.
3. **Factory I/O:** open the scene → **File → Drivers → Siemens S7-PLCSIM → Connect** → **Play**.
   Boxes appear on the 6 m belt and wait.
4. On the HMI press **Khởi động**.

## 2.7 Test procedure

| # | Action | Expected result |
|---|---|---|
| 1 | Open the HMI and wait 5 s | PLC lamp green, no alarm 107, clock running |
| 2 | **Khởi động** | Badge ĐANG CHẠY, feedback "Khởi động: PLC đã nhận", boxes are measured and sorted, counters and diagram update |
| 3 | Watch **ĐỒ THỊ** | One step per box: pallet ≈ 128, short ≈ 224, tall = 240 |
| 4 | **Dừng** | DỪNG SAU VẬT NÀY, then DỪNG when the current box has left |
| 5 | **ĐIỀU KHIỂN** → Manual → Khởi động | Exactly one box is sorted, then the machine stops |
| 6 | Auto, target Cao = 2 → Gửi mục tiêu → Khởi động | Stops after 2 tall boxes with HOÀN TẤT MẺ; Đặt lại → DỪNG |
| 7 | Pause Factory I/O while a box is on the turntable | Fault 101/102/103, alarm shown, CẢNH BÁO explains the fix; resume and press Đặt lại |
| 8 | Press a button in a wrong state | Button disabled, or feedback "bị từ chối" |
| 9 | Stop PLCSIM | HMI shows lost link (107) within about 3 s |

## 2.8 Troubleshooting

| Symptom | Cause / fix |
|---|---|
| HMI *Start simulation* greyed out | WinCC Unified Runtime V21 not installed |
| PLC lamp red / 107 although PLCSIM is in RUN | Monitor `DB_HMI_IF`: `Hb_Plc` and `Hb_Hmi` must both count every second; download the latest PLC program / recompile the HMI |
| SystemAlarm "Arbeitsspeicher …" | The PC is low on RAM; close other programs |
| Nothing moves | Machine is STOPPED: press Khởi động; check PLCSIM RUN and the Factory I/O driver |
| No boxes spawn | Emitter must be forced ON |
| Everything goes straight | Check `PALLET_HEIGHT` / `SHORT_MAX` against the peaks on the trend page |
| Short/tall leave on the wrong side | Invert `"Block_1_DB".TALL_ROLL_PLUS` |
| Openness "Security error / timed out" | Accept the access prompt in TIA in time |
