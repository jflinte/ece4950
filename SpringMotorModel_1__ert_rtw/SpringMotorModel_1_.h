/*
 * SpringMotorModel_1_.h
 *
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 *
 * Code generation for model "SpringMotorModel_1_".
 *
 * Model version              : 25
 * Simulink Coder version : 26.1 (R2026a) 20-Nov-2025
 * C source code generated on : Fri Nov 13 14:01:41 2026
 *
 * Target selection: ert.tlc
 * Note: GRT includes extra infrastructure and instrumentation for prototyping
 * Embedded hardware selection: Atmel->AVR
 * Code generation objectives: Unspecified
 * Validation result: Not run
 */

#ifndef SpringMotorModel_1__h_
#define SpringMotorModel_1__h_
#ifndef SpringMotorModel_1__COMMON_INCLUDES_
#define SpringMotorModel_1__COMMON_INCLUDES_
#include "rtwtypes.h"
#include "rtw_extmode.h"
#include "sysran_types.h"
#include "rtw_continuous.h"
#include "rtw_solver.h"
#include "math.h"
#include "ext_mode.h"
#endif                                /* SpringMotorModel_1__COMMON_INCLUDES_ */

#include "SpringMotorModel_1__types.h"
#include <string.h>
#include "MW_target_hardware_resources.h"

/* Macros for accessing real-time model data structure */
#ifndef rtmGetContStateDisabled
#define rtmGetContStateDisabled(rtm)   ((rtm)->contStateDisabled)
#endif

#ifndef rtmSetContStateDisabled
#define rtmSetContStateDisabled(rtm, val) ((rtm)->contStateDisabled = (val))
#endif

#ifndef rtmGetContStates
#define rtmGetContStates(rtm)          ((rtm)->contStates)
#endif

#ifndef rtmSetContStates
#define rtmSetContStates(rtm, val)     ((rtm)->contStates = (val))
#endif

#ifndef rtmGetContTimeOutputInconsistentWithStateAtMajorStepFlag
#define rtmGetContTimeOutputInconsistentWithStateAtMajorStepFlag(rtm) ((rtm)->CTOutputIncnstWithState)
#endif

#ifndef rtmSetContTimeOutputInconsistentWithStateAtMajorStepFlag
#define rtmSetContTimeOutputInconsistentWithStateAtMajorStepFlag(rtm, val) ((rtm)->CTOutputIncnstWithState = (val))
#endif

#ifndef rtmGetDerivCacheNeedsReset
#define rtmGetDerivCacheNeedsReset(rtm) ((rtm)->derivCacheNeedsReset)
#endif

#ifndef rtmSetDerivCacheNeedsReset
#define rtmSetDerivCacheNeedsReset(rtm, val) ((rtm)->derivCacheNeedsReset = (val))
#endif

#ifndef rtmGetFinalTime
#define rtmGetFinalTime(rtm)           ((rtm)->Timing.tFinal)
#endif

#ifndef rtmGetIntgData
#define rtmGetIntgData(rtm)            ((rtm)->intgData)
#endif

#ifndef rtmSetIntgData
#define rtmSetIntgData(rtm, val)       ((rtm)->intgData = (val))
#endif

#ifndef rtmGetOdeF
#define rtmGetOdeF(rtm)                ((rtm)->odeF)
#endif

#ifndef rtmSetOdeF
#define rtmSetOdeF(rtm, val)           ((rtm)->odeF = (val))
#endif

#ifndef rtmGetOdeY
#define rtmGetOdeY(rtm)                ((rtm)->odeY)
#endif

#ifndef rtmSetOdeY
#define rtmSetOdeY(rtm, val)           ((rtm)->odeY = (val))
#endif

#ifndef rtmGetPeriodicContStateIndices
#define rtmGetPeriodicContStateIndices(rtm) ((rtm)->periodicContStateIndices)
#endif

#ifndef rtmSetPeriodicContStateIndices
#define rtmSetPeriodicContStateIndices(rtm, val) ((rtm)->periodicContStateIndices = (val))
#endif

#ifndef rtmGetPeriodicContStateRanges
#define rtmGetPeriodicContStateRanges(rtm) ((rtm)->periodicContStateRanges)
#endif

#ifndef rtmSetPeriodicContStateRanges
#define rtmSetPeriodicContStateRanges(rtm, val) ((rtm)->periodicContStateRanges = (val))
#endif

#ifndef rtmGetRTWExtModeInfo
#define rtmGetRTWExtModeInfo(rtm)      ((rtm)->extModeInfo)
#endif

