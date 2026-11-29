# EarPods Authenticity Check

用 Windows 自带的 PowerShell 读取 Apple 数字款 EarPods（Lightning / USB-C 接口）上报的 USB 设备描述符，交叉验证序列号，辅助判断真伪。

## 为什么这个方法有效

3.5 mm 模拟款 EarPods 内部没有芯片，只能靠肉眼比对做工。而 **Lightning / USB-C 数字款**插头里有一颗 DAC 芯片（例如 Cirrus Logic 338S00409），它会像 U 盘一样向电脑上报一组 USB 描述符，其中包含：

- **VID** — 厂商 ID，`05AC` 注册给 Apple, Inc.
- **PID** — 产品 ID，`110B` 对应 Lightning EarPods
- **iSerialNumber** — 设备序列号
- **iProduct** — 产品名字符串

Windows 会把序列号放进设备实例 ID 的最后一段，所以不需要第三方工具就能读出来：

```
USB\VID_05AC&PID_110B\YOUR_SERIAL
                      └──────┘
                       序列号
```

仿品若要骗过这个检查，需要在三个独立位置同时做到：芯片内烧录真实序列号、线缆激光刻字、包装印刷。这在百元级配件上不现实，因此**三处序列号一致是比外观比对强得多的证据**。

## 适用范围

| 型号 | 能否用本脚本 |
| --- | --- |
| EarPods（Lightning 接头） | 可以 |
| EarPods（USB-C 接头） | 可以（PID 可能不同，需人工核对） |
| EarPods（3.5 mm 模拟款） | 不可以，内部无芯片 |
| AirPods 系列 | 不可以，用 iPhone 蓝牙设置查看序列号 |

## 使用方法

1. 把耳机插到电脑 USB 口（Lightning 款需要 USB-C/Lightning 转接或直接插有 Lightning 口的老 Mac）。
2. 在项目目录打开 PowerShell，执行：

```powershell
.\Check-EarPods.ps1
```

如果提示"执行策略"限制，改用：

```powershell
powershell -ExecutionPolicy Bypass -File .\Check-EarPods.ps1
```

3. 若已知线缆上的序列号，可直接自动比对：

```powershell
.\Check-EarPods.ps1 -ExpectedSerial "YOUR_SERIAL"
```

## 输出示例

```
[1/3] 枚举 Apple USB 设备 (VID_05AC) ...
[2/3] 读取 USB 描述符信息 ...

厂商 ID (VID)     : 05AC  = Apple, Inc. [OK]
产品 ID (PID)     : 110B  = EarPods (Lightning) [OK]
序列号 (iSerial)  : YOUR_SERIAL
设备名 (iProduct) : EarPods
硬件版本 (REV)    : 0110
接口编号          : 00, 03
实例 ID           : USB\VID_05AC&PID_110B\YOUR_SERIAL

[3/3] 判定 ...
序列号交叉比对：与线缆刻字/包装一致 [OK]

结论：所有自动检查项通过。
若序列号与线缆刻字、包装印刷三处一致，可判定为正品。
```

## 手动命令（不想跑脚本时）

```powershell
# 找出所有 Apple USB 设备
Get-PnpDevice -PresentOnly |
  Where-Object { $_.InstanceId -like "USB\VID_05AC*" } |
  Format-List FriendlyName, InstanceId, Status

# 读取产品名与硬件 ID
$id = 'USB\VID_05AC&PID_110B\YOUR_SERIAL'
Get-PnpDeviceProperty -InstanceId $id |
  Where-Object { $_.KeyName -match 'BusReported|HardwareIds' } |
  Format-List
```

字段说明：

- `USB\VID_05AC&PID_110B\SERIAL` — 末段是 USB 描述符里的 iSerialNumber，即序列号
- `MI_00` — 音频流接口
- `MI_03` — 线控按键（HID）接口，Windows 显示为"USB 输入设备"
- `DEVPKEY_Device_Manufacturer` — 这个值来自 Windows 驱动 INF，不是设备描述符，**显示"(标准 USB 主控制器)"是正常的**，不代表假货
- `DEVPKEY_Device_BusReportedDeviceDesc` — 来自设备描述符的 iProduct，真正可信的产品名

## 局限性与注意事项

- VID / PID 可以被仿冒芯片烧录，序列号也能被复制，所以**单一字段不能定真伪**，必须三处比对。
- 有第三方产品（如 JKY Technology Q2A）盗用过 `05ac:110b`，其上报的制造商名和产品名与苹果不同，且序列号为 14 位纯数字——遇到这种直接判假。
- `checkcoverage.apple.com` 对 EarPods 这类随机配件**可能查不到保修记录**，查不到不等于假货；但如果查到信息不匹配，是风险信号。
- 想 100% 确认可去 Apple Store 让店员用内部工具查询，或拆机查看是否有 Cirrus Logic 338S00409 定制芯片（会破坏耳机）。

## License

MIT
