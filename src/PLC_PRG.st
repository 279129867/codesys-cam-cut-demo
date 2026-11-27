(*
=====================================================================
  PLC_PRG  主程序（ST 状态机）
  项目：Codesys 电子凸轮追剪 Demo
  周期任务：Cyclic Task（建议 2ms ~ 4ms，按仿真性能调整）

  状态流程：
    INIT -> WAIT_READY -> LOAD_CAM -> ALIGN -> ENGAGE
         -> SYNC_CUT -> DISENGAGE -> RETURN -> CYCLE_DONE
         -> 任意状态故障 -> FAULT -> 复位后回 WAIT_READY
=====================================================================
*)

PROGRAM PLC_PRG

VAR
    fbMaster        : FB_AxisControl;
    fbSlave         : FB_AxisControl;
    fbCam           : FB_CamControl;
    fbMonitor       : FB_FollowMonitor;

    (* 步进计时 *)
    tmrStep         : TON;
    rStepTime       : TIME := T#500MS;

    (* 一循环完成标志 *)
    bCycleDone      : BOOL;
END_VAR

(*===================================================================
  1. 轴基础控制
===================================================================*)
fbMaster(
    bEnableAxis     := bEnableSystem,
    bHomeAxis       := bMasterHomeDone = FALSE,
    bResetFault     := bResetFault,
    bStopAxis       := bStopCycle,
    eAxisType       := AXIS_MASTER
);
bMasterEnabled   := fbMaster.bEnabled;
bMasterHomeDone  := fbMaster.bHomeDone;
bMasterError     := fbMaster.bError;
bMasterErrorStop := fbMaster.bErrorStop;
rMasterActPos    := fbMaster.rActPos;
rMasterActVel    := fbMaster.rActVel;

fbSlave(
    bEnableAxis     := bEnableSystem,
    bHomeAxis       := bSlaveHomeDone = FALSE,
    bResetFault     := bResetFault,
    bStopAxis       := bStopCycle,
    eAxisType       := AXIS_SLAVE
);
bSlaveEnabled    := fbSlave.bEnabled;
bSlaveHomeDone   := fbSlave.bHomeDone;
bSlaveError      := fbSlave.bError;
bSlaveErrorStop  := fbSlave.bErrorStop;
rSlaveActPos     := fbSlave.rActPos;
rSlaveActVel     := fbSlave.rActVel;

(*===================================================================
  2. 跟随误差监控
===================================================================*)
fbMonitor(
    rSlaveActPos    := rSlaveActPos,
    rSlaveCmdPos    := rCamSlaveCmdPos,
    rMasterActPos   := rMasterActPos,
    rMasterCmdPos   := rMasterActPos,
    rFollowLimit    := rMaxFollowError,
    rCamPosLimit    := rMaxCamPosError,
    bEnableMonitor  := bEnableSystem AND bCamEngaged
);
rFollowError      := fbMonitor.rFollowError;
rPositionDeviation:= fbMonitor.rPositionDev;
bFollowErrorAlarm := fbMonitor.bFollowAlarm;
bCamPosAlarm      := fbMonitor.bCamPosAlarm;

(*===================================================================
  3. 凸轮控制
===================================================================*)
fbCam(
    bLoadCam        := bCmdCamLoad,
    bEngageCam      := bCmdCamEngage,
    bDisengageCam   := bCmdCamDisengage,
    rMasterPos      := rMasterActPos,
    rSlavePos       := rSlaveActPos,
    rSyncRatio      := rSyncRatio
);
bCamLoaded        := fbCam.bLoaded;
bCamEngaged       := fbCam.bEngaged;
bCamDisengaged    := fbCam.bDisengaged;
bCamSyncZone      := fbCam.bInSyncZone;
rCamMasterPos     := fbCam.rMasterPos;
rCamSlaveCmdPos   := fbCam.rCmdSlavePos;

