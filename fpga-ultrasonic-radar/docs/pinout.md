# Pinout

All pins use the **2.5 V** I/O standard, matching the project's Pin Planner. To set them all at once, import [`quartus/radar2_pins.csv`](../quartus/radar2_pins.csv) with **Assignments → Import Assignments**.

## JP3 header (external parts)

| JP3 pin | Signal | FPGA pin | Connects to |
|---|---|---|---|
| 1 | `TRIG` | PIN_G16 | HC-SR04 TRIG |
| 2 | `ECHO` | PIN_F17 | HC-SR04 ECHO, through the 1 kΩ / 2 kΩ divider |
| 3 | `SERVO` | PIN_D18 | Servo signal (orange) |
| 4 | `LCD_SCL` | PIN_F18 | LCD SCL |
| 5 | `LCD_SDA` | PIN_D19 | LCD SDA |
| 6 | `LCD_RES` | PIN_K21 | LCD RST |
| 7 | `LCD_DC` | PIN_F19 | LCD DC |
| 8 | `LCD_CS` | PIN_K22 | LCD CS |
| 9 | `LCD_BLK` | PIN_B21 | LCD BL |
| 10 | `BUZZER` | PIN_C21 | Buzzer I/O |
| 11 | 5V | | LCD VDD |
| 12 | GND | | LCD GND + breadboard GND rail |
| 29 | 3.3V | | Buzzer VCC |
| 30 | GND | | Buzzer GND |

### ECHO voltage divider
```
HC-SR04 ECHO ──[1 kΩ]──●── JP3 pin 2
                       │
                    [2 kΩ]
                       │
                   GND rail
```

### Breadboard power
| Rail | Connects to |
|---|---|
| +5V | Battery +, HC-SR04 VCC, servo red |
| GND | Battery −, HC-SR04 GND, servo brown, bottom of the 2 kΩ resistor, JP3 pin 12 |

## On-board controls

| Signal | FPGA pin | Signal | FPGA pin |
|---|---|---|---|
| `CLOCK_50` | PIN_AJ16 | `LEDG[0]` | PIN_AA25 |
| `KEY[0]` | PIN_AA26 | `LEDG[1]` | PIN_AB25 |
| `SW[0]` | PIN_V28 | `LEDR[0]` | PIN_T23 |
| `SW[1]` | PIN_U30 | `LEDR[1]` | PIN_T24 |
| `SW[2]` | PIN_V21 | | |

## 7-segment displays

| Segment | HEX0 | HEX1 | HEX2 | HEX4 | HEX5 | HEX6 |
|---|---|---|---|---|---|---|
| [0] | E15 | G14 | G8 | A14 | D3 | B9 |
| [1] | E12 | B13 | G7 | A13 | A10 | B10 |
| [2] | G11 | G13 | F7 | C7 | A9 | C8 |
| [3] | F11 | F12 | AG30 | C6 | A7 | C9 |
| [4] | F16 | G12 | F6 | C5 | A6 | D8 |
| [5] | D16 | J9 | F4 | C4 | A11 | D9 |
| [6] | F14 | G10 | F10 | C3 | B6 | E9 |

HEX2–HEX0 show distance in cm. HEX6–HEX4 show the angle in degrees.
