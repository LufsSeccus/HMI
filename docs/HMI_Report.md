# Height Sorting Station – HMI description and build guide (Nhóm 10)

This document has two parts:

1. **How the HMI works**: screen structure, every page, and how the HMI talks to the PLC.
2. **Step by step**: how to build the whole project (Factory I/O scene, PLC, HMI) from scratch.

Hardware/software: TIA Portal V21, S7-1200 CPU 1214C DC/DC/DC simulated in S7-PLCSIM V21,
WinCC Unified V21 on an MTP1000 Unified Comfort panel (1280 × 800), Factory I/O.

---

# Part 1 – How the HMI works

## 1.1 Screen structure

The HMI uses **one fixed frame screen** with a **screen window** in which the six content
pages are swapped. The navigation is on the right.

```
┌──────────────────────────────────────────────────────────────────────────┐ 0
│ Header: TRẠM PHÂN LOẠI THEO CHIỀU CAO │ Chế độ │ Người dùng │ Thời gian  │
├──────────────────────────────────────────────────────────────────────────┤ 50
│ Status bar: [state] step / PLC answer │ counters │ Khởi động Dừng DỪNG KHẨN Đặt lại ● PLC
├──────────────────────────────────────────────────────────────────────────┤ 100
│ Alarm line (newest active alarm)                                         │
├─────────────────────────────────────────────────────────────┬────────────┤ 136
│                                                             │ Bảng điều  │
│                                                             │ hướng      │
│          Screen window_1  (1120 × 664)                      │ TỔNG QUAN  │
│          shows one of the 5 content pages                   │ ĐIỀU KHIỂN │
│                                                             │ ĐỒ THỊ     │
│                                                             │ CẢNH BÁO   │
│                                                             │ CÔNG THỨC  │
│                                                             │ THÔNG TIN  │
└─────────────────────────────────────────────────────────────┴────────────┘ 800
  0                                                         1120         1280
```

| Area | Position (px) | Purpose |
|---|---|---|
| Header | y 0–50 | Station title, current mode (Tự động / Thủ công), user, clock |
| Status bar | y 50–100 | Always-visible machine state and the main commands, including the emergency stop |
| Alarm line | y 100–136 | The newest active alarm, visible on every page |
| Screen window | x 0, y 136, 1120 × 664 | Displays the selected page |
| Navigation | x 1120–1280 | Six buttons; each runs `HMIRuntime.UI.SysFct.ChangeScreen(page, "Screen window_1")` |

Because the header, status bar and alarm line belong to the frame and not to the pages, the
operator can **always** see whether the machine runs, whether there is an alarm and whether
the PLC link is alive, and can always start, stop, emergency-stop and reset, whatever page is open.

### Status bar in detail

| Element | Meaning |
|---|---|
| State badge | Text + colour from `Sts_MachineState` and `Sts_Mode`: grey **DỪNG** (stopped), teal **THỦ CÔNG** (manual mode), green **ĐANG CHẠY** (running), yellow **DỪNG SAU VẬT NÀY** (stopping after current item), blue **HOÀN TẤT MẺ** (batch complete), red **LỖI 10x** (fault + code), red **DỪNG KHẨN CẤP** (emergency stop) |
| Step line | Current sequence step, e.g. "Bước 1: Đang đo chiều cao" |
| Feedback line | PLC answer to the last command: "Khởi động: PLC đã nhận", "bị từ chối (sai trạng thái máy)", "Đang chờ PLC phản hồi…", "108 · PLC chưa phản hồi lệnh", "107 · Mất kết nối PLC" |
| Counters | Tall · Short · Reject counts |
| Khởi động / Dừng / Đặt lại | Start (Auto mode only) / stop cycle / reset. Each is only **enabled** when the command is allowed (see 1.4) |
| DỪNG KHẨN | Emergency stop (see 1.6). Red while released; yellow "NHẢ D.KHẨN" while pressed |
| PLC lamp | Green = heartbeats in both directions OK, red = link lost |

## 1.2 The six pages

### 01_Overview – TỔNG QUAN

| Panel | Contents |
|---|---|
| Trạng thái hệ thống | Machine state lamp and text, current step, link status (red text if the PLC heartbeat stops) |
| Giá trị hiện tại | Counters: tall boxes, short boxes, rejected boxes, total, machine faults |
| Sơ đồ quy trình | Animated top view of the station: emitter → 6 m belt → light array → 2 m feed belt → turntable → three exits |

