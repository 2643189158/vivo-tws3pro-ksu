# 控制器固件 X200 Ultra vs iQOO 13 对照

## 版本串

| 固件 | X200U | IQ13 | 一致 |
|---|---|---|---|
| `brhbtfw10.ver` | `BTFW.BRAHMA.1.0.0-00244-PATCH-1_DEF` | `BTFW.BRAHMA.1.0.0-00244-PATCH-1_DEF` | True |
| `brhbtfw20.ver` | `BTFW.BRAHMA.2.0.0-00295-PATCHZ-1.96065.20_DEF` | `BTFW.BRAHMA.2.0.0-00295-PATCHZ-1.96065.21_DEF` | False |
| `brhperifw10.ver` | `BTFW.BRAHMA.1.0.0-00244-PATCH-1_DEF` | `BTFW.BRAHMA.1.0.0-00244-PATCH-1_DEF` | True |
| `brhperifw20.ver` | `BTFW.BRAHMA.2.0.0-00295-PATCHZ-1.96065.20_DEF` | `BTFW.BRAHMA.2.0.0-00295-PATCHZ-1.96065.21_DEF` | False |
| `gngbtfw10.ver` | `BTFW.GANGES.1.0.0-00348-PATCH-1_DEF` | `BTFW.GANGES.1.0.0-00348-PATCH-1_DEF` | True |
| `gngbtfw20.ver` | `BTFW.GANGES.2.0.0-00355-PATCHZ-2_DEF` | `BTFW.GANGES.2.0.0-00355-PATCHZ-2_DEF` | True |
| `gnguwbfw10.ver` | `BTFW.GANGES.1.0.0-00348-PATCH-1_DEF` | `BTFW.GANGES.1.0.0-00348-PATCH-1_DEF` | True |
| `gnguwbfw20.ver` | `BTFW.GANGES.2.0.0-00355-PATCHZ-2_DEF` | `BTFW.GANGES.2.0.0-00355-PATCHZ-2_DEF` | True |

## 二进制哈希比对

完全相同 124/141；不同 17/141。

### 不同的固件/NVM（仅 BRAHMA 2.0 系列）

| 文件 | X200U 大小 | IQ13 大小 |
|---|---:|---:|
| `brhbtfw20.mbn` | 235916 | 235952 |
| `brhbtfw20.tlv` | 222776 | 222812 |
| `brhbtfw20.ver` | 45 | 45 |
| `brhbtnv20.b2e` | 13189 | 13189 |
| `brhbtnv20.b34` | 13297 | 13297 |
| `brhbtnv20.b35` | 13297 | 13297 |
| `brhbtnv20.b36` | 13297 | 13297 |
| `brhbtnv20.b37` | 13297 | 13297 |
| `brhbtnv20.b38` | 13297 | 13297 |
| `brhbtnv20.b39` | 13297 | 13297 |
| `brhbtnv20.b3e` | 13189 | 13189 |
| `brhbtnv20.b41` | 13297 | 13297 |
| `brhbtnv20.bin` | 13297 | 13297 |
| `brhperifw20.mbn` | 26064 | 26064 |
| `brhperifw20.tlv` | 19884 | 19884 |
| `brhperifw20.ver` | 45 | 45 |
| `brhperinv20.bin` | 741 | 741 |

### 完全相同的固件/NVM（GANGES 全系列 + BRAHMA 1.0 系列）

