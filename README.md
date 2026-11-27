# CODESYS 电子凸轮追剪 Demo — 项目总纲

## 1. 项目定位

基于 **CODESYS V3.5 SP22 + SoftMotion**，用 **ST 结构化文本**搭建的多轴电子凸轮追剪控制**框架 Demo**。

模拟物料输送主轴 + 切刀从轴，实现三段工艺：**加速追料 → 同步裁切（速比 1:1）→ 减速返回**，并包含凸轮啮合 / 脱开、状态机调度、跟随误差监控与故障复位。

> 边界说明：这是用于面试讲解的控制框架与状态机样机，不是可直接上机的整机程序；轴对象、凸轮表、在线仿真尚未在本机接通。

## 2. 全景架构图



```
┌──────────────────────────────────────────────────────────────┐
│  HMI / 调试变量层  GVL_Main（全局变量表）                        │
│  使能/启动/停止/复位 · 工艺参数 · 轴状态 · 凸轮状态 · 报警位     │
├──────────────────────────────────────────────────────────────┤
│  主状态机  PLC_PRG（ST，挂 MainTask 周期任务）                  │
│  INIT → WAIT_READY → LOAD_CAM → ALIGN → ENGAGE → SYNC_CUT      │
│  → DISENGAGE → RETURN → CYCLE_DONE / FAULT                     │
├───────────────────────┬──────────────────────┬────────────────┤
│ FB_AxisControl        │ FB_CamControl        │ FB_FollowMonitor│
│ 轴使能/回零/停止/复位 │ 凸轮表加载/啮合/脱开 │ 跟随误差/位置偏差│
│ 状态采集(占位)         │ 同步区判断/指令位置  │ 阈值报警        │
├───────────────────────┴──────────────────────┴────────────────┤
│  SoftMotion / PLCopen 运动库  MC_Power · MC_Home · MC_Stop     │
│  MC_Reset · MC_CamTableSelect · MC_CamIn · MC_CamOut           │
├──────────────────────────────────────────────────────────────┤
│  设备层  CODESYS Control Win V3 x64（软 PLC，仿真）             │
│  主轴 MasterAxis · 从轴 SlaveAxis · 三段凸轮表（Cam Editor）    │
└──────────────────────────────────────────────────────────────┘
```

### 信号流向



```
HMI 参数(bEnableSystem / bStartCycle / 阈值…)
        │
        ▼
PLC_PRG 状态机（按当前状态发命令脉冲）
        ├──► FB_AxisControl  ──► 使能/回零/停止两轴，回传轴状态
        ├──► FB_CamControl   ──► 选表/啮合/脱开，回传凸轮状态与指令位置
        └──► FB_FollowMonitor ──► 算跟随误差/同步偏差，超限报警回送状态机
        │
        ▼
报警/故障位 ──► 状态机进入 ST_FAULT，脱开凸轮、停从轴，复位后回 WAIT_READY
```

## 3. 状态机总纲



| 状态              | 名称    | 进入条件       | 退出 / 迁移                                                     |
| --------------- | ----- | ---------- | ----------------------------------------------------------- |
| `ST_INIT`       | 初始化   | 上电起步       | `bEnableSystem=TRUE` → `ST_WAIT_READY`                      |
| `ST_WAIT_READY` | 等待就绪  | 已使能        | 两轴使能且回零完成 → `ST_LOAD_CAM`；任一故障 / 报警 → `ST_FAULT`            |
| `ST_LOAD_CAM`   | 加载凸轮表 | 就绪         | `bCamLoaded=TRUE` → `ST_ALIGN`；轴故障 → `ST_FAULT`             |
| `ST_ALIGN`      | 对齐起点  | 表已加载       | 从轴位置接近啮合起点 → `ST_ENGAGE`                                    |
| `ST_ENGAGE`     | 凸轮啮合  | 对齐完成       | `bCamEngaged=TRUE` → `ST_SYNC_CUT`；轴故障 → `ST_FAULT`         |
| `ST_SYNC_CUT`   | 同步裁切  | 已啮合        | 同步区且无报警、节拍到 → `ST_DISENGAGE`；报警 / 故障 → `ST_FAULT`           |
| `ST_DISENGAGE`  | 脱开凸轮  | 裁切完成       | `bCamDisengaged=TRUE` → `ST_RETURN`                         |
| `ST_RETURN`     | 切刀返回  | 已脱开        | 从轴回到起点 → `ST_CYCLE_DONE`                                    |
| `ST_CYCLE_DONE` | 单循环完成 | 返回到位       | `bStartCycle` → 下一循环 `ST_LOAD_CAM`；`bStopCycle` → `ST_INIT` |
| `ST_FAULT`      | 故障    | 任一报警 / 轴故障 | 复位条件满足（无故障、无报警）→ `ST_WAIT_READY`                            |

### 状态流转图



```mermaid
stateDiagram-v2
    [*] --> ST_INIT
    ST_INIT --> ST_WAIT_READY: 系统使能
    ST_WAIT_READY --> ST_LOAD_CAM: 两轴使能+回零完成
    ST_WAIT_READY --> ST_FAULT: 故障/报警
    ST_LOAD_CAM --> ST_ALIGN: 凸轮表已加载
    ST_LOAD_CAM --> ST_FAULT: 轴故障
    ST_ALIGN --> ST_ENGAGE: 对齐啮合起点
    ST_ENGAGE --> ST_SYNC_CUT: 凸轮已啮合
    ST_ENGAGE --> ST_FAULT: 轴故障
    ST_SYNC_CUT --> ST_DISENGAGE: 同步节拍完成
    ST_SYNC_CUT --> ST_FAULT: 误差超限/轴故障
    ST_DISENGAGE --> ST_RETURN: 已脱开
    ST_RETURN --> ST_CYCLE_DONE: 回到起点
    ST_CYCLE_DONE --> ST_LOAD_CAM: 启动下一循环
    ST_CYCLE_DONE --> ST_INIT: 停止循环
    ST_FAULT --> ST_WAIT_READY: 复位条件满足
```