The process diagram is driven entirely by PLC tags:

* **Belts** turn green while their motor output (`Conv6m`, `Conv0` … `Conv3`) is ON. The
  three exit belts only light up when an item is sent to them.
* **Light array** bar turns red while the sensor reads a value > 0.
* **Turntable** rotates 90° on screen when `Turn` is ON.
* **Exit labels** show which classes the current recipe sends to each exit, e.g.
  "Cửa dưới – CAO", "Thẳng – LOẠI".
* **Item marker** (square) moves with the sequence step: at the light array while measuring,
  on the turntable during transfer/turning, then at the straight, top or bottom exit
  (`Sts_BoxExit`). Colour: yellow while measuring, blue = short, orange = tall, grey = reject.
* **Measured values**: live sensor value, peak value, box height (= peak − pallet) and
  "class → exit".

### 02_Control – ĐIỀU KHIỂN (manual mode)

| Panel | Contents |
|---|---|
| Chế độ vận hành | **Tự động** (automatic sorting, started from the status bar) / **Thủ công** (manual). Only changeable while stopped. Changing the mode clears all manual requests |
| Điều khiển bằng tay | One on/off button for each of the 8 actuators: 6 m belt, 2 m feed belt, turn 90°, roller (+), straight exit belt, top exit belt, bottom exit belt, roller (−). A green button = the HMI requests ON; the round lamp next to it = the **real output** of the PLC. Button **Tắt tất cả** switches everything off |
| Cảm biến | Back limit, turntable at 0°, turntable at 90°, height sensor value |

The buttons are only enabled in manual mode while the machine is stopped and not
emergency-stopped (`Sts_ManualActive`). Roller (+) and roller (−) can never be on together:
switching one on clears the other on the HMI, and the PLC interlocks them as well.
Typical use: bring the turntable back to 0° or move a stuck box off after a fault.

### 03_Trends – ĐỒ THỊ

* Live sensor value, box height and "class → exit" at the top.
* One trend control with **two areas**:
  * **Area 1 – counts**: number of tall boxes (orange), short boxes (blue), rejected boxes
    (grey) and machine faults (red). The curves step up each time an item is sorted.
  * **Area 2 – product height**: `Sts_BoxHeight` of each box (peak − pallet), so the operator
    sees whether the heights stay clear of the thresholds (short ≈ 96, tall = 112).

### 04_Alarms – CẢNH BÁO

| Panel | Contents |
|---|---|
| Tình trạng lỗi | Fault lamp, fault / E-stop text, **how to fix it** (hướng xử lý), fault code, link status, **Đặt lại** button with PLC feedback |
| Alarm control | WinCC alarm view with Vietnamese columns: Số, Loại, Nội dung, Trạng thái, Thời gian xuất hiện |

Alarms are discrete alarms triggered by PLC bits in `DB_HMI_IF.PlcToHmi`. Their classes are
Vietnamese classes created by the generator (copied from the system classes):

| No. | Class | Text | Cause |
|---|---|---|---|
| 101 | Lỗi | Thùng không tới cảm biến cuối bàn xoay | Box did not reach the turntable back limit in time |
| 102 | Lỗi | Bàn xoay không tới vị trí 90° | Turntable did not reach 90° |
| 103 | Lỗi | Bàn xoay không về vị trí 0° | Turntable did not return to 0° |
| 104 | Lỗi | Vật kẹt tại cảm biến chiều cao | Item stuck in the light array for 15 s |
| 105 | Lỗi | Dừng khẩn cấp – đã nhấn nút DỪNG KHẨN | Emergency stop active (until Reset) |
| 107 | Cảnh báo | PLC không nhận được nhịp tim HMI | PLC sees no HMI heartbeat for 5 s |
| – | Thông báo | Hoàn tất mẻ – đã đạt mục tiêu | Batch target reached |

WinCC's own system alarms (for example low PC memory) keep their system class and text.

### 05_Recipe – CÔNG THỨC

**Left – Thông số công thức** (each row: **Nhập** = value requested by the operator,
**Đang dùng** = value the PLC accepted and uses):

