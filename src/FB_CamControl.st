(*
=====================================================================
  FB_CamControl  电子凸轮控制功能块
  职责：
    1. 加载凸轮表 CamTable
    2. 凸轮啮合 Engage（主从建立同步关系）
    3. 凸轮脱开 Disengage
    4. 读取同步区状态、凸轮指令位置
  追剪凸轮表三段：
    段 1  加速追料：从轴追上物料速度
    段 2  同步裁切：主从速比 1:1，完成裁切
    段 3  减速返回：切刀回到啮合起点，等待下一循环
=====================================================================
*)

FUNCTION_BLOCK FB_CamControl

VAR_INPUT
    bLoadCam        : BOOL;         (* 加载凸轮表 *)
    bEngageCam      : BOOL;         (* 啮合凸轮 *)
    bDisengageCam   : BOOL;         (* 脱开凸轮 *)
    rMasterPos      : LREAL;        (* 当前主轴位置 *)
    rSlavePos       : LREAL;        (* 当前从轴位置 *)
    rSyncRatio      : LREAL;        (* 同步区速比 *)
END_VAR

VAR_OUTPUT
    bLoaded         : BOOL;
    bEngaged        : BOOL;
    bDisengaged     : BOOL;
    bInSyncZone     : BOOL;
    rCmdSlavePos    : LREAL;
    rCamError       : LREAL;
END_VAR

VAR
    fbCamTable      : MC_CamTableSelect;
    fbCamEngage     : MC_CamIn;
    fbCamDisengage  : MC_CamOut;
    iCamTableIndex  : INT := 1;
END_VAR

(* ---- 选择并加载凸轮表 ---- *)
fbCamTable(
    Axis            := AXIS_SLAVE,
    Master          := AXIS_MASTER,
    CamTableID      := iCamTableIndex,
    Execute         := bLoadCam
);
bLoaded := fbCamTable.Done;

(* ---- 凸轮啮合 ---- *)
fbCamEngage(
    Master          := AXIS_MASTER,
    Slave           := AXIS_SLAVE,
    Execute         := bEngageCam AND bLoaded,
    StartMode       := MC_START_POSITION,
    MasterPosition  := rMasterPos,
    SlavePosition   := rSlavePos,
    SyncRatio       := rSyncRatio
);
bEngaged := fbCamEngage.InSync;

(* ---- 凸轮脱开 ---- *)
fbCamDisengage(
    Slave           := AXIS_SLAVE,
    Execute         := bDisengageCam,
    Deceleration    := 100.0
);
bDisengaged := fbCamDisengage.Done;

(* ---- 同步区判断：从轴速度与主轴速度接近，且凸轮已啮合 ---- *)
bInSyncZone := bEngaged
               AND ABS(rSlavePos - rMasterPos * rSyncRatio) <= rMaxCamPosError;

(* ---- 凸轮指令位置（仿真占位，实际由 Cam Editor 曲线插值给出） ---- *)
rCmdSlavePos := rMasterPos * rSyncRatio;

(* ---- 凸轮位置偏差 ---- *)
rCamError := ABS(rSlavePos - rCmdSlavePos);

END_FUNCTION_BLOCK