#ifndef rtmGetZCCacheNeedsReset
#define rtmGetZCCacheNeedsReset(rtm)   ((rtm)->zCCacheNeedsReset)
#endif

#ifndef rtmSetZCCacheNeedsReset
#define rtmSetZCCacheNeedsReset(rtm, val) ((rtm)->zCCacheNeedsReset = (val))
#endif

#ifndef rtmGetdX
#define rtmGetdX(rtm)                  ((rtm)->derivs)
#endif

#ifndef rtmSetdX
#define rtmSetdX(rtm, val)             ((rtm)->derivs = (val))
#endif

#ifndef rtmGetErrorStatus
#define rtmGetErrorStatus(rtm)         ((rtm)->errorStatus)
#endif

#ifndef rtmSetErrorStatus
#define rtmSetErrorStatus(rtm, val)    ((rtm)->errorStatus = (val))
#endif

#ifndef rtmGetStopRequested
#define rtmGetStopRequested(rtm)       ((rtm)->Timing.stopRequestedFlag)
#endif

#ifndef rtmSetStopRequested
#define rtmSetStopRequested(rtm, val)  ((rtm)->Timing.stopRequestedFlag = (val))
#endif

#ifndef rtmGetStopRequestedPtr
#define rtmGetStopRequestedPtr(rtm)    (&((rtm)->Timing.stopRequestedFlag))
#endif

#ifndef rtmGetT
#define rtmGetT(rtm)                   (rtmGetTPtr((rtm))[0])
#endif

#ifndef rtmGetTFinal
#define rtmGetTFinal(rtm)              ((rtm)->Timing.tFinal)
#endif

#ifndef rtmGetTPtr
#define rtmGetTPtr(rtm)                ((rtm)->Timing.t)
#endif

#ifndef rtmGetTStart
#define rtmGetTStart(rtm)              ((rtm)->Timing.tStart)
#endif

/* Block signals (default storage) */
typedef struct {
  int64_T angular_positionrelative_countC;
  /* '<S1>/angular_position =  [relative_count//COUNTS_PER_REV] *360 degrees' */
  real_T Setpoint;                     /* '<Root>/desiredPosition' */
  real_T Switch;                       /* '<Root>/Switch' */
  real_T ProportionalGain;             /* '<S45>/Proportional Gain' */
  real_T DerivativeGain;               /* '<S33>/Derivative Gain' */
  real_T FilterCoefficient;            /* '<S43>/Filter Coefficient' */
  real_T IntegralGain;                 /* '<S37>/Integral Gain' */
  int32_T MATLABSystem;                /* '<S1>/MATLAB System' */
} B_SpringMotorModel_1__T;

/* Block states (default storage) for system '<Root>' */
typedef struct {
  codertarget_arduinobase_block_T obj; /* '<S1>/Driver In2' */
  codertarget_arduinobase_block_T obj_l;/* '<S1>/Driver In1' */
  codertarget_arduinobase_block_T obj_j;/* '<Root>/Magnet Digital Output' */
  codertarget_arduinobase_inter_T obj_b;/* '<S1>/Enable' */
  Encoder_arduino_SpringMotorMo_T obj_m;/* '<S1>/MATLAB System' */
  codertarget_arduinobase_int_n_T obj_g;/* '<Root>/Standard Servo Write' */
  struct {
    void *LoggedData;
  } Scope_PWORK;                       /* '<Root>/Scope' */

  struct {
    void *LoggedData;
  } Scope1_PWORK;                      /* '<Root>/Scope1' */

  struct {
    void *LoggedData;
  } Scope2_PWORK;                      /* '<Root>/Scope2' */

  int8_T ChooseDirection_ActiveSubsystem;/* '<S1>/Choose Direction' */
  boolean_T objisempty;                /* '<Root>/Standard Servo Write' */
  boolean_T objisempty_p;              /* '<S1>/MATLAB System' */
  boolean_T objisempty_k;              /* '<S1>/Enable' */
  boolean_T objisempty_e;              /* '<S1>/Driver In2' */
  boolean_T objisempty_b;              /* '<S1>/Driver In1' */
  boolean_T objisempty_h;              /* '<Root>/Magnet Digital Output' */
} DW_SpringMotorModel_1__T;

/* Continuous states (default storage) */
typedef struct {
  real_T Integrator_CSTATE;            /* '<S40>/Integrator' */
  real_T Filter_CSTATE;                /* '<S35>/Filter' */
} X_SpringMotorModel_1__T;