(*===================================================================
  4. 主状态机
===================================================================*)
CASE eState OF

    (* ---------------------------------------------------------- *)
    ST_INIT:
        bCycleDone := FALSE;
        bCmdCamLoad := FALSE;
        bCmdCamEngage := FALSE;
        bCmdCamDisengage := FALSE;

        IF bEnableSystem THEN
            eState := ST_WAIT_READY;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_WAIT_READY:
        sStateText := 'WAIT_READY';

        (* 等待两轴使能、回零完成 *)
        IF bMasterEnabled AND bSlaveEnabled
           AND bMasterHomeDone AND bSlaveHomeDone THEN
            eState := ST_LOAD_CAM;
        END_IF

        (* 故障直接进 FAULT *)
        IF bMasterError OR bSlaveError OR bFollowErrorAlarm OR bCamPosAlarm THEN
            eState := ST_FAULT;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_LOAD_CAM:
        sStateText := 'LOAD_CAM';
        bCmdCamLoad := TRUE;

        IF bCamLoaded THEN
            bCmdCamLoad := FALSE;
            eState := ST_ALIGN;
        END_IF

        IF bMasterError OR bSlaveError THEN
            eState := ST_FAULT;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_ALIGN:
        sStateText := 'ALIGN';

        (* 从轴移动到啮合起点：仿真中以位置接近 0 作为对齐完成 *)
        IF ABS(rSlaveActPos) <= rMaxCamPosError THEN
            eState := ST_ENGAGE;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_ENGAGE:
        sStateText := 'ENGAGE';
        bCmdCamEngage := TRUE;

        IF bCamEngaged THEN
            eState := ST_SYNC_CUT;
        END_IF

        IF bMasterError OR bSlaveError THEN
            eState := ST_FAULT;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_SYNC_CUT:
        sStateText := 'SYNC_CUT';

        (* 同步区：刀速 = 料速，完成裁切；
           实际工程在此触发切刀输出/光电标记校正 *)
        IF bCamSyncZone AND bFollowErrorAlarm = FALSE THEN
            (* 等待一个工艺节拍完成，示例用定时器 *)
            tmrStep(IN := TRUE, PT := rStepTime);
            IF tmrStep.Q THEN
                tmrStep(IN := FALSE);
                eState := ST_DISENGAGE;
            END_IF
        END_IF

        IF bFollowErrorAlarm OR bCamPosAlarm OR bMasterError OR bSlaveError THEN
            eState := ST_FAULT;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_DISENGAGE:
        sStateText := 'DISENGAGE';
        bCmdCamEngage := FALSE;
        bCmdCamDisengage := TRUE;

        IF bCamDisengaged THEN
            bCmdCamDisengage := FALSE;
            eState := ST_RETURN;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_RETURN:
        sStateText := 'RETURN';

        (* 切刀返回啮合起点，准备下一循环 *)
        IF ABS(rSlaveActPos) <= rMaxCamPosError THEN
            eState := ST_CYCLE_DONE;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_CYCLE_DONE:
        sStateText := 'CYCLE_DONE';
        bCycleDone := TRUE;

        IF bStartCycle THEN
            bCycleDone := FALSE;
            eState := ST_LOAD_CAM;
        ELSIF bStopCycle THEN
            eState := ST_INIT;
        END_IF

    (* ---------------------------------------------------------- *)
    ST_FAULT:
        sStateText := 'FAULT';
        bCmdCamEngage := FALSE;
        bCmdCamDisengage := TRUE;

        (* 故障未复位前停留在 FAULT *)
        IF bResetFault
           AND bMasterError = FALSE
           AND bSlaveError = FALSE
           AND bFollowErrorAlarm = FALSE
           AND bCamPosAlarm = FALSE THEN
            eState := ST_WAIT_READY;
        END_IF

END_CASE


(*===================================================================
  5. 命令脉冲回写（实际工程中可由 HMI 直接置位）
===================================================================*)
bCmdEnableMaster := bEnableSystem;
bCmdEnableSlave  := bEnableSystem;
bCmdHomeMaster   := NOT bMasterHomeDone;
bCmdHomeSlave    := NOT bSlaveHomeDone;
bCmdStopMaster   := bStopCycle;
bCmdStopSlave    := bStopCycle;