| Row | Meaning |
|---|---|
| Chiều cao pallet | Reading of the pallet alone (≈ 128) |
| Ngưỡng thùng thấp (≤) | Box height up to this value = short box |
| Ngưỡng thùng cao (≤) | Box height up to this value = tall box; above = reject |
| Mục tiêu thùng cao / thấp | Batch targets (0 = no limit); the machine stops with HOÀN TẤT MẺ when reached |
| Cửa ra thùng cao / thấp / loại | Exit for each class: **Thẳng** (straight), **Trên** (top), **Dưới** (bottom) |

* **Áp dụng công thức** sends all values with one command (APPLY_PARAMS); the PLC checks
  them (e.g. tall threshold > short threshold, exits 0–2) and answers.
* **Lấy giá trị đang dùng** copies the values in use back into the input fields.

**Right – Lưu / tải công thức**: 5 recipe slots stored **in the PLC** (`DB_Recipe`, retentive,
so they survive a power cycle and do not depend on the HMI).

* Click a slot number to select it (its name is copied into the name field).
* **Lưu công thức**: stores the values **in use** plus the typed name into the selected slot.
  Only validated values can be stored, so apply first, then save.
* **Tải công thức**: puts the selected slot into use (only while stopped).
* The table shows every slot: name, pallet height, thresholds, targets and exits
  (C/T/L = exit of tall / short / reject: T top, D bottom, Th straight).
  Slot 1 contains the default recipe "Mac dinh".

### 06_Info – THÔNG TIN

| Panel | Contents |
|---|---|
| Giới thiệu dự án | Short description of the project: goal, process, HMI functions, PLC ↔ HMI communication, hardware and software |
| Thành viên nhóm 10 | The five group members with name and student ID (MSSV) |

The member list is set in `$MEMBERS` at the top of `tools/build_hmi.ps1`; after editing it,
run the script again and recompile the HMI.

## 1.3 HMI ↔ PLC interface

All HMI data goes through one global DB, **`DB_HMI_IF`**, with two structs:

* `HmiToPlc` – written **only** by the HMI
* `PlcToHmi` – written **only** by the PLC

Stored recipes are in **`DB_Recipe`**, written only by the PLC and read by the HMI.

HMI tags carry the same name: `HmiToPlc_<member>` / `PlcToHmi_<member>` / `Rcp_<slot>_<field>`.
Member prefixes follow common industrial practice:

| Prefix | Meaning | Examples |
|---|---|---|
| `Hb_` | heartbeat | `Hb_Hmi`, `Hb_Plc` |
| `Cmd_` | command | `Cmd_Code`, `Cmd_ReqId`, `Cmd_EStop` |
| `Par_` | parameter requested by the HMI | `Par_Mode`, `Par_ShortMax`, `Par_ExitTall`, `Par_RecipeNo` |
| `Man_` | manual output request | `Man_Conv6m`, `Man_Turn`, `Man_RollPlus` |
| `Ack_` | acknowledgement by the PLC | `Ack_ReqId`, `Ack_Code`, `Ack_Result` |
| `Act_` | value actually in use | `Act_ShortMax`, `Act_ExitTall` |
| `Sts_` | status | `Sts_MachineState`, `Sts_Step`, `Sts_BoxHeight`, `Sts_EStop` |
| `Cnt_` | counter | `Cnt_Tall`, `Cnt_Short`, `Cnt_Reject`, `Cnt_Total`, `Cnt_Fault` |
| `Alm_` | alarm bit | `Alm_101_BackLimit` … `Alm_107_HmiLink` |

Every HMI transmission has a matching PLC answer:

| HMI → PLC | PLC → HMI |
|---|---|
| `Hb_Hmi` (+1 every second) | `Sts_HmiLinkOk` (5 s watchdog, alarm 107) |
| `Cmd_Code`, then `Cmd_ReqId` + 1 | `Ack_Code`, `Ack_Result`, then `Ack_ReqId` = `Cmd_ReqId` |
| `Cmd_EStop` | `Sts_EStop`, `Sts_MachineState` = 5, alarm 105 |
| `Par_Mode` + SET_MODE | `Sts_Mode` |
| `Man_*` | the real outputs (`%Q`) and `Sts_ManualActive` |
| `Par_*` recipe values + APPLY_PARAMS | `Act_*` (validated) |
| `Par_RecipeNo`, `Par_RecipeName` + SAVE / LOAD_RECIPE | `DB_Recipe.Slot[n]`, `Sts_RecipeNo`, `Sts_RecipeName`, `Act_*` |
| (HMI watchdog on PLC heartbeat) | `Hb_Plc` (+1 every second); HMI shows lost link after 3 s |