/* State derivatives (default storage) */
typedef struct {
  real_T Integrator_CSTATE;            /* '<S40>/Integrator' */
  real_T Filter_CSTATE;                /* '<S35>/Filter' */
} XDot_SpringMotorModel_1__T;

/* State disabled  */
typedef struct {
  boolean_T Integrator_CSTATE;         /* '<S40>/Integrator' */
  boolean_T Filter_CSTATE;             /* '<S35>/Filter' */
} XDis_SpringMotorModel_1__T;

#ifndef ODE3_INTG
#define ODE3_INTG

/* ODE3 Integration Data */
typedef struct {
  real_T *y;                           /* output */
  real_T *f[3];                        /* derivatives */
} ODE3_IntgData;

#endif

/* External outputs (root outports fed by signals with default storage) */
typedef struct {
  int64_T motorPos_Out;                /* '<Root>/motorPos_Out' */
} ExtY_SpringMotorModel_1__T;

/* Parameters for system: '<S1>/Motor Direction1' */
struct P_MotorDirection1_SpringMotor_T_ {
  real_T Constant_Value;               /* Expression: 1
                                        * Referenced by: '<S5>/Constant'
                                        */
  real_T Constant1_Value;              /* Expression: 0
                                        * Referenced by: '<S5>/Constant1'
                                        */
};

/* Parameters (default storage) */
struct P_SpringMotorModel_1__T_ {
  real_T PIDController_D;              /* Mask Parameter: PIDController_D
                                        * Referenced by: '<S33>/Derivative Gain'
                                        */
  real_T PIDController_I;              /* Mask Parameter: PIDController_I
                                        * Referenced by: '<S37>/Integral Gain'
                                        */
  real_T PIDController_InitialConditionF;
                              /* Mask Parameter: PIDController_InitialConditionF
                               * Referenced by: '<S35>/Filter'
                               */
  real_T PIDController_InitialConditio_o;
                              /* Mask Parameter: PIDController_InitialConditio_o
                               * Referenced by: '<S40>/Integrator'
                               */
  real_T PIDController_N;              /* Mask Parameter: PIDController_N
                                        * Referenced by: '<S43>/Filter Coefficient'
                                        */
  real_T PIDController_P;              /* Mask Parameter: PIDController_P
                                        * Referenced by: '<S45>/Proportional Gain'
                                        */
  real_T MATLABSystem_SampleTime;      /* Expression: 0.001
                                        * Referenced by: '<S1>/MATLAB System'
                                        */
  real_T Constant1_Value;              /* Expression: 225
                                        * Referenced by: '<Root>/Constant1'
                                        */
  real_T desiredPosition_Value;        /* Expression: 0
                                        * Referenced by: '<Root>/desiredPosition'
                                        */
  real_T Constant_Value;               /* Expression: 0
                                        * Referenced by: '<Root>/Constant'
                                        */
  real_T Switch_Threshold;             /* Expression: 0
                                        * Referenced by: '<Root>/Switch'
                                        */
  real_T Saturation_UpperSat;          /* Expression: 5
                                        * Referenced by: '<S1>/Saturation'
                                        */
  real_T Saturation_LowerSat;          /* Expression: -5
                                        * Referenced by: '<S1>/Saturation'
                                        */
  real_T Gain_Gain;                    /* Expression: 255/3
                                        * Referenced by: '<S1>/Gain'
                                        */
  real_T Constant2_Value;              /* Expression: 10
                                        * Referenced by: '<Root>/Constant2'
                                        */
  int32_T angular_positionrelative_countC;
                          /* Computed Parameter: angular_positionrelative_countC
                           * Referenced by: '<S1>/angular_position =  [relative_count//COUNTS_PER_REV] *360 degrees'
                           */
  boolean_T MagnetCommand_Value;      /* Computed Parameter: MagnetCommand_Value
                                       * Referenced by: '<Root>/MagnetCommand'
                                       */
  P_MotorDirection1_SpringMotor_T ConstantPosition;/* '<S1>/Constant Position' */
  P_MotorDirection1_SpringMotor_T MotorDirection2;/* '<S1>/Motor Direction 2' */
  P_MotorDirection1_SpringMotor_T MotorDirection1;/* '<S1>/Motor Direction1' */
};