## 4. 模块与文件职责



| 对象 / 文件            | 类型     | 职责                               |
| ------------------ | ------ | -------------------------------- |
| `E_States`         | 枚举 DUT | 状态机 10 个状态                       |
| `E_AxisType`       | 枚举 DUT | 轴类型：`AXIS_MASTER` / `AXIS_SLAVE` |
| `GVL_Main`         | 全局变量表  | 工艺参数、轴状态、凸轮状态、报警位、状态机变量、命令脉冲     |
| `FB_AxisControl`   | 功能块    | 单轴使能、回零、停止、故障复位，状态采集（当前为仿真占位）    |
| `FB_CamControl`    | 功能块    | 选凸轮表、啮合、脱开，同步区判断、从轴指令位置与偏差计算     |
| `FB_FollowMonitor` | 功能块    | 跟随误差、主从同步偏差计算，按阈值产生两路报警          |
| `PLC_PRG`          | 主程序    | 调度三个 FB，跑主状态机，命令脉冲回写             |

### 关键监控量与阈值



| 监控量            | 含义                    | 默认阈值                       | 超限处理                       |
| -------------- | --------------------- | -------------------------- | -------------------------- |
| `rFollowError` | 从轴实际 − 从轴指令           | `rMaxFollowError = 2.0 mm` | 进 FAULT，检查曲线 / 机械间隙 / 伺服参数 |
| `rCamError`    | 主从按速比折算位置差            | `rMaxCamPosError = 3.0 mm` | 检查啮合起点、凸轮表、速比方向            |
| 轴错误位           | 伺服报警 / 超速 / 限位 / 通讯故障 | —                          | 先脱开凸轮、停从轴，复位后再同步           |

## 5. 当前完成度

### 已完成



* [x] CODESYS V3.5 SP22 Patch 4 干净安装，SoftMotion 组件与软 PLC 服务就位

* [x] 两个枚举 DUT、全局变量表、三个 FB、主程序状态机在工程内搭好

* [x] ST 框架**编译 0 错误 0 警告**，MainTask 已挂载 `PLC_PRG`

* [x] 源码、变量表、凸轮曲线数据、搭建与分区粘贴说明归档完成

### 尚未接通（后续操作清单）



* [ ] 在设备树补建主轴 `MasterAxis`、从轴 `SlaveAxis` 两个 SoftMotion/PLCopen 轴对象

* [ ] 把 `FB_AxisControl` 内 `MC_Power/MC_Home/MC_Stop/MC_Reset` 的轴引脚接到上述轴对象；当前 `rActPos/rActVel` 为占位，需改读轴实际位置 / 速度

* [ ] 用 Cam Editor 按 `docs/凸轮表说明.csv` 建三段凸轮表，并绑定 `MC_CamTableSelect` 的表号

* [ ] 登录 Control Win V3 x64 软 PLC，下载工程，在线监控状态流转与误差曲线

* [ ] 联调：使能系统 → 回零 → 启动循环，核对同步区速比 1:1 与跟随误差

* [ ] 可选扩展：光电标记校正、裁切长度在线调整、收放卷张力同步、历史误差报表

## 6. 目录索引



```
Codesys追剪Demo/
├── README.md                     本文件：项目总纲 + 架构 + 完成度
├── src/                          原始 ST 源码（整文件版）
│   ├── GVL_Main.st
│   ├── FB_AxisControl.st
│   ├── FB_CamControl.st
│   ├── FB_FollowMonitor.st
│   └── PLC_PRG.st
├── codesys_paste/                按 POU 拆分的粘贴版（01→07 顺序）
│   ├── 01_DUT_E_States.txt
│   ├── 02_DUT_E_AxisType.txt
│   ├── 03_GVL_Main.txt
│   ├── 04_FB_AxisControl.txt
│   ├── 05_FB_CamControl.txt
│   ├── 06_FB_FollowMonitor.txt
│   └── 07_PLC_PRG.txt
├── docs/
│   ├── 项目说明.md               一页说明 + 简历写法 + 面试讲解要点
│   ├── 变量表.md                 HMI/轴/凸轮/报警变量对照
│   ├── 凸轮表说明.csv            三段凸轮曲线主从位置数据
│   ├── 搭建教程.md               新建工程到分区粘贴的分步教程
│   └── FB分区粘贴清单.md          各 FB 声明表 + 主体段对照（排错用）
└── 追剪Demo.project/             早期工程骨架（设备/应用/源码映射，非保证可编译）
```

## 7. 面试讲解口径



* **工艺**：追剪刀做往复运动，同步区跟料走；区别于飞剪的连续旋转同步。

* **啮合前提**：凸轮啮合前必须先对齐起点，否则切入瞬间位置偏差大。

* **误差排查分三类**：凸轮曲线问题、机械间隙 / 负载问题、伺服参数问题。

* **同步区要点**：刀速等于料速，速比方向不能反。

* **故障原则**：先脱开凸轮、停止从轴，再排查原因，禁止带故障继续同步。