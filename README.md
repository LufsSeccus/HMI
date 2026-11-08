# Factory I/O Sorting Station: S7-1200 State Machine
[Youtube demo](https://www.youtube.com/watch?v=6rUERIc7pAk)

A PLC program (SCL, TIA Portal) that controls a turntable and two pivot arms in Factory I/O. It sorts incoming items by height: pallet only goes straight, short boxes turn and exit one way, tall boxes turn and exit the other way.

Built and tested with TIA Portal V21, S7-PLCSIM (CPU 1214C DC/DC/DC) and Factory I/O.

## Quick start

1. Use a **CPU 1214C** and create the tags from section 5.
2. Add the function block `Block_1` (SCL): interface from section 5.2, code from section 7.
3. Call `Block_1` in OB1 and wire its pins (section 6, step 4).
4. Download to PLCSIM, set it to RUN, connect the Factory I/O driver and press Play.
5. Measure your heights and set the thresholds (section 8).

## 1. What the station does

Items arrive on a conveyor and stop at a light array sensor that measures their height. The PLC then:

1. Waits for the item to settle, then measures its height.
2. Opens both pivot arms briefly to let the item onto the turntable.
3. Classifies the item and routes it:
   - **Pallet only** (lowest reading): the turntable rolls straight out.
   - **Short box**: the turntable rolls the item back to the back limit, turns 90°, then rolls it out in the minus direction.
   - **Tall box**: the same, but it rolls out in the plus direction.
4. Returns the turntable to 0° and waits for the next item.

If a limit switch never triggers (jam, wrong wiring, broken sensor), the program stops all outputs and goes to a fault state.

```mermaid
flowchart LR
    S0["0 IDLE<br/>wait for an item"] --> S1["1 SETTLE<br/>wait, then measure"]
    S1 --> S2["2 RELEASE<br/>pivot arms open"]
    S2 --> D{"Pallet only?"}
    D -- yes --> S3["3 STRAIGHT<br/>roll minus, EXIT_TIME"]
    S3 --> S0
    D -- "no: box" --> S4["4 TO_BACK<br/>roll to back_limit"]
    S4 --> S5["5 TURNING<br/>turn until limit_90"]
    S5 --> S6["6 DIR_WAIT<br/>short pause"]
    S6 --> S7["7 EXIT_ROLL<br/>short: minus, tall: plus"]
    S7 --> S8["8 TURN_BACK<br/>turn back to limit_0"]
    S8 --> S0
    S4 -. timeout .-> F["99 FAULT<br/>all off, conveyors stop"]
    S5 -. timeout .-> F
    S8 -. timeout .-> F
    F -- reset --> S0
```

Read the diagram from left to right. A box goes through states 4 to 8 and returns to IDLE. Dashed lines are timeouts that lead to FAULT.

## 2. What you need

| Item | Notes |
|---|---|
| TIA Portal | Tested on V21. See section 9 for other versions. |
| S7-PLCSIM | Simulating an S7-1200 (CPU 1214C DC/DC/DC). |
| Factory I/O | With the Siemens S7-PLCSIM driver. |
| Factory I/O scene | A scene with a turntable, two pivot arm sorters, a light array and conveyors. |

The CPU must be a **1214C** (or any CPU with at least 8 digital inputs and 12 digital outputs). A 1211C has too few I/O points and will give "Inputs or outputs are used that do not exist in the configured hardware".

## 3. Why a state machine

A PLC runs in scan cycles: read the inputs, run the program once, write the outputs, repeat. So the program must **never wait inside a loop**.

Code like this works on a microcontroller but breaks on a PLC:

```
while (back_limit != 1) { }   // inputs do not update inside the loop
delay(SETTLE_TIME);           // outputs do not update during the delay
```

Inputs only refresh at the start of a scan, so the loop never sees the switch change. The CPU then stops when the scan-time watchdog trips.

The fix is a **state machine**. Each scan, the program checks the current state, does a small piece of work and returns at once. A delay becomes a timer. A wait becomes "stay in this state until the condition is true".

## 4. The state machine

The diagram in section 1 shows how the states connect. The tables below give the details of each state, its outputs and its timers.

### 4.1 State table

| State | Name | What happens | Moves on when |
|---|---|---|---|
| 0 | IDLE | Everything off, waiting. | `sensor_height > DETECT_MIN` → state 1 |
| 1 | SETTLE | Waits for the item to settle. | `SETTLE_TIME` elapsed: height is stored in `height`, → state 2 |
| 2 | RELEASE | Both pivot arms open. | `PIVOT_OPEN_TIME` elapsed: `height <= PALLET_HEIGHT` → state 3, otherwise → state 4 and the exit direction is chosen |
| 3 | EXIT_STRAIGHT | Turntable rolls minus (pallet only). | `EXIT_TIME` elapsed → state 0 |
| 4 | TO_BACK | Turntable rolls minus until the item reaches the back. | `back_limit` → state 5 (timeout → 99) |
| 5 | TURNING | Turntable turns toward 90°. | `limit_90` → state 6 (timeout → 99) |
| 6 | DIR_WAIT | Short pause before the exit roller starts. | `DIR_CHANGE_TIME` elapsed → state 7 |
| 7 | EXIT_ROLL | Rolls the item out: minus for short, plus for tall. | `EXIT_TIME` elapsed → state 8 |
| 8 | TURN_BACK | Turntable returns to 0°. | `limit_0` → state 0 (timeout → 99) |
| 99 | FAULT | All outputs off, conveyors stopped, `fault` = TRUE. | `reset` input TRUE → state 0 |

### 4.2 Outputs by state

Outputs are not set inside the CASE branches. They are computed from the state after the CASE, so there is exactly one place that decides what is on. That makes it impossible to leave a roller running by accident.

| State | `roll_minus` | `roll_plus` | `turn` | `pivot_left` / `pivot_right` | Conveyors |
|---|---|---|---|---|---|
| 0, 1 | off | off | off | off | on |
| 2 | off | off | off | **on** | on |
| 3 | **on** | off | off | off | on |
| 4 | **on** | off | off | off | on |
| 5, 6 | off | off | **on** | off | on |
| 7 (short box) | **on** | off | **on** | off | on |
| 7 (tall box) | off | **on** | **on** | off | on |
| 8 | off | off | off | off | on |
| 99 | off | off | off | off | **off** |

### 4.3 Timers

Each TON timer's `IN` is simply "the state equals X". When the state changes, `IN` goes false and the timer resets by itself, so no manual reset is needed.

| Timer | Runs in state | Preset |
|---|---|---|
| `t_settle` | 1 | `SETTLE_TIME` |
| `t_pivot` | 2 | `PIVOT_OPEN_TIME` |
| `t_dir` | 6 | `DIR_CHANGE_TIME` |
| `t_exit` | 3 and 7 | `EXIT_TIME` |
| `t_fault` | 4, 5 and 8 | `FAULT_TIME` |

The fault timer must restart every time the state changes. Otherwise time spent in state 4 would count toward the timeout in state 5. This is done by also requiring `state = prev_state` on its `IN`, and updating `prev_state` at the end of every scan.

### 4.4 Fault handling

`FAULT_TIME` is how long the program waits for a limit switch before deciding something is wrong. If it expires in state 4, 5 or 8, the program goes to state 99: every output off, conveyors stopped, `fault` TRUE. It stays there until `reset` is TRUE, or until you cycle the CPU through STOP and RUN.

Set `FAULT_TIME` longer than the slowest normal movement. If it is too short you get faults even though nothing is broken.

## 5. I/O map

### 5.1 PLC tags

| Tag | Type | Address | Factory I/O device |
|---|---|---|---|
| `Height_Sensor` | DInt | `%ID30` | Light Array Emitter 0 (Value) |
| `Back_Limit` | Bool | `%I0.0` | Turntable 0 (Back Limit) |
| `Limit_90` | Bool | `%I0.1` | Turntable 0 (Limit 90) |
| `Limit_0` | Bool | `%I0.2` | Turntable 0 (Limit 0) |
| `Roll_Minus` | Bool | `%Q0.0` | Turntable 0 Roll (-) |
| `Roll_Plus` | Bool | `%Q0.1` | Turntable 0 Roll (+) |
| `Turn` | Bool | `%Q0.2` | Turntable 0 Turn |
| `Pivot_Left` | Bool | `%Q0.3` | Pivot Arm Sorter 0 Turn |
| `Pivot_Right` | Bool | `%Q0.4` | Pivot Arm Sorter 1 Turn |
| `Conv0` | Bool | `%Q0.5` | Belt Conveyor (2m) 0 |
| `Conv1` | Bool | `%Q0.6` | Belt Conveyor (2m) 1 |
| `Conv2` | Bool | `%Q0.7` | Belt Conveyor (2m) 2 |
| `Conv3` | Bool | `%Q1.0` | Belt Conveyor (2m) 3 |
| `Conv6m` | Bool | `%Q1.1` | Belt Conveyor (6m) 0 |

**Important:** in Factory I/O the light array value is an **Int** (the driver slot reads `%ID30 (DINT)`), so the PLC tag must be `DInt`, not `Real`. If the tag is `Real`, the bits are misread and the value looks like 0. If you pair `%ID30` with an `Int` tag, TIA rejects it with "The address entered does not match the data type of the tag".

The conveyors are optional. If you leave them unmapped, they keep their Factory I/O default (running). Mapping them lets the PLC stop them in the fault state. Anything else you do not map (pivot arm belts, emitter, removers) keeps its Factory I/O default.

### 5.2 FB `Block_1` interface

| Section | Name | Type |
|---|---|---|
| Input | `sensor_height` | DInt |
| Input | `back_limit`, `limit_90`, `limit_0`, `reset` | Bool |
| Output | `roll_minus`, `roll_plus`, `turn`, `pivot_left`, `pivot_right`, `fault` | Bool |
| Output | `Conv0`, `Conv1`, `Conv2`, `Conv3`, `Conv6m` | Bool |
| Static | `state`, `prev_state` | Int |
| Static | `height` | DInt |
| Static | `exit_minus` | Bool |
| Static | `t_settle`, `t_pivot`, `t_dir`, `t_exit`, `t_fault` | TON_TIME |
| Constant | `DETECT_MIN`, `PALLET_HEIGHT`, `THRES_HEIGHT` | DInt |
| Constant | `SETTLE_TIME`, `PIVOT_OPEN_TIME`, `DIR_CHANGE_TIME`, `EXIT_TIME`, `FAULT_TIME` | Time |

Values used in this build. Change them to suit your scene (section 8):

| Constant | Value | What it does |
|---|---|---|
| `DETECT_MIN` | 0 | The sensor must read above this to count as an item. |
| `PALLET_HEIGHT` | 128 | A reading up to this value is a pallet only. |
| `THRES_HEIGHT` | 200 | Above this value is a tall box. In between is a short box. |
| `SETTLE_TIME` | T#1s | Wait before measuring the height. |
| `PIVOT_OPEN_TIME` | T#3s | How long the pivot arms stay open. |
| `DIR_CHANGE_TIME` | T#0s | Pause before the exit roller starts. |
| `EXIT_TIME` | T#3s | How long the exit roller runs. |
| `FAULT_TIME` | T#10s | Timeout while waiting for a limit switch. |

## 6. Build guide (step by step)

### Step 1: Project and hardware

1. Create a new TIA Portal project (or open the Factory I/O S7-1200 template).
2. Add a **CPU 1214C DC/DC/DC**. If you started from a 1211C, right-click the PLC > **Change device** and pick the 1214C.
3. In **Device configuration**, open the CPU > Properties > General > DI 14/DQ 10 > I/O addresses, and check the input and output start addresses are 0.
4. Optional: if Factory I/O cannot connect later, enable PUT/GET in CPU Properties > Protection & Security > Connection mechanisms ("Permit access with PUT/GET communication from remote partner").

### Step 2: Tags

In the PLC tag table, create every tag from section 5.1 with the exact types and addresses. Make sure `Height_Sensor` is **DInt**.

### Step 3: Function block

1. Add a new block: **Function block**, name `Block_1`, language **SCL**.
2. Create the interface from section 5.2. Use `TON_TIME` for the timers (add them in the Static section).
3. Paste the code from section 7 into the code area.
4. Set the constants to the values in section 5.2.

### Step 4: Call the block in OB1

1. Open **Main [OB1]** and drag `Block_1` into a network. Accept the new instance DB (`Block_1_DB`).
2. Connect the pins:

| Pin | Connect to |
|---|---|
| `sensor_height` | `Height_Sensor` |
| `back_limit` | `Back_Limit` |
| `limit_90` | `Limit_90` |
| `limit_0` | `Limit_0` |
| `reset` | leave open, or a Bool tag for a reset button |
| `roll_minus` / `roll_plus` | `Roll_Minus` / `Roll_Plus` |
| `turn` | `Turn` |
| `pivot_left` / `pivot_right` | `Pivot_Left` / `Pivot_Right` |
| `Conv0`, `Conv1`, `Conv2`, `Conv3`, `Conv6m` | the tags of the same name |
| `fault` | leave open, or a Bool tag for a lamp |

If you later change the FB interface, right-click the call in OB1 and choose **Update block call**, otherwise the pins will not match.

### Step 5: Compile and download

1. Right-click the PLC > **Compile > Hardware and software (rebuild all)**. The goal is 0 errors.
2. Start S7-PLCSIM, then download to the simulated CPU and set it to **RUN**.

### Step 6: Factory I/O

1. Open the scene and go to **Drivers**. Pick **Siemens S7-PLCSIM** and click **Connect** (a green tick means connected).
2. Drag each sensor and actuator from section 5.1 onto its matching address.
3. Press **Play**. The conveyors should run and items should start arriving.

TIA does not need to be online for the PLC to control Factory I/O. You only go online to download, or to monitor values in a watch table.

## 7. The SCL code

Paste this into `Block_1`. All names starting with `#` are interface variables.

```
// ---------------- Timers (called every scan) ----------------
#t_settle(IN := (#state = 1), PT := #SETTLE_TIME);
#t_pivot(IN := (#state = 2), PT := #PIVOT_OPEN_TIME);
#t_dir(IN := (#state = 6), PT := #DIR_CHANGE_TIME);
#t_exit(IN := (#state = 3) OR (#state = 7), PT := #EXIT_TIME);

// Fault timer restarts every time the state changes
#t_fault(IN := ((#state = 4) OR (#state = 5) OR (#state = 8))
               AND (#state = #prev_state),
         PT := #FAULT_TIME);

// ---------------- State machine ----------------
CASE #state OF

    0: // IDLE: wait for item
        IF #sensor_height > #DETECT_MIN THEN
            #state := 1;
        END_IF;

    1: // SETTLE: wait, then measure
        IF #t_settle.Q THEN
            #height := #sensor_height;
            #state := 2;
        END_IF;

    2: // RELEASE: pivot arms open
        IF #t_pivot.Q THEN
            IF #height <= #PALLET_HEIGHT THEN
                #state := 3;                                // pallet only, straight
            ELSE
                #exit_minus := (#height <= #THRES_HEIGHT);  // short = minus, tall = plus
                #state := 4;
            END_IF;
        END_IF;

    3: // EXIT_STRAIGHT
        IF #t_exit.Q THEN
            #state := 0;
        END_IF;

    4: // TO_BACK: roll until back_limit
        IF #back_limit THEN
            #state := 5;
        ELSIF #t_fault.Q THEN
            #state := 99;
        END_IF;

    5: // TURNING: turn until limit_90
        IF #limit_90 THEN
            #state := 6;
        ELSIF #t_fault.Q THEN
            #state := 99;
        END_IF;

    6: // DIR_WAIT: dead time before exit roller
        IF #t_dir.Q THEN
            #state := 7;
        END_IF;

    7: // EXIT_ROLL
        IF #t_exit.Q THEN
            #state := 8;
        END_IF;

    8: // TURN_BACK: return to 0 deg
        IF #limit_0 THEN
            #state := 0;
        ELSIF #t_fault.Q THEN
            #state := 99;
        END_IF;

    99: // FAULT: all off until reset
        IF #reset THEN
            #state := 0;
        END_IF;

    ELSE
        #state := 99;

END_CASE;

// ---------------- Outputs (depend only on state) ----------------
#roll_minus  := (#state = 3) OR (#state = 4)
                OR ((#state = 7) AND #exit_minus);
#roll_plus   := (#state = 7) AND NOT #exit_minus;
#turn        := (#state = 5) OR (#state = 6) OR (#state = 7);
#pivot_left  := (#state = 2);
#pivot_right := (#state = 2);
#fault       := (#state = 99);

// Conveyors stop only in fault state
#Conv0  := NOT (#state = 99);
#Conv1  := NOT (#state = 99);
#Conv2  := NOT (#state = 99);
#Conv3  := NOT (#state = 99);
#Conv6m := NOT (#state = 99);

#prev_state := #state;
```

## 8. Calibration and tuning

### Height thresholds

`PALLET_HEIGHT` and `THRES_HEIGHT` depend on the scale of the light array in your scene, so measure them in your own scene.

1. Create a watch table with `Height_Sensor` and `"Block_1_DB".state`. Go online and click **Monitor all** (the glasses icon).
2. Send a pallet only, a short box and a tall box through, and write down the `Height_Sensor` value for each.
3. Set `PALLET_HEIGHT` **between** the pallet reading and the short box reading. Set `THRES_HEIGHT` **between** the short box and tall box readings.
4. Download again.

This build uses `PALLET_HEIGHT = 128` and `THRES_HEIGHT = 200`. A reading up to 128 is a pallet only, 129 to 200 is a short box, and above 200 is a tall box. Your scene may read differently, so measure it first.

### Timers

| Constant | This build | Guidance |
|---|---|---|
| `SETTLE_TIME` | T#1s | Long enough for a stable reading. Too short and you measure a partly entered box. |
| `PIVOT_OPEN_TIME` | T#3s | Long enough for the item to pass the arms. |
| `DIR_CHANGE_TIME` | T#0s | A pause before the exit roller starts. 0 works here because the rollers are off in states 5 and 6. Use a few hundred ms if a real motor jerks. |
| `EXIT_TIME` | T#5s | Long enough for the item to fully leave the turntable. An exit sensor would be more reliable than a fixed time. |
| `FAULT_TIME` | T#10s | Longer than the slowest normal turntable move. If it faults on a slow move, raise it. |

### Wrong direction

If short and tall boxes go the wrong way, flip the comparison for `exit_minus` in state 2. If the turntable rolls away from the back limit in state 4, swap `roll_minus` and `roll_plus`.

## 9. Using a different TIA Portal version

The project was built in V21, but the logic is plain SCL: `CASE`, `IF`, and the standard `TON_TIME` timer. I have not tested it on older versions, but it should work on any TIA version that supports the S7-1200 and SCL. To use it:

1. **Do not try to open the V21 project in an older TIA.** Projects cannot be downgraded. Create a new project and follow section 6.
2. Use an S7-1200 CPU supported by your TIA and PLCSIM versions. If the 1214C DC/DC/DC is not available, pick any S7-1200 with enough I/O.
3. Use the PLCSIM version that matches your TIA version, and the matching Factory I/O driver option.
4. If `TON_TIME` is not offered, use `TON` with the `IEC_TIMER` type, or add the timers as multi-instances from the Instructions pane.
5. In older versions the interface may call static variables "Static" in the same way, but the table layout may look different. The variable names and types are what matter.

## 10. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Error "address does not match the data type" on `%ID30` | The tag type is `Int` or `Real`. Make it `DInt`. |
| Sensor value is always 0, or state never leaves 0 | `Height_Sensor` is `Real`. The light array is an Int in Factory I/O, so use `DInt`. Also check the driver is connected and PLCSIM is in RUN. |
| Orange connector on a block pin | A type mismatch. Make the tag and the FB pin both `DInt`, compile, and use **Update block call** in OB1. |
| Compile error: tag `#PALLET_HEIGHT` (or another constant) not defined | The constant is missing in the FB's Constant section. Add all constants from section 5.2. |
| Warning: inputs or outputs do not exist in the configured hardware | The CPU is too small (1211C). Change to a 1214C. |
| Watch table shows nothing | Go online and click **Monitor all**. Monitoring stops after a download or a STOP/RUN. |
| `state` jumps to 99 | A wait timed out. Note the last state before 99. State 4: back limit not triggering or roller direction wrong. State 5: `Turn` not mapped or `Limit_90` not mapped. State 8: `Limit_0` not mapped. If the move is just slow, raise `FAULT_TIME`. Clear with STOP then RUN, or the `reset` input. |
| Conveyors do not run | The FB conveyor outputs are not wired to the `Conv` tags in OB1, or the conveyors are not mapped in Factory I/O. Use **Update block call** and connect the pins. |
| Factory I/O will not connect | PLCSIM must be in RUN. Try **Disconnect** then **Connect**. If it still fails, enable PUT/GET on the CPU. |
| Nothing moves after changes | Recompile, download again, set PLCSIM to RUN, and press Play in Factory I/O. |

## 11. Limitations and ideas

- The station handles one item at a time. A second item that arrives during a cycle is not queued.
- The exit is timed (`EXIT_TIME`), not sensed. Adding an exit sensor would be more reliable.
- Faults clear only with `reset` or a CPU STOP/RUN. A reset button mapped in Factory I/O would be better for real use.
- There is no idle delay between cycles. If you need one, add another timer in state 0.
- There is no fault reason code. Adding the state where it faulted to a separate variable would make diagnosis easier.