## 1.4 Command handshake

A command button never writes a motor bit directly. It sends a **numbered command request**:

1. The button is enabled only if no command is pending (`Ack_ReqId = Cmd_ReqId`), the PLC
   heartbeat is alive and the machine state allows the command.
2. On click the HMI writes the parameters (if any), then `Cmd_Code`, then **last** `Cmd_ReqId + 1`.
3. The PLC (`FB_Supervisor`) sees `Cmd_ReqId ≠ Ack_ReqId`, executes the command **once**,
   writes `Ack_Code` and `Ack_Result`, and **last** `Ack_ReqId := Cmd_ReqId`.
4. The HMI shows the result in the feedback line. If there is no answer within 3 s it shows 108.

| `Cmd_Code` | Command | Allowed in | Button |
|---|---|---|---|
| 1 | START | STOPPED, Auto mode | Khởi động |
| 2 | STOP_CYCLE (finish current item) | RUNNING | Dừng |
| 3 | RESET (always back to STOPPED) | FAULT, COMPLETE, ESTOP with the button released | Đặt lại |
| 4 | SET_MODE (`Par_Mode` 0 Auto, 1 Manual) | STOPPED, COMPLETE | Tự động / Thủ công |
| 5 | APPLY_TARGETS | STOPPED, COMPLETE | (kept for compatibility) |
| 6 | RESET_COUNTERS | STOPPED, COMPLETE | (watch table) |
| 7 | APPLY_PARAMS (whole recipe) | STOPPED, COMPLETE | Áp dụng công thức |
| 8 | SAVE_RECIPE | any state | Lưu công thức |
| 9 | LOAD_RECIPE | STOPPED, COMPLETE | Tải công thức |

`Ack_Result`: 1 accepted, 2 rejected (wrong machine state), 3 rejected (invalid value or empty
recipe slot), 4 unknown command.
`Sts_MachineState`: 0 STOPPED, 1 RUNNING, 2 STOPPING, 3 COMPLETE, 4 FAULT, 5 ESTOP.

Why this design:

* A command is executed exactly once even if the HMI writes several times or the network is slow.
* The operator always sees whether the PLC accepted or rejected the command, and why.
* The PLC stays in control: it checks the machine state and the values, the HMI only requests.

## 1.5 Heartbeats

* **HMI → PLC:** a script started in the frame's *Loaded* event increments `Hb_Hmi` every
  second. The PLC raises alarm 107 (`Sts_HmiLinkOk = FALSE`) if the value has not changed for 5 s.
* **PLC → HMI:** `FB_Supervisor` increments `Hb_Plc` every second. The HMI counts how long it
  has not changed (`HMI_PlcHbAge`); at 3 s the PLC lamp turns red, the feedback line shows
  107 and all command buttons are disabled.

## 1.6 Emergency stop, manual mode and output priority

* **DỪNG KHẨN** is a latching button: the first press writes `Cmd_EStop = TRUE`, the second
  press releases it. It does not use the command handshake, so it works even while another
  command is pending.
* While `Cmd_EStop` is TRUE, and afterwards until **Đặt lại**, the machine is in state ESTOP:
  every output is off and the sorting sequence is held in reset. Reset is only accepted
  after the button has been released.
* This is a **training** E-stop. An HMI button is not a safety function: a real emergency stop
  must be a hard-wired, safety-rated circuit that removes power independently of the PLC program.

`Sorting_Main` decides what drives the outputs, in this order:

1. **Emergency stop** – all outputs off.
2. **Manual mode** (Thủ công and STOPPED) – outputs follow the `Man_*` requests from the
   ĐIỀU KHIỂN page, with the roller interlock.
3. **Automatic sequence** (`Block_1`).

---

# Part 2 – Building the project step by step

## 2.1 Software

* TIA Portal V21 with STEP 7 and WinCC Unified (engineering)
* S7-PLCSIM V21
* **WinCC Unified Runtime V21** (*SIMATIC WinCC Unified PC*). Without it the HMI cannot be simulated
* Factory I/O (official installer from factoryio.com, with a licence or the 30-day trial)
* Windows PowerShell 5.1 (part of Windows) for the Openness scripts

> When installing from an ISO: if setup asks for a reboot, mount the ISO again (double-click
> it) **before** clicking *Retry*. The installer continues from the same drive letter.

## 2.2 Factory I/O scene

