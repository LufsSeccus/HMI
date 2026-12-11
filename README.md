# Height Sorting Station: S7-1200 + Factory I/O + WinCC Unified (Nhóm 10)

A Factory I/O sorting station controlled by an S7-1200 (simulated in S7-PLCSIM V21) with a
WinCC Unified HMI. Boxes on pallets are measured by a light array and sorted by height into
tall, short and reject; a recipe decides which of the three turntable exits each class uses.

Built with TIA Portal V21, S7-PLCSIM V21 (CPU 1214C DC/DC/DC), WinCC Unified V21
(MTP1000 Unified Comfort) and Factory I/O. Based on
[NguyenLe15325/hmi-plc](https://github.com/NguyenLe15325/hmi-plc).

## Repository layout

| Path | Contents |
|---|---|
| `plc/Block_1.scl` | Sorting sequence (state machine) |
| `plc/HMI_Interface.scl` | Interface DB `DB_HMI_IF`, recipe DB `DB_Recipe`, `FB_Supervisor`, `Supervisor_DB`, FC `Sorting_Main` |
| `docs/HMI_Report.md` | Report: how the HMI pages work, and a step-by-step guide to build the project |
| `tools/import_plc.ps1` | Imports both SCL files into PLC_1, generates the blocks and compiles (TIA Openness) |
| `tools/build_hmi.ps1` | Generates the HMI tags, alarm classes, alarms and screens in the open TIA project |
| `tools/check_plc.ps1` | Lists the PLC blocks and compiles the PLC (read-only check) |
| `tools/openness_common.ps1` | Shared Openness helpers |
| `tools/probe*.ps1`, `tools/dump_reference.ps1` | Read-only helpers used to explore the Openness API / a reference project |
| `FactoryIO_Template_S7-1200_V20/..._V21/` | TIA Portal V21 project |
| `Nhom10_Factoryio.factoryio` | Factory I/O scene |

## The station

```
 Emitter → Belt 6m → Light array → Belt 2m 0 → Turntable ─┬─ straight:        Belt 2m 1
                                                          ├─ 90°, top side:    Belt 2m 2
                                                          └─ 90°, bottom side: Belt 2m 3
```

* The infeed belt carries an item through the light array. While it passes, the PLC keeps the
  **highest** reading (the pallet edge is read first and is lower than the box).
* When the light array reads 0 again, the 6 m belt stops; the next item waits until the
  current one is sorted.
* `box_height = peak − PALLET_HEIGHT`. `≤ 0` → reject, `≤ SHORT_MAX` → short,
  `≤ TALL_MAX` → tall, above → reject.
* Each class goes to the exit set in the recipe (0 straight, 1 top, 2 bottom).
  Default: tall → bottom, short → top, reject → straight.
* An exit belt only runs when an item is sent to it: from the roll-out (after the turn for
  the side exits) until 6 s later (`EXIT_RUN_ON`), so the item reaches the remover.
* Measured in this scene: pallet ≈ 128, small box ≈ 224, large box = 240
  (`PALLET_HEIGHT = 128`, `SHORT_MAX = 101`).

### Sequence states (`Block_1`)

| State | Name | Moves on when |
|---|---|---|
| 0 | FEED (only when `enable`) | light array sees an item |
| 1 | MEASURE (item moving through the beam) | beam clear for 300 ms |
| 2 | TRANSFER onto the turntable | Back Limit (timeout → fault 101) |
| 4 | EXIT_STRAIGHT | exit time elapsed |
| 5 | TURNING | Limit 90 (timeout → fault 102) |
| 6 | EXIT_SIDE (top or bottom) | exit time elapsed |
| 7 | TURN_BACK | Limit 0 (timeout → fault 103) |
| 99 | FAULT, all outputs off | reset |

An item stuck in the light array for 15 s gives fault 104. `reset` returns to state 0 from any
state (fault reset and emergency stop).

### I/O map

| Tag | Address | Factory I/O |
|---|---|---|
| `Height_Sensor` (DInt) | `%ID30` | Light Array Emitter 0 (Value) |
| `Back_Limit` / `Limit_90` / `Limit_0` | `%I0.0` / `%I0.1` / `%I0.2` | Turntable 0 limits |
| `Roll_Minus` | `%Q0.0` | Turntable 0 **Roll (+)** (swapped on purpose in this scene) |
| `Roll_Plus` | `%Q0.1` | Turntable 0 **Roll (−)** |
| `Turn` | `%Q0.2` | Turntable 0 Turn |
| `Conv0` / `Conv1` / `Conv2` / `Conv3` | `%Q0.5` / `%Q0.6` / `%Q0.7` / `%Q1.0` | Belt Conveyor (2m) 0..3 (feed, straight, top, bottom) |
| `Conv6m` | `%Q1.1` | Belt Conveyor (6m) 0 |

In Factory I/O the Emitter and Removers 0–2 stay **forced ON** (they are not PLC controlled).

### Output priority (`Sorting_Main`)

1. **Emergency stop** (state ESTOP): every output off, sequence held in reset.
2. **Manual mode** (MANUAL and STOPPED): outputs follow `HmiToPlc.Man_*`; Roll (+) and (−)
   are interlocked.
3. Otherwise the automatic sequence (`Block_1`).

## PLC ↔ HMI interface

All HMI data goes through the global DB **`DB_HMI_IF`**; stored recipes are in **`DB_Recipe`**
(RETAIN, written only by the PLC, read by the HMI as `Rcp_<n>_<field>`).

* **Direction in the name:** `HmiToPlc.*` is written only by the HMI, `PlcToHmi.*` only by
  the PLC. HMI tags use the same names: `HmiToPlc_<member>`, `PlcToHmi_<member>`.
* **Prefixes:** `Hb_` heartbeat, `Cmd_` command, `Par_` requested parameter, `Man_` manual
  output request, `Ack_` acknowledgement, `Act_` value in use, `Sts_` status, `Cnt_` counter,
  `Alm_` alarm bit.

Every HMI transmission has a PLC answer:

| HMI → PLC | PLC → HMI |
|---|---|
| `Hb_Hmi` (+1/s) | `Sts_HmiLinkOk` (5 s watchdog, alarm 107) |
| `Cmd_Code`, then `Cmd_ReqId` + 1 | `Ack_Code`, `Ack_Result`, then `Ack_ReqId` = `Cmd_ReqId` |
| `Cmd_EStop` (latching button) | `Sts_EStop`, `Sts_MachineState` = 5, alarm 105 |
| `Par_Mode` + SET_MODE | `Sts_Mode` |
| `Man_*` (manual mode) | the real outputs `%Q`, `Sts_ManualActive` |
| `Par_PalletHeight/ShortMax/TallMax/Target*/Exit*` + APPLY_PARAMS | `Act_*` (validated) |
| `Par_RecipeNo`, `Par_RecipeName` + SAVE_RECIPE / LOAD_RECIPE | `DB_Recipe.Slot[n]`, `Sts_RecipeNo/Name`, `Act_*` |
| (HMI watchdog) | `Hb_Plc` (+1/s); HMI shows 107 after 3 s without change |

### Command handshake (sequence number)

1. HMI checks `Ack_ReqId = Cmd_ReqId` (nothing pending) and that the PLC heartbeat is alive.
2. HMI writes `Par_*` (if needed) and `Cmd_Code`, then **last** `Cmd_ReqId + 1`.
3. PLC executes the command once when `Cmd_ReqId ≠ Ack_ReqId`, writes `Ack_Code`,
   `Ack_Result` and **last** `Ack_ReqId`.
4. HMI shows the result; buttons stay disabled while a command is pending. No answer within
   3 s → message 108.

| `Cmd_Code` | Command | Allowed in |
|---|---|---|
| 1 | START | STOPPED, AUTO mode |
| 2 | STOP_CYCLE (finish current item) | RUNNING |
| 3 | RESET (always to STOPPED, never restarts) | FAULT, COMPLETE, ESTOP with the button released |
| 4 | SET_MODE (`Par_Mode` 0 AUTO, 1 MANUAL = actuators by hand) | STOPPED, COMPLETE |
| 5 | APPLY_TARGETS (0 = no limit) | STOPPED, COMPLETE |
| 6 | RESET_COUNTERS | STOPPED, COMPLETE |
| 7 | APPLY_PARAMS (whole recipe: pallet, thresholds, targets, exits) | STOPPED, COMPLETE |
| 8 | SAVE_RECIPE (values in use + name → slot `Par_RecipeNo`) | any |
| 9 | LOAD_RECIPE (slot `Par_RecipeNo` → values in use) | STOPPED, COMPLETE |

`Ack_Result`: 1 accepted, 2 rejected (machine state), 3 rejected (value / empty slot), 4 unknown command.
`Sts_MachineState`: 0 STOPPED, 1 RUNNING, 2 STOPPING, 3 COMPLETE, 4 FAULT, 5 ESTOP.
`Sts_FaultCode`: 101 Back Limit, 102 Limit 90, 103 Limit 0, 104 light array.

**Emergency stop:** the HMI button **DỪNG KHẨN** is a latching *training* E-stop: pressing it
stops every output at once, pressing it again releases it, then **Đặt lại** returns to STOPPED.
It is not a safety function: a real emergency stop and guards must be hard-wired. Losing the
HMI raises alarm 107 but does not stop the machine.

## HMI (WinCC Unified, MTP1000, 1280×800)

Frame `Screen Window` stays fixed while the pages change:

| Area | Position (px) | Contents |
|---|---|---|
| Header | y 0–50 | title, mode (Tự động / Thủ công), user, clock |
| Status bar | y 50–100 | machine state badge (DỪNG / THỦ CÔNG / ĐANG CHẠY / DỪNG SAU VẬT NÀY / HOÀN TẤT MẺ / LỖI 10x / DỪNG KHẨN CẤP), current step, PLC answer to the last command, counters, **Khởi động / Dừng / DỪNG KHẨN / Đặt lại**, PLC link lamp |
| Alarm line | y 100–136 | newest active alarm |
| `Screen window_1` | x 0, y 136 · 1120×664 | the selected page |
| Navigation | right, x 1120–1280 | TỔNG QUAN, ĐIỀU KHIỂN, ĐỒ THỊ, CẢNH BÁO, CÔNG THỨC, THÔNG TIN |

| Screen | Nav button | Contents |
|---|---|---|
| `01_Overview` | TỔNG QUAN | machine state, step, link status; counters (tall, short, reject, total, machine faults); animated process diagram, exit labels follow the recipe |
| `02_Control` | ĐIỀU KHIỂN | Auto / Manual; in Manual: on/off buttons for all 8 actuators with the real output state, "all off"; sensor states |
| `03_Trends` | ĐỒ THỊ | trend area 1: counts of tall / short / reject boxes and machine faults; trend area 2: height of each box |
| `04_Alarms` | CẢNH BÁO | fault / E-stop text, how to fix, fault code, link status, Reset; alarm view with Vietnamese columns |
| `05_Recipe` | CÔNG THỨC | recipe values (request / in use): pallet height, thresholds, batch targets, exit per class; apply; 5 stored recipes with name (save / load, kept in the PLC through power loss) |
| `06_Info` | THÔNG TIN | project summary and the group members (name, student ID; edit `$MEMBERS` at the top of `tools/build_hmi.ps1`, then re-run it) |

Alarm classes are Vietnamese (**Lỗi**, **Cảnh báo**, **Thông báo**, copied from the system
classes Alarm / Warning / Notification). WinCC system alarms (e.g. low memory) keep their own
system class and text.

## Setup

1. Open `FactoryIO_Template_S7-1200_V20/FactoryIO_Template_S7-1200_V20_V21/*.ap21` in TIA Portal V21.
2. Import the PLC code (TIA **offline**, user in the *Siemens TIA Openness* group):
   ```
   powershell.exe -ExecutionPolicy Bypass -File tools\import_plc.ps1
   ```
   Accept the Openness prompt. The script replaces the external sources `Block_1.scl` and
   `HMI_Interface.scl`, generates the blocks and compiles the PLC.
   By hand instead: **PLC_1 → External source files**: delete the old entries, **Add new external
   file** `plc/Block_1.scl`, then `plc/HMI_Interface.scl`, right-click each → **Generate blocks
   from source** (TIA copies the file, so after an edit it must be added again).
3. **OB1**: one network that calls `Sorting_Main` (see below).
4. **Compile → Hardware and software (rebuild all)**, download to S7-PLCSIM, RUN.
   After interface changes accept *reinitialize* for the changed DBs.
5. Generate the HMI:
   ```
   powershell.exe -ExecutionPolicy Bypass -File tools\build_hmi.ps1
   ```
   Accept the Openness prompt, then **Ctrl+S** and compile HMI_1 (Software, rebuild all).
   The script rebuilds its screens each time; change the script, not the screens.
6. Factory I/O: open `Nhom10_Factoryio.factoryio`, **File → Drivers → Siemens S7-PLCSIM**,
   connect, Play. Boxes only move after a **START** command.

### Adding the `Sorting_Main` call to OB1

1. Open **Program blocks → Main [OB1]**.
2. Delete any network that calls `Block_1` directly (keep the template's other networks).
3. Insert a new network (**Insert network** in the toolbar or right-click a network → Insert network).
4. Drag **Sorting_Main** from Program blocks onto the empty network rung.

### Testing without HMI runtime

Use a watch table on `DB_HMI_IF`: write `HmiToPlc.Cmd_Code`, then increment
`HmiToPlc.Cmd_ReqId`, and watch `PlcToHmi.Ack_ReqId`, `Ack_Result` and `Sts_MachineState`.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| Nothing moves | Machine is STOPPED or in Manual: choose Tự động and send START. Check PLCSIM is in RUN and the Factory I/O driver is connected |
| Khởi động greyed out | Manual mode, E-stop active, a command pending or the PLC link lost |
| No boxes spawn | Emitter 0 (Emit) must be forced ON in Factory I/O |
| Box stuck at the turntable edge, fault 101 | Roller direction: swap the Roll (+)/(−) mapping |
| Top and bottom exits swapped | Invert `"Block_1_DB".TOP_ROLL_PLUS` |
| Everything goes straight | Check the pallet height / thresholds against the peaks on the trend page, and the exits in the recipe |
| Load recipe rejected (value) | The chosen slot is empty: save a recipe into it first |
| HMI "Start simulation" greyed out | WinCC Unified Runtime V21 is not installed (only the engineering part) |
| Openness "Security error / timed out" | Accept the access prompt in TIA within the timeout |
| "Blocks can't be generated during an online session" | Go offline in TIA, then run `import_plc.ps1` again |
| HMI SystemAlarm "Arbeitsspeicher …" | The PC is low on RAM (TIA + PLCSIM + runtime + Factory I/O need a lot); close other programs |
| PLC lamp red / 107 although PLCSIM is in RUN | Monitor `DB_HMI_IF`: `Hb_Plc` and `Hb_Hmi` must both count every second; if one is stuck, download the latest PLC program / recompile the HMI |
