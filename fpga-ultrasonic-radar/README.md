# FPGA Ultrasonic Radar

A real-time ultrasonic radar built entirely in Verilog on a Terasic DE2i-150. A servo sweeps an HC-SR04 sensor, and the FPGA draws each detected object on a radar-style LCD.

![System Architecture](docs/FPGA_System.png)

## Overview
- The servo sweeps from 15° to 165°, measuring distance at every degree (range 60 cm).
- A 2.0" SPI LCD shows a live radar with a sweep line, a fading trail, object blips and an info panel.
- Readings in range are confirmed with three pings, and the median is kept to reject noise.
- **Lock and hold** stops the sweep on a detected object until it leaves.
- **Motion mode** remembers the room from the last sweep and alerts only on objects that moved.
- The buzzer beeps faster as an object gets closer, like a parking sensor.
- Distance and angle are also shown on the board's 7-segment displays.

![Verilog modules](docs/block_diagram.svg)

## Hardware
| Part | Notes |
|---|---|
| Terasic DE2i-150 | Cyclone IV GX FPGA, 50 MHz clock |
| HC-SR04 ultrasonic sensor | ECHO goes through a 1 kΩ / 2 kΩ voltage divider |
| MG996R servo | SG90 also works |
| 2.0" ST7789 SPI LCD | 320 × 240 |
| Active buzzer module | Low-level trigger |
| Battery pack | 5–6 V, 2–3 A, powers the servo and sensor |
| 1 kΩ + 2 kΩ resistors, breadboard, jumpers | |

![Verilog modules](docs/pin_layout.png)

Full pin list: [docs/pinout.md](docs/pinout.md)


## Built With
Verilog · Intel Quartus Prime · DE2i-150 (Cyclone IV GX)

## Getting Started
1. Create a Quartus project for the DE2i-150 (device `EP4CGX150DF31C7`).
2. Add every file in `hdl/` to the project.
3. Set **Top-level entity** to `radar2` (**Assignments → Settings → General**).
4. Import the pins: **Assignments → Import Assignments** → `quartus/radar2_pins.csv`.
5. Compile, then program the board with **Tools → Programmer**.
6. Wire the parts as shown above and power the breadboard from the battery pack.

The screen takes about 2 seconds to draw, then the sweep starts.

## Controls
| Control | Function |
|---|---|
| `KEY[0]` | Reset. The first sweep afterwards learns the room. |
| `SW[0]` up | Lock and hold on a detected object |
| `SW[1]` up | Mute the buzzer |
| `SW[2]` up | Motion mode: only moving objects alert, beep or lock |
| `HEX2–HEX0` | Distance (cm) |
| `HEX6–HEX4` | Angle (degrees) |
| `LEDG[0]` / `LEDG[1]` | Echo signal / alert |
| `LEDR[0]` / `LEDR[1]` | Locked / muted |

![LCD screen](docs/screen.png)

## How It Works
```mermaid
flowchart LR
    A[Move servo<br>1 degree] --> B[Wait 40 ms<br>to settle]
    B --> C[Ping sensor]
    C -->|object in range| D[2 more pings,<br>keep the median]
    C -->|nothing| E
    D --> E[Compare with<br>last sweep]
    E --> F[Draw line on LCD,<br>update HEX + buzzer]
    F -->|SW0 up and object found| G[Lock: stay and<br>keep measuring]
    G -->|object gone| A
    F --> A
```

## Tuning
Settings are `localparam` values near the top of `hdl/radar2.v`:

| Setting | Default | What it changes |
|---|---|---|
| `MIN_ANG` / `MAX_ANG` | 15 / 165 | Sweep limits (degrees) |
| `MAX_CM` | 40 | Detection range (cm) |
| `MOTION_CM` | 10 | Change in distance that counts as moving |
| `LOCK_WIN` | 20 | How far a locked object may move (cm) |
| `SETTLE` | 40 ms | Servo settle time per step |
| `MIRROR` | 0 | Set to 1 if the screen sweeps the wrong way |

If the LCD image is mirrored or upside down, change `8'h60` at ROM index 7 in `lcd_radar.v` to `8'hA0`, `8'h20` or `8'hE0`.

## Notes
- The battery's GND must connect to JP3 pin 12 (shared ground). Never connect the battery's +5V to the FPGA board.
- The buzzer module's VCC goes on 3.3 V (JP3 pin 29). On 5 V it cannot be switched off.
- Quartus may show timing warnings for `lcd_radar.v`. They do not affect operation.
- Tested on: Quartus Prime Lite 20.1 DE2i-150

## Team
Built for **ELET 3405 (Microprocessor Architecture)** at the University of Houston by
Andrew Celi · Hoan Do · Alfonso Salas · Jay Sorto

## Acknowledgements
- [Radar System Using Ultrasonic Sensor](https://www.hackster.io/rithikkaparthi/radar-system-using-ultrasonic-sensor-6c71fa) (Hackster.io)
- [deoxys26/RADAR_SYSTEM](https://github.com/deoxys26/RADAR_SYSTEM)
- [Ultrasonic radar video reference](https://www.youtube.com/watch?v=Jg3R0BAhWNs)

## License
MIT. See [LICENSE](LICENSE).