/* Real-time Model Data Structure */
struct tag_RTM_SpringMotorModel_1__T {
  const char_T *errorStatus;
  RTWExtModeInfo *extModeInfo;
  RTWSolverInfo solverInfo;
  X_SpringMotorModel_1__T *contStates;
  int_T *periodicContStateIndices;
  real_T *periodicContStateRanges;
  real_T *derivs;
  XDis_SpringMotorModel_1__T *contStateDisabled;
  boolean_T zCCacheNeedsReset;
  boolean_T derivCacheNeedsReset;
  boolean_T CTOutputIncnstWithState;
  real_T odeY[2];
  real_T odeF[3][2];
  ODE3_IntgData intgData;

  /*
   * Sizes:
   * The following substructure contains sizes information
   * for many of the model attributes such as inputs, outputs,
   * dwork, sample times, etc.
   */
  struct {
    uint32_T checksums[4];
    int_T numContStates;
    int_T numPeriodicContStates;
    int_T numSampTimes;
  } Sizes;

  /*
   * SpecialInfo:
   * The following substructure contains special information
   * related to other components that are dependent on RTW.
   */
  struct {
    const void *mappingInfo;
  } SpecialInfo;

  /*
   * Timing:
   * The following substructure contains information regarding
   * the timing information for the model.
   */
  struct {
    uint32_T clockTick0;
    uint32_T clockTickH0;
    time_T stepSize0;
    uint32_T clockTick1;
    uint32_T clockTickH1;
    time_T tStart;
    time_T tFinal;
    SimTimeStep simTimeStep;
    boolean_T stopRequestedFlag;
    time_T *t;
    time_T tArray[2];
  } Timing;
};

/* Block parameters (default storage) */
extern P_SpringMotorModel_1__T SpringMotorModel_1__P;

/* Block signals (default storage) */
extern B_SpringMotorModel_1__T SpringMotorModel_1__B;

/* Continuous states (default storage) */
extern X_SpringMotorModel_1__T SpringMotorModel_1__X;

/* Disabled states (default storage) */
extern XDis_SpringMotorModel_1__T SpringMotorModel_1__XDis;

/* Block states (default storage) */
extern DW_SpringMotorModel_1__T SpringMotorModel_1__DW;

/* External outputs (root outports fed by signals with default storage) */
extern ExtY_SpringMotorModel_1__T SpringMotorModel_1__Y;

/* Model entry point functions */
extern void SpringMotorModel_1__initialize(void);
extern void SpringMotorModel_1__step(void);
extern void SpringMotorModel_1__terminate(void);

/* Real-time Model object */
extern RT_MODEL_SpringMotorModel_1__T *const SpringMotorModel_1__M;
extern volatile boolean_T stopRequested;
extern volatile boolean_T runModel;

