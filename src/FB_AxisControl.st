(*
=====================================================================
  FB_AxisControl  轴基础控制功能块
  职责：
    - 轴使能 / 禁止
    - 回零
    - 故障复位
    - 读取轴状态、实际位置、实际速度、错误位
  说明：
    下面 Motion FB 名称按 CODESYS SoftMotion 习惯书写；
    实际工程中请替换为所用控制器库对应的功能块，
    例如 MC_Power、MC_Home、MC_Reset、MC_Stop 等。
=====================================================================
*)

FUNCTION_BLOCK FB_AxisControl

VAR_INPUT
    bEnableAxis     : BOOL;     (* 轴使能命令 *)
    bHomeAxis       : BOOL;     (* 回零命令 *)
    bResetFault     : BOOL;     (* 故障复位 *)
    bStopAxis      : BOOL;     (* 停止轴 *)
    eAxisType       : E_AxisType;
END_VAR

VAR_OUTPUT
    bEnabled        : BOOL;
    bHomeDone       : BOOL;
    bError          : BOOL;
    bErrorStop      : BOOL;
    rActPos         : LREAL;
    rActVel         : LREAL;
END_VAR

VAR
    fbPower         : MC_Power;
    fbHome          : MC_Home;
    fbReset         : MC_Reset;
    fbStop          : MC_Stop;
    tmrHome         : TON;
END_VAR

(* ---- 故障复位 ---- *)
fbReset(
    Execute     := bResetFault,
    Axis        := eAxisType
);

(* ---- 轴使能 ---- *)
fbPower(
    Axis        := eAxisType,
    Enable      := bEnableAxis,
    bRegulatorOn:= TRUE,
    bDriveStart := TRUE
);
bEnabled := fbPower.Status;

(* ---- 回零 ---- *)
fbHome(
    Axis        := eAxisType,
    Execute     := bHomeAxis AND bEnabled,
    Position    := 0.0
);
bHomeDone := fbHome.Done;

(* ---- 停止 ---- *)
fbStop(
    Axis        := eAxisType,
    Execute     := bStopAxis,
    Deceleration:= 100.0,
    Jerk        := 10.0
);

(* ---- 状态采集（仿真占位，实际从轴对象读取） ---- *)
rActPos := rActPos;
rActVel := rActVel;
bError  := fbPower.Error OR fbHome.Error OR fbReset.Error;
bErrorStop := fbStop.CommandAborted;

END_FUNCTION_BLOCK


(* 轴类型枚举：主轴 / 从轴 *)
TYPE E_AxisType :
(
    AXIS_MASTER,
    AXIS_SLAVE
);
END_TYPE
