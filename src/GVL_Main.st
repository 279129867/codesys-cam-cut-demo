(*
=====================================================================
  GVL_Main  全局变量表
  项目：Codesys 电子凸轮追剪 Demo
  平台：CODESYS V3.5 / SoftMotion（仿真）
  说明：
    1. MasterAxis  模拟物料输送主轴（虚拟轴）
    2. SlaveAxis   模拟切刀从轴（虚拟轴）
    3. CamTable    电子凸轮表：加速追料 -> 同步裁切 -> 减速返回
    4. 跟随误差监控：实际位置 - 理论跟随位置
  注意：
    本工程为仿真框架，轴对象、Cam 表需在 CODESYS 设备树中按
    SoftMotion 轴与 Cam Editor 配置；FB 名称以实际运动库为准。
=====================================================================
*)

VAR_GLOBAL

    (* ---------------- 工艺参数（HMI 可写） ---------------- *)
    bEnableSystem       : BOOL := FALSE;   (* 系统使能 *)
    bStartCycle         : BOOL := FALSE;   (* 启动一个追剪循环 *)
    bStopCycle          : BOOL := FALSE;   (* 停止循环 *)
    bResetFault         : BOOL := FALSE;   (* 故障复位 *)

    rMasterVelocity     : LREAL := 100.0;  (* 主轴速度 mm/s（仿真） *)
    rCutLength          : LREAL := 200.0;  (* 裁切长度 mm（工艺设定） *)
    rSyncRatio          : LREAL := 1.0;     (* 同步区速比：刀速/料速 *)

    rMaxFollowError     : LREAL := 2.0;    (* 跟随误差报警阈值 mm *)
    rMaxCamPosError     : LREAL := 3.0;    (* 凸轮位置偏差阈值 mm *)

    (* ---------------- 轴状态 ---------------- *)
    bMasterEnabled      : BOOL;
    bSlaveEnabled       : BOOL;
    bMasterHomeDone     : BOOL;
    bSlaveHomeDone      : BOOL;

    bMasterError        : BOOL;
    bSlaveError         : BOOL;
    bMasterErrorStop   : BOOL;
    bSlaveErrorStop     : BOOL;

    rMasterActPos       : LREAL;           (* 主轴实际位置 mm *)
    rMasterActVel       : LREAL;           (* 主轴实际速度 mm/s *)
    rSlaveActPos        : LREAL;            (* 从轴实际位置 mm *)
    rSlaveActVel        : LREAL;            (* 从轴实际速度 mm/s *)

    (* ---------------- 凸轮状态 ---------------- *)
    bCamLoaded          : BOOL;             (* 凸轮表已加载 *)
    bCamEngaged         : BOOL;             (* 凸轮已啮合 *)
    bCamDisengaged      : BOOL;             (* 凸轮已脱开 *)
    bCamSyncZone        : BOOL;             (* 当前处于同步区 *)

    rCamMasterPos       : LREAL;            (* 当前凸轮主轴位置 *)
    rCamSlaveCmdPos     : LREAL;            (* 凸轮表给出的从轴指令位置 *)

    (* ---------------- 跟随误差监控 ---------------- *)
    rFollowError        : LREAL;            (* 跟随误差 = 从轴实际 - 从轴指令 *)
    rPositionDeviation  : LREAL;
    bFollowErrorAlarm   : BOOL;
    bCamPosAlarm        : BOOL;

    (* ---------------- 状态机 ---------------- *)
    eState              : E_States;
    sStateText          : STRING;           (* HMI 状态文本 *)

    (* ---------------- 内部命令脉冲 ---------------- *)
    bCmdEnableMaster    : BOOL;
    bCmdEnableSlave     : BOOL;
    bCmdHomeMaster      : BOOL;
    bCmdHomeSlave       : BOOL;
    bCmdCamLoad         : BOOL;
    bCmdCamEngage       : BOOL;
    bCmdCamDisengage    : BOOL;
    bCmdStopMaster      : BOOL;
    bCmdStopSlave       : BOOL;

END_VAR


(*=====================================================================
  状态枚举：在 POU 中声明为 DUT 或直接放在 GVL 上方
=====================================================================*)
TYPE E_States :
(
    ST_INIT,            (* 初始化 *)
    ST_WAIT_READY,      (* 等待轴使能、回零完成 *)
    ST_LOAD_CAM,       (* 加载凸轮表 *)
    ST_ALIGN,           (* 从轴对齐到啮合起点 *)
    ST_ENGAGE,          (* 凸轮啮合 *)
    ST_SYNC_CUT,        (* 同步裁切区 *)
    ST_DISENGAGE,       (* 脱开凸轮 *)
    ST_RETURN,          (* 切刀返回起点 *)
    ST_CYCLE_DONE,      (* 单循环完成 *)
    ST_FAULT            (* 故障 *)
);
END_TYPE