- `brhbtfw10.tlv` (225100 B)
- `brhbtfw10.ver` (35 B)
- `brhbtnv10.b02` (11569 B)
- `brhbtnv10.b03` (11569 B)
- `brhbtnv10.b04` (11673 B)
- `brhbtnv10.b05` (11569 B)
- `brhbtnv10.b06` (11673 B)
- `brhbtnv10.b07` (11673 B)
- `brhbtnv10.b08` (11673 B)
- `brhbtnv10.b09` (11673 B)
- `brhbtnv10.b0a` (11673 B)
- `brhbtnv10.b0b` (11673 B)
- `brhbtnv10.b0c` (11569 B)
- `brhbtnv10.b0d` (11673 B)
- `brhbtnv10.b0e` (11673 B)
- `brhbtnv10.b0f` (11673 B)
- `brhbtnv10.b10` (11673 B)
- `brhbtnv10.b11` (11673 B)
- `brhbtnv10.b12` (11569 B)
- `brhbtnv10.b13` (11673 B)
- `brhbtnv10.b14` (11673 B)
- `brhbtnv10.b15` (11569 B)
- `brhbtnv10.b16` (11673 B)
- `brhbtnv10.b17` (11673 B)
- `brhbtnv10.b18` (11673 B)
- `brhbtnv10.b19` (11673 B)
- `brhbtnv10.b1a` (11673 B)
- `brhbtnv10.b1b` (11673 B)
- `brhbtnv10.b1c` (11673 B)
- `brhbtnv10.b1d` (11569 B)
- `brhbtnv10.b1e` (11569 B)
- `brhbtnv10.b1f` (11673 B)
- `brhbtnv10.b20` (11673 B)
- `brhbtnv10.b21` (11673 B)
- `brhbtnv10.b22` (11673 B)
- `brhbtnv10.b23` (11673 B)
- `brhbtnv10.b24` (11673 B)
- `brhbtnv10.b25` (11673 B)
- `brhbtnv10.bin` (11569 B)
- `brhperifw10.mbn` (39142 B)
- `brhperifw10.tlv` (31294 B)
- `brhperifw10.ver` (35 B)
- `brhperinv10.bin` (508 B)
- `gngbtfw10.tlv` (225100 B)
- `gngbtfw10.ver` (35 B)
- `gngbtfw20.mbn` (232436 B)
- `gngbtfw20.ver` (36 B)
- `gngbtnv10.b02` (11569 B)
- `gngbtnv10.b03` (11569 B)
- `gngbtnv10.b04` (11673 B)
- `gngbtnv10.b05` (11569 B)
- `gngbtnv10.b06` (11673 B)
- `gngbtnv10.b07` (11673 B)
- `gngbtnv10.b08` (11673 B)
- `gngbtnv10.b09` (11673 B)
- `gngbtnv10.b0a` (11673 B)
- `gngbtnv10.b0b` (11673 B)
- `gngbtnv10.b0c` (11569 B)
- `gngbtnv10.b0d` (11673 B)
- `gngbtnv10.b0e` (11673 B)
- `gngbtnv10.b0f` (11673 B)
- `gngbtnv10.b10` (11673 B)
- `gngbtnv10.b11` (11673 B)
- `gngbtnv10.b12` (11569 B)
- `gngbtnv10.b13` (11673 B)
- `gngbtnv10.b14` (11673 B)
- `gngbtnv10.b15` (11569 B)
- `gngbtnv10.b16` (11673 B)
- `gngbtnv10.b17` (11673 B)
- `gngbtnv10.b18` (11673 B)
- `gngbtnv10.b19` (11673 B)
- `gngbtnv10.b1a` (11673 B)
- `gngbtnv10.b1b` (11673 B)
- `gngbtnv10.b1c` (11673 B)
- `gngbtnv10.b1d` (11569 B)
- `gngbtnv10.b1e` (11569 B)
- `gngbtnv10.b1f` (11673 B)
- `gngbtnv10.b20` (11673 B)
- `gngbtnv10.b21` (11673 B)
- `gngbtnv10.b22` (11673 B)
- `gngbtnv10.b23` (11673 B)
- `gngbtnv10.b24` (11673 B)
- `gngbtnv10.b25` (11673 B)
- `gngbtnv10.bin` (11569 B)
- `gngbtnv20.b11` (13399 B)
- `gngbtnv20.b24` (13399 B)
- `gngbtnv20.b25` (13399 B)
- `gngbtnv20.b26` (13399 B)
- `gngbtnv20.b27` (13399 B)
- `gngbtnv20.b29` (13399 B)
- `gngbtnv20.b2a` (13399 B)
- `gngbtnv20.b2b` (13399 B)
- `gngbtnv20.b2c` (13399 B)
- `gngbtnv20.b2d` (13399 B)
- `gngbtnv20.b2e` (13291 B)
- `gngbtnv20.b2f` (13399 B)
- `gngbtnv20.b30` (13399 B)
- `gngbtnv20.b31` (13399 B)
- `gngbtnv20.b32` (13399 B)
- `gngbtnv20.b33` (13399 B)
- `gngbtnv20.b3a` (13399 B)
- `gngbtnv20.b3b` (13399 B)
- `gngbtnv20.b3c` (13399 B)
- `gngbtnv20.b3d` (13399 B)
- `gngbtnv20.b3e` (13291 B)
- `gngbtnv20.b3f` (13399 B)
- `gngbtnv20.b40` (13399 B)
- `gngbtnv20.b42` (13399 B)
- `gngbtnv20.b43` (13399 B)
- `gngbtnv20.bin` (13399 B)
- `gngperifw10.mbn` (39142 B)
- `gngperifw10.tlv` (31294 B)
- `gngperifw20.mbn` (26064 B)
- `gngperifw20.tlv` (19884 B)
- `gngperinv10.bin` (508 B)
- `gngperinv20.bin` (741 B)
- `gnguwbfw10.mbn` (223436 B)
- `gnguwbfw10.ver` (35 B)
- `gnguwbfw20.mbn` (156921 B)
- `gnguwbfw20.ver` (36 B)
- `gnguwbnv10.b1a` (7251 B)
- `gnguwbnv10.bin` (7159 B)
- `gnguwbnv20.b2a` (9653 B)
- `gnguwbnv20.bin` (9653 B)