1. Start Factory I/O → new empty scene (or open `Nhom10_Factoryio.factoryio` and skip to step 6).
2. Place the parts in a line:
   **Emitter → Belt Conveyor (6 m) → Light Array (emitter + receiver) across the 6 m belt →
   Belt Conveyor (2 m) 0 → Turntable → three exits: Belt (2 m) 1 straight, Belt (2 m) 2 top
   side, Belt (2 m) 3 bottom side → a Remover at the end of each exit belt.**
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
4. Import the program. Either run the import script (TIA offline, see 2.5 step 1 for the
   Openness group):
   ```
   powershell.exe -ExecutionPolicy Bypass -File tools\import_plc.ps1
   ```
   or by hand: **PLC_1 → External source files → Add new external file** `plc/Block_1.scl`,
   then `plc/HMI_Interface.scl`; right-click each → **Generate blocks from source**.

   > TIA copies the source into the project. After editing a `.scl` file, delete the external
   > source entry, add it again and generate again (the script does this for you).
   > Generating is only possible **offline**.
5. **Main [OB1]**: add one network that calls **`Sorting_Main`** (drag it from Program blocks
   onto the empty rung). OB1 must not call `Block_1` directly.
6. Right-click **PLC_1 → Compile → Hardware and software (rebuild all)** → 0 errors.

### What the PLC blocks do

| Block | Task |
|---|---|
| `Block_1` (FB) | State machine: FEED → MEASURE (keep the peak) → TRANSFER → EXIT_STRAIGHT, or TURNING → EXIT_SIDE → TURN_BACK; FAULT on timeouts. Chooses the exit of each item from the recipe and runs only the exit belt that receives it (with a 6 s run-on) |
| `FB_Supervisor` | HMI side: heartbeats, command handshake, modes, emergency stop, batch targets, counters, recipe apply / save / load, machine state and alarm bits |
| `Sorting_Main` (FC) | Calls `Supervisor_DB`, then `Block_1_DB` with `enable`/`reset`/recipe values, then drives the outputs: E-stop > manual > automatic; copies the measured values into `DB_HMI_IF` |
| `DB_HMI_IF` | The interface DB (Part 1.3) |
| `DB_Recipe` | 5 stored recipes, retentive |

## 2.4 HMI device and connection

1. **Add new device → HMI → SIMATIC Unified Comfort Panel → MTP1000 Unified Comfort** (1280 × 800).
   Untick the screen wizard if offered. The device is called `HMI_1`.
2. **Devices & networks** → Network view: drag from the HMI's PROFINET port to the PLC's
   PROFINET port. Give both an IP in the same subnet (PLC `192.168.0.1`, HMI e.g. `192.168.0.2`).
3. Click **Connections** → HMI connection: drag HMI_1 to PLC_1 → this creates `HMI_Connection_1`.
4. HMI_1 → **Runtime settings → Security**: set the transfer password if the compiler asks for one.
5. **Security settings → Users and roles**: create a user with an HMI administrator role (used to log in to the runtime).

## 2.5 Generating the HMI (TIA Openness)

The tags, alarm classes, alarms and all seven screens are generated by `tools/build_hmi.ps1`,
so the HMI can be rebuilt identically at any time. Manual changes to the screens are
overwritten on the next run. Change the script instead.

1. Add your Windows user to the local group **Siemens TIA Openness**
   (Computer Management → Local Users and Groups → Groups), then sign out and in again.
2. Open the project in TIA Portal (the PLC blocks from 2.3 must already exist).
3. In a terminal in the repository folder run:
   ```
   powershell.exe -ExecutionPolicy Bypass -File tools\build_hmi.ps1
   ```
4. TIA shows an Openness access prompt. Click **Yes to all** quickly (it times out).
5. The script prints `Tags… Alarm classes… Alarms… 01_Overview … 06_Info… Screen Window… DONE`.

What the script creates:

| Step | Result |
|---|---|
| Tags | 128 HMI tags: the 12 I/O tags, every `HmiToPlc_*` / `PlcToHmi_*` member, `Rcp_1_*` … `Rcp_5_*` for the stored recipes, internal tags `HMI_PlcHbLast`, `HMI_PlcHbAge`, `HMI_PendAge` |
| Alarm classes | Lỗi, Cảnh báo, Thông báo |
| Alarms | Discrete alarms 101–105, 107 and batch complete |
| Pages | `01_Overview` … `06_Info` (1120 × 664) |
| Frame | `Screen Window` (1280 × 800): header, status bar with E-stop, alarm line, screen window, navigation on the right, heartbeat script in the *Loaded* event |

