# NeoRuler BLE protocol

Source: decompiled Meazor Android app `com.yufei.robbiva` v3.2.15 (classes `BleHelper`, `WriteData`, `ReadData`, `No`, `DataParserUtil`).
Status: frame format, checksum, `10`, `B0`, `B6`, `B7` **confirmed on the device** (2026-12-02). `01` frames and the effect of the ruler's on-screen unit/scale not yet seen.

## GATT
| UUID | Role |
|---|---|
| `0000fff0-…-00805f9b34fb` | Service |
| `0000fff1-…` | **Write** commands here |
| `0000fff2-…` | **Notify**: replies and measurements arrive here |

Device advertises as `NeoRuler` (service `af30` in the advert).

## Frame format
Frames are **ASCII text of hex digits**, not raw bytes:

```
"AB" + NO (2 hex) + CONTENT (hex, any length) + CHK (2 hex)
CHK = NO xor every CONTENT byte
```
Examples: `AB0404` (get firmware), `AB1010` (get battery), `ABB0B0` (get params), `ABB601B7` (data switch ON), `ABB600B6` (OFF).

## Commands relevant to the NeoRuler
| NO | Name | Content | Reply content |
|---|---|---|---|
| `01` | ROLLER (device→app) | – | 12 hex: 4 flag chars + 8 hex distance in **0.1 mm**. Whole frame is 18 chars |
| `04` | Get firmware version | – | hex version |
| `10` | Get battery | – | level 0–4 (app shows ×25 %) |
| `B0` | Get device params | – | scaleValue1(8) scaleValue2(8) rotation(2) scaleSetting(2) powerSetting(2) theme RGB×3 (18) |
| `B1` | Set scale model | … | |
| `B2` | Set scale setting | value+1 (2 hex) | echo |
| `B3` | Set rotation setting | value+1 (2 hex) | echo |
| `B4` | Set power setting | value+1 (2 hex) | echo |
| `B5` | Set theme | 3×RGB (18 hex) | echo |
| `B6` | Data switch | `01` on / `00` off | echo (confirmed on device) |
| `B7` | Read live distance (poll every 800 ms after `B6 01`, as the app does) | – | 8 hex distance in **0.01 mm** (confirmed: `000003E9` = 1001 = 10.01 mm while the ruler screen showed 10 mm). Real-world distance: does **not** change with the unit or scale chosen on the ruler. Ruler still answers after it sends `B6 00` itself |
| `08` | Change language | value+1 | |

### `B0` settings fields (from the app's settings screen)
| Field | Values |
|---|---|
| scaleSetting | scale **family**: 1 METRIC-ARCH, 2 METRIC-ENG I, 3 METRIC-ENG II, 4 METRIC-MAP, 5 US-ARCH, 6 US-ENG I, 7 US-ENG II, 8 US-MAP |
| rotation | 1 Standard, 2 Caliper |
| powerSetting | index into the app's power/sleep list (value−1) |
| scaleValue1 / scaleValue2 | always equal; **change when the unit/scale is changed on the ruler**. Seen: 100, 10 000, 1 000 000, 42 949 672 (`028F5C28`). Mapping to unit/scale not yet decoded |
| theme | three RGB colours |

The app reads **no field for the unit (mm/cm/in) or the individual scale (e.g. 1:100)** chosen on the ruler's screen. `B7` distances are real-world 0.01 mm.

**Do not send:** `09` factory reset, `05`/`06`/`07` firmware upgrade.
