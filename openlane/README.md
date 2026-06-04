# OpenLane Flow for UART OBD

This directory contains the OpenLane configuration used to synthesize and physically implement the UART OBD module using the SKY130 Process Design Kit.

## Directory Structure

```text
openlane/
├── README.md
└── uart_obd/
    └── config.json
```

## Design Information

| Parameter   | Value                     |
| ----------- | ------------------------- |
| Design Name | uart_obd                  |
| Technology  | SKY130                    |
| Flow        | OpenLane RTL-to-GDSII     |
| RTL Source  | ../../src/uart/uart_obd.v |

---

## OpenLane Command Cheat Sheet

### 1. Configure PDK Path

Before running OpenLane, set the PDK environment variable:

```bash
export PDK_ROOT=$HOME/OpenLane/pdks
```

Verify:

```bash
echo $PDK_ROOT
```

Expected output:

```text
/home/<username>/OpenLane/pdks
```

---

### 2. Enter OpenLane Directory

```bash
cd ~/OpenLane
```

---

### 3. Start Docker Environment

```bash
make mount
```

Successful launch should display:

```text
OpenLane Container:/openlane$
```

---

### 4. Run Complete RTL-to-GDSII Flow

Inside the OpenLane container:

```bash
./flow.tcl -design uart_obd -overwrite -env PDK_ROOT=$HOME/OpenLane/pdks
```

### Command Explanation

| Option           | Description                        |
| ---------------- | ---------------------------------- |
| -design uart_obd | Uses openlane/uart_obd/config.json |
| -overwrite       | Removes previous run data          |
| -env PDK_ROOT    | Provides SKY130 PDK location       |

---

### 5. Flow Stages

OpenLane automatically executes:

1. RTL Elaboration
2. Logic Synthesis (Yosys)
3. Floorplanning
4. Power Distribution Network
5. Placement
6. Clock Tree Synthesis
7. Routing
8. DRC Checks
9. LVS Checks
10. GDSII Generation

---

### 6. View Layout in Magic

Exit Docker:

```bash
exit
```

Set PDK:

```bash
export PDK_ROOT=$HOME/OpenLane/pdks
```

Navigate to final layout:

```bash
cd ~/OpenLane/designs/uart_obd/runs/RUN_XXXX/results/final/mag
```

Launch Magic:

```bash
magic -T $PDK_ROOT/sky130A/libs.tech/magic/sky130A.tech uart_obd.mag
```

---

### 7. Important Files

| File         | Purpose                     |
| ------------ | --------------------------- |
| config.json  | OpenLane configuration      |
| uart_obd.v   | RTL design source           |
| uart_obd.mag | Magic layout                |
| uart_obd.gds | Final GDSII file            |
| reports/     | Timing, area, power reports |

---

## Configuration Used

```json
{
  "DESIGN_NAME": "uart_obd",
  "VERILOG_FILES": "dir::../../src/uart/uart_obd.v",
  "CLOCK_PORT": "clk",
  "CLOCK_PERIOD": 20.0,
  "FP_SIZING": "relative",
  "FP_CORE_UTIL": 35,
  "PL_TARGET_DENSITY": 0.60,
  "RUN_HEURISTIC_DIODE_INSERTION": 1,
  "DIODE_ON_PORTS": "in"
}
```

---

## Notes

* Use relative paths inside config.json.
* Do not commit OpenLane run directories to Git.
* Add `openlane/*/runs/` to `.gitignore`.
* Generated reports can be archived separately if required.

---



