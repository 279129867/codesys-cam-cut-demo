(*
=====================================================================
  FB_FollowMonitor  跟随误差监控功能块
  职责：
    - 计算跟随误差：从轴实际位置 - 从轴指令位置
    - 计算位置偏差：主轴/从轴同步偏差
    - 超阈值置位报警，故障状态上报主状态机
  报警原则：
    1. 跟随误差超限 -> 先减速/停止，排查机械间隙、负载、曲线
    2. 凸轮位置偏差超限 -> 检查啮合起点、凸轮表、速比
=====================================================================
*)

FUNCTION_BLOCK FB_FollowMonitor

VAR_INPUT
    rSlaveActPos    : LREAL;
    rSlaveCmdPos    : LREAL;
    rMasterActPos   : LREAL;
    rMasterCmdPos   : LREAL;
    rFollowLimit    : LREAL;
    rCamPosLimit    : LREAL;
    bEnableMonitor  : BOOL;
END_VAR

VAR_OUTPUT
    rFollowError    : LREAL;
    rPositionDev    : LREAL;
    bFollowAlarm    : BOOL;
    bCamPosAlarm    : BOOL;
END_VAR

(* ---- 跟随误差：从轴实际跟随指令的偏差 ---- *)
rFollowError := rSlaveActPos - rSlaveCmdPos;

(* ---- 同步位置偏差：主从按速比折算后的偏差 ---- *)
rPositionDev := rMasterActPos - rMasterCmdPos;

(* ---- 阈值判断 ---- *)
bFollowAlarm := bEnableMonitor
                AND (ABS(rFollowError) > rFollowLimit);

bCamPosAlarm := bEnableMonitor
                AND (ABS(rPositionDev) > rCamPosLimit);

END_FUNCTION_BLOCK
