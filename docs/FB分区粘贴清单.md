# FB / 主程序 分区纠正清单（当前工程报错 182 个 C0006 用）

## 报错根因
三个 FB 和 PLC_PRG 把**整段代码（FUNCTION_BLOCK 头 + 变量声明 + 主体调用）一把贴进了下方 ST 主体区**，上方声明表是空的。编译器在声明位置读到 `:=` 赋值，于是报 C0006；找不到 CASE 标签报 C0011。
全局变量 GVL_Main 已经建好，**不是缺全局变量**。

## CODESYS FB 编辑器分区（对照看）
- **上方 = 声明区**：顶部有 `INPUT / OUTPUT / VAR` 标签页，表格列：名称、类型、注释。这里只填变量，不写调用和赋值。
- **下方 = ST 主体区**：写功能块调用和赋值语句。
- `FUNCTION_BLOCK xxx`、`END_FUNCTION_BLOCK`、`VAR_INPUT...END_VAR` 这些头尾**都不用贴**，编辑器自带。

## 一、FB_AxisControl

### 声明表（上方）
INPUT 页：

| 名称 | 类型 | 注释 |
|---|---|---|
| bEnableAxis | BOOL | 轴使能命令 |
| bHomeAxis | BOOL | 回零命令 |
| bResetFault | BOOL | 故障复位 |
| bStopAxis | BOOL | 停止轴 |
| eAxisType | E_AxisType | 轴类型 |

OUTPUT 页：

| 名称 | 类型 |
|---|---|
| bEnabled | BOOL |
| bHomeDone | BOOL |
| bError | BOOL |
| bErrorStop | BOOL |
| rActPos | LREAL |
| rActVel | LREAL |

VAR（局部变量）页：

| 名称 | 类型 |
|---|---|
| fbPower | MC_Power |
| fbHome | MC_Home |
| fbReset | MC_Reset |
| fbStop | MC_Stop |
| tmrHome | TON |

### 主体段（下方 ST 区，整段复制）
```
fbReset(
    Execute     := bResetFault
);

fbPower(
    Enable      := bEnableAxis,
    bRegulatorOn:= TRUE,
    bDriveStart := TRUE
);
bEnabled := fbPower.Status;

fbHome(
    Execute     := bHomeAxis AND bEnabled,
    Position    := 0.0
);
bHomeDone := fbHome.Done;

fbStop(
    Execute     := bStopAxis,
    Deceleration:= 100.0,
    Jerk        := 10.0
);

bError  := fbPower.Error OR fbHome.Error OR fbReset.Error;
bErrorStop := fbStop.CommandAborted;
```

## 二、FB_CamControl

### 声明表（上方）
INPUT 页：

| 名称 | 类型 | 注释 |
|---|---|---|
| bLoadCam | BOOL | 加载凸轮表 |
| bEngageCam | BOOL | 啮合凸轮 |
| bDisengageCam | BOOL | 脱开凸轮 |
| rMasterPos | LREAL | 当前主轴位置 |
| rSlavePos | LREAL | 当前从轴位置 |
| rSyncRatio | LREAL | 同步区速比 |

OUTPUT 页：

| 名称 | 类型 |
|---|---|
| bLoaded | BOOL |
| bEngaged | BOOL |
| bDisengaged | BOOL |
| bInSyncZone | BOOL |
| rCmdSlavePos | LREAL |
| rCamError | LREAL |

VAR（局部变量）页：

| 名称 | 类型 | 初始值 |
|---|---|---|
| fbCamTable | MC_CamTableSelect | |
| fbCamEngage | MC_CamIn | |
| fbCamDisengage | MC_CamOut | |
| iCamTableIndex | INT | 1 |

### 主体段（下方 ST 区）
```
fbCamTable(
    Execute         := bLoadCam,
    CamTableID      := iCamTableIndex
);
bLoaded := fbCamTable.Done;

fbCamEngage(
    Execute         := bEngageCam AND bLoaded,
    StartMode       := MC_START_POSITION,
    MasterPosition  := rMasterPos,
    SlavePosition   := rSlavePos,
    SyncRatio       := rSyncRatio
);
bEngaged := fbCamEngage.InSync;

fbCamDisengage(
    Execute         := bDisengageCam,
    Deceleration    := 100.0
);
bDisengaged := fbCamDisengage.Done;

bInSyncZone := bEngaged
               AND ABS(rSlavePos - rMasterPos * rSyncRatio) <= rMaxCamPosError;

rCmdSlavePos := rMasterPos * rSyncRatio;
rCamError := ABS(rSlavePos - rCmdSlavePos);
```

## 三、FB_FollowMonitor

### 声明表（上方）
INPUT 页：

| 名称 | 类型 |
|---|---|
| rSlaveActPos | LREAL |
| rSlaveCmdPos | LREAL |
| rMasterActPos | LREAL |
| rMasterCmdPos | LREAL |
| rFollowLimit | LREAL |
| rCamPosLimit | LREAL |
| bEnableMonitor | BOOL |

OUTPUT 页：

| 名称 | 类型 |
|---|---|
| rFollowError | LREAL |
| rPositionDev | LREAL |
| bFollowAlarm | BOOL |
| bCamPosAlarm | BOOL |

无局部 VAR。

### 主体段（下方 ST 区）
```
rFollowError := rSlaveActPos - rSlaveCmdPos;
rPositionDev := rMasterActPos - rMasterCmdPos;

bFollowAlarm := bEnableMonitor
                AND (ABS(rFollowError) > rFollowLimit);

bCamPosAlarm := bEnableMonitor
                AND (ABS(rPositionDev) > rCamPosLimit);
```

## 四、PLC_PRG（主程序）

### 局部 VAR 表（上方声明区）

| 名称 | 类型 | 初始值 |
|---|---|---|
| fbMaster | FB_AxisControl | |
| fbSlave | FB_AxisControl | |
| fbCam | FB_CamControl | |
| fbMonitor | FB_FollowMonitor | |
| tmrStep | TON | |
| rStepTime | TIME | T#500MS |
| bCycleDone | BOOL | |

### 主体段（下方 ST 区）
见 `codesys_paste\07_PLC_PRG.txt` 中第 1 节"轴基础控制"到第 5 节"命令脉冲回写"的全部主体代码（`fbMaster(` 起，到 `bCmdStopSlave := bStopCycle;` 止）。
注意：PLC_PRG 上方声明区只填上面这 7 个局部变量；全局变量在 GVL_Main，不在 PRG 里重复声明。

## 操作顺序建议
1. 先打开 FB_AxisControl：下方主体区全选删除 → 按上表填好上方声明表 → 把主体段贴进下方。
2. 编译这一个 FB，确认 C0006 消失后，再照做 FB_CamControl、FB_FollowMonitor、PLC_PRG。
3. 若填完仍报 `MC_Power / MC_CamIn ... 未声明`：运动库没带上，在库管理器右键 → 添加库，补 SoftMotion / PLCopen Motion 库。