To build the same HMI by hand you would create these objects in the screen editor: rectangles
and texts for the panels, I/O fields bound to the tags, buttons with a *Click left mouse
button* script, script dynamizations (trigger: tags) for colours, texts and *Enabled*, a screen
window, an alarm line, an alarm control and a trend control with two trend areas.

6. **Ctrl+S**, then right-click **HMI_1 → Compile → Software (rebuild all)** → 0 errors.

## 2.6 Running the simulation

Start the components in this order:

1. **PLC:** select **PLC_1** → **Start simulation** (Online → Simulation → Start). PLCSIM opens,
   the download dialog appears: interface **PLCSIM**, **Start search**, **Load**, tick
   **Start all** → **Finish**. The CPU goes to RUN. After changes to the DBs, accept
   *reinitialize*.
2. **HMI:** select **HMI_1** → **Start simulation**. The browser opens
   `https://localhost/WebRH`; accept the certificate warning and log in.
   The PLC lamp in the status bar turns green within a few seconds.
3. **Factory I/O:** open the scene → **File → Drivers → Siemens S7-PLCSIM → Connect** → **Play**.
   Boxes appear on the 6 m belt and wait.
4. On the HMI press **Khởi động** (mode Tự động).

## 2.7 Test procedure

| # | Action | Expected result |
|---|---|---|
| 1 | Open the HMI and wait 5 s | PLC lamp green, no alarm 107, clock running |
| 2 | **Khởi động** | Badge ĐANG CHẠY, boxes are measured and sorted; only the exit belt that receives a box runs, starting when the box rolls off the turntable |
| 3 | Watch **ĐỒ THỊ** | Count curves step up per box; the height curve shows ≈ 96 for short and 112 for tall boxes |
| 4 | **Dừng** | DỪNG SAU VẬT NÀY, then DỪNG when the current box has left |
| 5 | **DỪNG KHẨN** while running | Everything stops at once, badge DỪNG KHẨN CẤP, alarm 105; Đặt lại is disabled until the button is pressed again (NHẢ D.KHẨN), then Đặt lại → DỪNG |
| 6 | **ĐIỀU KHIỂN** → Thủ công, switch the actuators | Each output lamp follows its button; Roller (+) switches (−) off; Khởi động is disabled; Tắt tất cả switches all off |
| 7 | **CÔNG THỨC**: set Cửa ra thùng cao = Thẳng → Áp dụng → Tự động → Khởi động | Tall boxes now leave straight; the diagram labels change |
| 8 | Select slot 2, type a name → Lưu công thức; change values → Áp dụng; select slot 2 → Tải công thức | Slot 2 appears in the table; loading restores its values in "Đang dùng" |
| 9 | Target thùng cao = 2 → Áp dụng → Khởi động | Stops after 2 tall boxes with HOÀN TẤT MẺ; Đặt lại → DỪNG |
| 10 | Pause Factory I/O while a box is on the turntable | Fault 101/102/103, CẢNH BÁO explains the fix; resume (or clear in Thủ công) and press Đặt lại |
| 11 | Stop PLCSIM | HMI shows lost link (107) within about 3 s |

## 2.8 Troubleshooting

| Symptom | Cause / fix |
|---|---|
| HMI *Start simulation* greyed out | WinCC Unified Runtime V21 not installed |
| Khởi động greyed out | Manual mode, E-stop active, a command pending or the PLC link lost |
| PLC lamp red / 107 although PLCSIM is in RUN | Monitor `DB_HMI_IF`: `Hb_Plc` and `Hb_Hmi` must both count every second; download the latest PLC program / recompile the HMI |
| SystemAlarm "Arbeitsspeicher …" | The PC is low on RAM; close other programs |
| Nothing moves | Machine is STOPPED: press Khởi động in Tự động mode; check PLCSIM RUN and the Factory I/O driver |
| No boxes spawn | Emitter must be forced ON |
| Everything goes straight | Check pallet height / thresholds against the trend, and the exits in the recipe |
| Top and bottom exits swapped | Invert `"Block_1_DB".TOP_ROLL_PLUS` |
| Load recipe rejected (value) | The slot is empty: save into it first |
| Openness "Security error / timed out" | Accept the access prompt in TIA in time |