/*-
 * The generated code includes comments that allow you to trace directly
 * back to the appropriate location in the model.  The basic format
 * is <system>/block_name, where system is the system number (uniquely
 * assigned by Simulink) and block_name is the name of the block.
 *
 * Use the MATLAB hilite_system command to trace the generated code back
 * to the model.  For example,
 *
 * hilite_system('<S3>')    - opens system 3
 * hilite_system('<S3>/Kp') - opens and selects block Kp which resides in S3
 *
 * Here is the system hierarchy for this model
 *
 * '<Root>' : 'SpringMotorModel_1_'
 * '<S1>'   : 'SpringMotorModel_1_/Motor'
 * '<S2>'   : 'SpringMotorModel_1_/PID Controller'
 * '<S3>'   : 'SpringMotorModel_1_/Motor/Constant Position'
 * '<S4>'   : 'SpringMotorModel_1_/Motor/Motor Direction 2'
 * '<S5>'   : 'SpringMotorModel_1_/Motor/Motor Direction1'
 * '<S6>'   : 'SpringMotorModel_1_/PID Controller/Anti-windup'
 * '<S7>'   : 'SpringMotorModel_1_/PID Controller/D Gain'
 * '<S8>'   : 'SpringMotorModel_1_/PID Controller/External Derivative'
 * '<S9>'   : 'SpringMotorModel_1_/PID Controller/Filter'
 * '<S10>'  : 'SpringMotorModel_1_/PID Controller/Filter ICs'
 * '<S11>'  : 'SpringMotorModel_1_/PID Controller/I Gain'
 * '<S12>'  : 'SpringMotorModel_1_/PID Controller/Ideal P Gain'
 * '<S13>'  : 'SpringMotorModel_1_/PID Controller/Ideal P Gain Fdbk'
 * '<S14>'  : 'SpringMotorModel_1_/PID Controller/Integrator'
 * '<S15>'  : 'SpringMotorModel_1_/PID Controller/Integrator ICs'
 * '<S16>'  : 'SpringMotorModel_1_/PID Controller/N Copy'
 * '<S17>'  : 'SpringMotorModel_1_/PID Controller/N Gain'
 * '<S18>'  : 'SpringMotorModel_1_/PID Controller/P Copy'
 * '<S19>'  : 'SpringMotorModel_1_/PID Controller/Parallel P Gain'
 * '<S20>'  : 'SpringMotorModel_1_/PID Controller/Reset Signal'
 * '<S21>'  : 'SpringMotorModel_1_/PID Controller/Saturation'
 * '<S22>'  : 'SpringMotorModel_1_/PID Controller/Saturation Fdbk'
 * '<S23>'  : 'SpringMotorModel_1_/PID Controller/Sum'
 * '<S24>'  : 'SpringMotorModel_1_/PID Controller/Sum Fdbk'
 * '<S25>'  : 'SpringMotorModel_1_/PID Controller/Tracking Mode'
 * '<S26>'  : 'SpringMotorModel_1_/PID Controller/Tracking Mode Sum'
 * '<S27>'  : 'SpringMotorModel_1_/PID Controller/Tsamp - Integral'
 * '<S28>'  : 'SpringMotorModel_1_/PID Controller/Tsamp - Ngain'
 * '<S29>'  : 'SpringMotorModel_1_/PID Controller/postSat Signal'
 * '<S30>'  : 'SpringMotorModel_1_/PID Controller/preInt Signal'
 * '<S31>'  : 'SpringMotorModel_1_/PID Controller/preSat Signal'
 * '<S32>'  : 'SpringMotorModel_1_/PID Controller/Anti-windup/Passthrough'
 * '<S33>'  : 'SpringMotorModel_1_/PID Controller/D Gain/Internal Parameters'
 * '<S34>'  : 'SpringMotorModel_1_/PID Controller/External Derivative/Error'
 * '<S35>'  : 'SpringMotorModel_1_/PID Controller/Filter/Cont. Filter'
 * '<S36>'  : 'SpringMotorModel_1_/PID Controller/Filter ICs/Internal IC - Filter'
 * '<S37>'  : 'SpringMotorModel_1_/PID Controller/I Gain/Internal Parameters'
 * '<S38>'  : 'SpringMotorModel_1_/PID Controller/Ideal P Gain/Passthrough'
 * '<S39>'  : 'SpringMotorModel_1_/PID Controller/Ideal P Gain Fdbk/Disabled'
 * '<S40>'  : 'SpringMotorModel_1_/PID Controller/Integrator/Continuous'
 * '<S41>'  : 'SpringMotorModel_1_/PID Controller/Integrator ICs/Internal IC'
 * '<S42>'  : 'SpringMotorModel_1_/PID Controller/N Copy/Disabled'
 * '<S43>'  : 'SpringMotorModel_1_/PID Controller/N Gain/Internal Parameters'
 * '<S44>'  : 'SpringMotorModel_1_/PID Controller/P Copy/Disabled'
 * '<S45>'  : 'SpringMotorModel_1_/PID Controller/Parallel P Gain/Internal Parameters'
 * '<S46>'  : 'SpringMotorModel_1_/PID Controller/Reset Signal/Disabled'
 * '<S47>'  : 'SpringMotorModel_1_/PID Controller/Saturation/Passthrough'
 * '<S48>'  : 'SpringMotorModel_1_/PID Controller/Saturation Fdbk/Disabled'
 * '<S49>'  : 'SpringMotorModel_1_/PID Controller/Sum/Sum_PID'
 * '<S50>'  : 'SpringMotorModel_1_/PID Controller/Sum Fdbk/Disabled'
 * '<S51>'  : 'SpringMotorModel_1_/PID Controller/Tracking Mode/Disabled'
 * '<S52>'  : 'SpringMotorModel_1_/PID Controller/Tracking Mode Sum/Passthrough'
 * '<S53>'  : 'SpringMotorModel_1_/PID Controller/Tsamp - Integral/TsSignalSpecification'
 * '<S54>'  : 'SpringMotorModel_1_/PID Controller/Tsamp - Ngain/Passthrough'
 * '<S55>'  : 'SpringMotorModel_1_/PID Controller/postSat Signal/Forward_Path'
 * '<S56>'  : 'SpringMotorModel_1_/PID Controller/preInt Signal/Internal PreInt'
 * '<S57>'  : 'SpringMotorModel_1_/PID Controller/preSat Signal/Forward_Path'
 */
#endif                                 /* SpringMotorModel_1__h_ */
