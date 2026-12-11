# Height Sorting Station: S7-1200 + Factory I/O + WinCC Unified (Nhóm 10)

A Factory I/O sorting station controlled by an S7-1200 (simulated in S7-PLCSIM V21) with a
WinCC Unified HMI. Boxes on pallets are measured by a light array and sorted by height:
short boxes go out one side of a turntable, tall boxes the other side, anything else goes
straight on as a reject.

Built with TIA Portal V21, S7-PLCSIM V21 (CPU 1214C DC/DC/DC), WinCC Unified V21
(MTP1000 Unified Comfort) and Factory I/O. Based on
[NguyenLe15325/hmi-plc](https://github.com/NguyenLe15325/hmi-plc).

## Repository layout

| Path | Contents |
|---|---|
| `plc/Block_1.scl` | Sorting sequence (state machine) |
| `plc/HMI_Interface.scl` | Phase 2: interface DB `DB_HMI_IF`, `FB_Supervisor`, `Supervisor_DB`, FC `Sorting_Main` |
| `docs/HMI_Report.md` | Report: how the HMI pages work, and a step-by-step guide to build the project |
| `tools/build_hmi.ps1` | Generates the HMI tags, alarms and screens in the open TIA project (TIA Openness) |
| `tools/openness_common.ps1` | Shared Openness helpers |
| `tools/probe*.ps1`, `tools/dump_reference.ps1` | Read-only helpers used to explore the Openness API / a reference project |
| `FactoryIO_Template_S7-1200_V20/..._V21/` | TIA Portal V21 project |
| `Nhom10_Factoryio.factoryio` | Factory I/O scene |

## The station

```
 Emitter → Belt 6m → Light array → Belt 2m 0 → Turntable ─┬─ straight: Belt 2m 1 (reject)
                                                          ├─ 90°, one side:  Belt 2m 2 (short)
                                                          └─ 90°, other side: Belt 2m 3 (tall)
```

* The infeed belt carries an item through the light array. While it passes, the PLC keeps the
  **highest** reading (the pallet edge is read first and is lower than the box).
* When the light array reads 0 again, the 6 m belt stops; the next item waits until the
  current one is sorted.
* `box_height = peak − PALLET_HEIGHT`. `≤ 0` → reject, `≤ SHORT_MAX` → short,
  `≤ TALL_MAX` → tall, above → reject.
* Measured in this scene: pallet ≈ 128, small box ≈ 224, large box = 240
  (`PALLET_HEIGHT = 128`, `SHORT_MAX = 101`).

### Sequence states (`Block_1`)

| State | Name | Moves on when |
|---|---|---|
| 0 | FEED (only when `enable`) | light array sees an item |
| 1 | MEASURE (item moving through the beam) | beam clear for 300 ms |
| 2 | TRANSFER onto the turntable | Back Limit (timeout → fault 101) |
| 4 | EXIT_STRAIGHT (reject) | exit time elapsed |
| 5 | TURNING | Limit 90 (timeout → fault 102) |
| 6 | EXIT_SIDE (short / tall) | exit time elapsed |
| 7 | TURN_BACK | Limit 0 (timeout → fault 103) |
| 99 | FAULT, all outputs off | reset |

An item stuck in the light array for 15 s gives fault 104.

### I/O map

| Tag | Address | Factory I/O |
|---|---|---|
| `Height_Sensor` (DInt) | `%ID30` | Light Array Emitter 0 (Value) |
| `Back_Limit` / `Limit_90` / `Limit_0` | `%I0.0` / `%I0.1` / `%I0.2` | Turntable 0 limits |
| `Roll_Minus` | `%Q0.0` | Turntable 0 **Roll (+)** (swapped on purpose in this scene) |
| `Roll_Plus` | `%Q0.1` | Turntable 0 **Roll (−)** |
| `Turn` | `%Q0.2` | Turntable 0 Turn |
| `Conv0` / `Conv1` / `Conv2` / `Conv3` | `%Q0.5` / `%Q0.6` / `%Q0.7` / `%Q1.0` | Belt Conveyor (2m) 0..3 |
| `Conv6m` | `%Q1.1` | Belt Conveyor (6m) 0 |

In Factory I/O the Emitter and Removers 0–2 stay **forced ON** (they are not PLC controlled).

## PLC ↔ HMI interface (phase 2)

All HMI data goes through the global DB **`DB_HMI_IF`**:

* **Direction in the name:** `HmiToPlc.*` is written only by the HMI, `PlcToHmi.*` only by
  the PLC. HMI tags use the same names: `HmiToPlc_<member>`, `PlcToHmi_<member>`.
* **Prefixes:** `Hb_` heartbeat, `Cmd_` command, `Par_` requested parameter, `Ack_`
  acknowledgement, `Act_` value in use, `Sts_` status, `Cnt_` counter, `Alm_` alarm bit.

Every HMI transmission has a PLC answer:

| HMI → PLC | PLC → HMI |
|---|---|
| `Hb_Hmi` (+1/s) | `Sts_HmiLinkOk` (5 s watchdog, alarm 107) |
| `Cmd_Code`, then `Cmd_ReqId` + 1 | `Ack_Code`, `Ack_Result`, then `Ack_ReqId` = `Cmd_ReqId` |
| `Par_Mode` + SET_MODE | `Sts_Mode` |
| `Par_TargetTall` / `Par_TargetShort` + APPLY_TARGETS | `Act_TargetTall` / `Act_TargetShort` |
| `Par_PalletHeight` / `Par_ShortMax` / `Par_TallMax` + APPLY_PARAMS | `Act_*` (validated) |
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
| 1 | START | STOPPED |
| 2 | STOP_CYCLE (finish current item) | RUNNING |
| 3 | RESET (always to STOPPED, never restarts) | FAULT, COMPLETE |
| 4 | SET_MODE (`Par_Mode` 0 AUTO, 1 MANUAL = one item per START) | STOPPED, COMPLETE |
| 5 | APPLY_TARGETS (0 = no limit) | STOPPED, COMPLETE |
| 6 | RESET_COUNTERS | STOPPED, COMPLETE |
| 7 | APPLY_PARAMS | STOPPED, COMPLETE |

`Ack_Result`: 1 accepted, 2 rejected (machine state), 3 rejected (value), 4 unknown command.
`Sts_MachineState`: 0 STOPPED, 1 RUNNING, 2 STOPPING, 3 COMPLETE, 4 FAULT.
`Sts_FaultCode`: 101 Back Limit, 102 Limit 90, 103 Limit 0, 104 light array.

The HMI is not a safety device: losing it raises alarm 107 but does not stop the machine.
Emergency stop and guards must be hard-wired.

## HMI (WinCC Unified, MTP1000, 1280×800)

Frame `Screen Window` stays fixed while the pages change:

| Area | y (px) | Contents |
|---|---|---|
| Header | 0–50 | title, mode (Tự động / Thủ công), user, clock |
| Status bar | 50–100 | machine state badge (ĐANG CHẠY / DỪNG / DỪNG SAU VẬT NÀY / HOÀN TẤT MẺ / LỖI 10x), current step, PLC answer to the last command, counters, **Khởi động / Dừng / Đặt lại**, PLC link lamp |
| Alarm line | 100–136 | newest active alarm |
| Navigation | left, 160 px | TỔNG QUAN, ĐIỀU KHIỂN, ĐỒ THỊ, CẢNH BÁO, CÀI ĐẶT (ChangeScreen into `Screen window_1`) |
| `Screen window_1` | 160,136 · 1120×664 | the selected page |

Pages (the five content screens of the course slides, 1120×664):

| Screen | Nav button | Contents |
|---|---|---|
| `01_Overview` | TỔNG QUAN | machine state, step, link status; counters; animated process diagram with measured values |
| `02_Control` | ĐIỀU KHIỂN | Start / Stop cycle / Reset; Auto / Manual; batch targets (request / in use / counted), send targets, reset counters; device lamps |
| `03_Trends` | ĐỒ THỊ | live and peak values, class; full-size height trend |
| `04_Alarms` | CẢNH BÁO | fault text, how to fix, fault code, link status, Reset; alarm view |
| `05_Settings` | CÀI ĐẶT | classification parameters (request / in use) with send; I/O list with addresses and states |

## Setup

1. Open `FactoryIO_Template_S7-1200_V20/FactoryIO_Template_S7-1200_V20_V21/*.ap21` in TIA Portal V21.
2. **PLC_1 → External source files → Add new external file**: `plc/Block_1.scl`, then
   `plc/HMI_Interface.scl`; right-click each → **Generate blocks from source**.
   TIA copies external sources into the project: after editing a file, delete the entry
   and add it again before generating.
3. **OB1**: delete the network that calls `Block_1` and add a network that calls
   `Sorting_Main` (see below).
4. **Compile → Hardware and software (rebuild all)**, download to S7-PLCSIM, RUN.
5. Generate the HMI (TIA open with the project, user in the *Siemens TIA Openness* group):
   ```
   powershell.exe -ExecutionPolicy Bypass -File tools\build_hmi.ps1
   ```
   Accept the Openness access prompt in TIA, then save and compile the HMI.
   The script rebuilds its screens each time; change the script, not the screens.
6. Factory I/O: open `Nhom10_Factoryio.factoryio`, **File → Drivers → Siemens S7-PLCSIM**,
   connect, Play. Boxes only move after a **START** command.

### Adding the `Sorting_Main` call to OB1

1. Open **Program blocks → Main [OB1]**.
2. Select the network that contains the `Block_1` call and delete it (keep the template's
   other networks).
3. Insert a new network (**Insert network** in the toolbar or right-click a network → Insert network).
4. Drag **Sorting_Main** from Program blocks onto the empty network rung.

### Testing without HMI runtime

Use a watch table on `DB_HMI_IF`: write `HmiToPlc.Cmd_Code`, then increment
`HmiToPlc.Cmd_ReqId`, and watch `PlcToHmi.Ack_ReqId`, `Ack_Result` and `Sts_MachineState`.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| Nothing moves | Machine is STOPPED: send START. Check PLCSIM is in RUN and the Factory I/O driver is connected |
| No boxes spawn | Emitter 0 (Emit) must be forced ON in Factory I/O |
| Box stuck at the turntable edge, fault 101 | Roller direction: swap the Roll (+)/(−) mapping |
| Short/tall leave on the wrong sides | Invert `"Block_1_DB".TALL_ROLL_PLUS` |
| Everything goes straight | Check `PALLET_HEIGHT` / `SHORT_MAX` against the measured peaks |
| HMI "Start simulation" greyed out | WinCC Unified Runtime V21 is not installed (only the engineering part) |
| Openness "Security error / timed out" | Accept the access prompt in TIA within the timeout |
| HMI SystemAlarm "Arbeitsspeicher …" | The PC is low on RAM (TIA + PLCSIM + runtime + Factory I/O need a lot); close other programs |
| PLC lamp red / 107 although PLCSIM is in RUN | Monitor `DB_HMI_IF`: `Hb_Plc` and `Hb_Hmi` must both count every second; if one is stuck, download the latest PLC program / recompile the HMI |
