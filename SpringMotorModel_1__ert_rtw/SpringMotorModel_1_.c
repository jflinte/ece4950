/*
 * SpringMotorModel_1_.c
 *
 * Academic License - for use in teaching, academic research, and meeting
 * course requirements at degree granting institutions only.  Not for
 * government, commercial, or other organizational use.
 *
 * Code generation for model "SpringMotorModel_1_".
 *
 * Model version              : 30
 * Simulink Coder version : 26.1 (R2026a) 20-Nov-2025
 * C source code generated on : Wed Nov 18 14:04:58 2026
 *
 * Target selection: ert.tlc
 * Note: GRT includes extra infrastructure and instrumentation for prototyping
 * Embedded hardware selection: Atmel->AVR
 * Code generation objectives: Unspecified
 * Validation result: Not run
 */

#include "SpringMotorModel_1_.h"
#include "encoder_arduino.h"
#include "MW_PWM.h"
#include "MW_arduino_digitalio.h"
#include "MW_ServoWriteRead.h"
#include "rtwtypes.h"
#include "SpringMotorModel_1__private.h"
#include <math.h>
#include <string.h>

/* Block signals (default storage) */
B_SpringMotorModel_1__T SpringMotorModel_1__B;

/* Continuous states */
X_SpringMotorModel_1__T SpringMotorModel_1__X;

/* Disabled State Vector */
XDis_SpringMotorModel_1__T SpringMotorModel_1__XDis;

/* Block states (default storage) */
DW_SpringMotorModel_1__T SpringMotorModel_1__DW;

/* External outputs (root outports fed by signals with default storage) */
ExtY_SpringMotorModel_1__T SpringMotorModel_1__Y;

/* Real-time model */
static RT_MODEL_SpringMotorModel_1__T SpringMotorModel_1__M_;
RT_MODEL_SpringMotorModel_1__T *const SpringMotorModel_1__M =
  &SpringMotorModel_1__M_;

/*
 * This function updates continuous states using the ODE3 fixed-step
 * solver algorithm
 */
static void rt_ertODEUpdateContinuousStates(RTWSolverInfo *si )
{
  /* Solver Matrices */
  static const real_T rt_ODE3_A[3] = {
    1.0/2.0, 3.0/4.0, 1.0
  };

  static const real_T rt_ODE3_B[3][3] = {
    { 1.0/2.0, 0.0, 0.0 },

    { 0.0, 3.0/4.0, 0.0 },

    { 2.0/9.0, 1.0/3.0, 4.0/9.0 }
  };

  time_T t = rtsiGetT(si);
  time_T tnew = rtsiGetSolverStopTime(si);
  time_T h = rtsiGetStepSize(si);
  real_T *x = rtsiGetContStates(si);
  ODE3_IntgData *id = (ODE3_IntgData *)rtsiGetSolverData(si);
  real_T *y = id->y;
  real_T *f0 = id->f[0];
  real_T *f1 = id->f[1];
  real_T *f2 = id->f[2];
  real_T hB[3];
  int_T i;
  int_T nXc = 2;
  rtsiSetSimTimeStep(si,MINOR_TIME_STEP);

  /* Save the state values at time t in y, we'll use x as ynew. */
  (void) memcpy(y, x,
                (uint_T)nXc*sizeof(real_T));

  /* Assumes that rtsiSetT and ModelOutputs are up-to-date */
  /* f0 = f(t,y) */
  rtsiSetdX(si, f0);
  SpringMotorModel_1__derivatives();

  /* f(:,2) = feval(odefile, t + hA(1), y + f*hB(:,1), args(:)(*)); */
  hB[0] = h * rt_ODE3_B[0][0];
  for (i = 0; i < nXc; i++) {
    x[i] = y[i] + (f0[i]*hB[0]);
  }

  rtsiSetT(si, t + h*rt_ODE3_A[0]);
  rtsiSetdX(si, f1);
  SpringMotorModel_1__step();
  SpringMotorModel_1__derivatives();

  /* f(:,3) = feval(odefile, t + hA(2), y + f*hB(:,2), args(:)(*)); */
  for (i = 0; i <= 1; i++) {
    hB[i] = h * rt_ODE3_B[1][i];
  }

  for (i = 0; i < nXc; i++) {
    x[i] = y[i] + (f0[i]*hB[0] + f1[i]*hB[1]);
  }

  rtsiSetT(si, t + h*rt_ODE3_A[1]);
  rtsiSetdX(si, f2);
  SpringMotorModel_1__step();
  SpringMotorModel_1__derivatives();

  /* tnew = t + hA(3);
     ynew = y + f*hB(:,3); */
  for (i = 0; i <= 2; i++) {
    hB[i] = h * rt_ODE3_B[2][i];
  }

  for (i = 0; i < nXc; i++) {
    x[i] = y[i] + (f0[i]*hB[0] + f1[i]*hB[1] + f2[i]*hB[2]);
  }

  rtsiSetT(si, tnew);
  rtsiSetSimTimeStep(si,MAJOR_TIME_STEP);
}

/*
 * Output and update for action system:
 *    '<S1>/Motor Direction1'
 *    '<S1>/Motor Direction 2'
 *    '<S1>/Constant Position'
 */
void SpringMotorMode_MotorDirection1(RT_MODEL_SpringMotorModel_1__T * const
  SpringMotorModel_1__M, real_T *rty_IN1, real_T *rty_IN2,
  P_MotorDirection1_SpringMotor_T *localP)
{
  if (rtmIsMajorTimeStep(SpringMotorModel_1__M)) {
    /* Constant: '<S5>/Constant' */
    *rty_IN1 = localP->Constant_Value;

    /* Constant: '<S5>/Constant1' */
    *rty_IN2 = localP->Constant1_Value;
  }
}

real_T rt_roundd_snf(real_T u)
{
  real_T y;
  if (fabs(u) < 4.503599627370496E+15) {
    if (u >= 0.5) {
      y = floor(u + 0.5);
    } else if (u > -0.5) {
      y = u * 0.0;
    } else {
      y = ceil(u - 0.5);
    }
  } else {
    y = u;
  }

  return y;
}

/* Model step function */
void SpringMotorModel_1__step(void)
{
  /* local block i/o variables */
  real_T rtb_Merge1;
  real_T rtb_Merge2;
  real_T rtb_Abs;
  real_T rtb_Abs1;
  real_T rtb_ErrorSignal;
  int8_T rtAction;
  int8_T rtPrevAction;
  uint8_T tmp_0;
  boolean_T tmp;
  if (rtmIsMajorTimeStep(SpringMotorModel_1__M)) {
    /* set solver stop time */
    if (!(SpringMotorModel_1__M->Timing.clockTick0+1)) {
      rtsiSetSolverStopTime(&SpringMotorModel_1__M->solverInfo,
                            ((SpringMotorModel_1__M->Timing.clockTickH0 + 1) *
        SpringMotorModel_1__M->Timing.stepSize0 * 4294967296.0));
    } else {
      rtsiSetSolverStopTime(&SpringMotorModel_1__M->solverInfo,
                            ((SpringMotorModel_1__M->Timing.clockTick0 + 1) *
        SpringMotorModel_1__M->Timing.stepSize0 +
        SpringMotorModel_1__M->Timing.clockTickH0 *
        SpringMotorModel_1__M->Timing.stepSize0 * 4294967296.0));
    }
  }                                    /* end MajorTimeStep */

  /* Update absolute time of base rate at minor time step */
  if (rtmIsMinorTimeStep(SpringMotorModel_1__M)) {
    SpringMotorModel_1__M->Timing.t[0] = rtsiGetT
      (&SpringMotorModel_1__M->solverInfo);
  }

  tmp = rtmIsMajorTimeStep(SpringMotorModel_1__M);
  if (tmp) {
    /* MATLABSystem: '<S1>/MATLAB System' */
    /*         %% Define output properties */
    /*  Call: int enc_output(int enc) */
    SpringMotorModel_1__B.MATLABSystem = enc_output(0.0);

    /* Gain: '<S1>/angular_position =  [relative_count//COUNTS_PER_REV] *360 degrees' */
    SpringMotorModel_1__B.angular_positionrelative_countC = (int64_T)
      SpringMotorModel_1__P.angular_positionrelative_countC *
      SpringMotorModel_1__B.MATLABSystem;

    /* Outport: '<Root>/motorPos_Out' incorporates:
     *  Gain: '<S1>/angular_position =  [relative_count//COUNTS_PER_REV] *360 degrees'
     */
    SpringMotorModel_1__Y.motorPos_Out =
      SpringMotorModel_1__B.angular_positionrelative_countC;

    /* Constant: '<Root>/desiredPosition' */
    SpringMotorModel_1__B.Setpoint = SpringMotorModel_1__P.desiredPosition_Value;

    /* Switch: '<Root>/Switch' incorporates:
     *  Constant: '<Root>/Constant'
     */
    if (SpringMotorModel_1__P.Constant_Value >
        SpringMotorModel_1__P.Switch_Threshold) {
      /* Switch: '<Root>/Switch' */
      SpringMotorModel_1__B.Switch = SpringMotorModel_1__B.Setpoint;
    } else {
      /* Switch: '<Root>/Switch' incorporates:
       *  Constant: '<Root>/Constant1'
       */
      SpringMotorModel_1__B.Switch = SpringMotorModel_1__P.Constant1_Value;
    }

    /* End of Switch: '<Root>/Switch' */

    /* Sum: '<Root>/Sum1' incorporates:
     *  Gain: '<S1>/angular_position =  [relative_count//COUNTS_PER_REV] *360 degrees'
     */
    rtb_ErrorSignal = SpringMotorModel_1__B.Switch - (real_T)
      SpringMotorModel_1__B.angular_positionrelative_countC *
      1.1641532182693481E-10;

    /* Gain: '<S45>/Proportional Gain' */
    SpringMotorModel_1__B.ProportionalGain =
      SpringMotorModel_1__P.PIDController_P * rtb_ErrorSignal;

    /* Gain: '<S33>/Derivative Gain' */
    SpringMotorModel_1__B.DerivativeGain = SpringMotorModel_1__P.PIDController_D
      * rtb_ErrorSignal;
  }

  /* Gain: '<S43>/Filter Coefficient' incorporates:
   *  Integrator: '<S35>/Filter'
   *  Sum: '<S35>/SumD'
   */
  SpringMotorModel_1__B.FilterCoefficient =
    (SpringMotorModel_1__B.DerivativeGain - SpringMotorModel_1__X.Filter_CSTATE)
    * SpringMotorModel_1__P.PIDController_N;

  /* Sum: '<S49>/Sum' incorporates:
   *  Integrator: '<S40>/Integrator'
   */
  rtb_Abs = (SpringMotorModel_1__B.ProportionalGain +
             SpringMotorModel_1__X.Integrator_CSTATE) +
    SpringMotorModel_1__B.FilterCoefficient;

  /* Abs: '<S1>/Abs1' */
  rtb_Abs1 = fabs(rtb_Abs);

  /* Saturate: '<S1>/Saturation' */
  if (rtb_Abs > SpringMotorModel_1__P.Saturation_UpperSat) {
    rtb_Abs = SpringMotorModel_1__P.Saturation_UpperSat;
  } else if (rtb_Abs < SpringMotorModel_1__P.Saturation_LowerSat) {
    rtb_Abs = SpringMotorModel_1__P.Saturation_LowerSat;
  }

  /* End of Saturate: '<S1>/Saturation' */

  /* If: '<S1>/Choose Direction' */
  rtPrevAction = SpringMotorModel_1__DW.ChooseDirection_ActiveSubsystem;
  if (rtsiIsModeUpdateTimeStep(&SpringMotorModel_1__M->solverInfo)) {
    if ((rtb_Abs > 0.0) && (rtb_Abs1 > 3.0)) {
      rtAction = 0;
    } else if ((rtb_Abs < 0.0) && (rtb_Abs1 > 3.0)) {
      rtAction = 1;
    } else {
      rtAction = 2;
    }

    SpringMotorModel_1__DW.ChooseDirection_ActiveSubsystem = rtAction;
  } else {
    rtAction = SpringMotorModel_1__DW.ChooseDirection_ActiveSubsystem;
  }

  if (rtPrevAction != rtAction) {
    rtsiSetBlockStateForSolverChangedAtMajorStep
      (&SpringMotorModel_1__M->solverInfo, true);
  }

  switch (rtAction) {
   case 0:
    /* Outputs for IfAction SubSystem: '<S1>/Motor Direction1' incorporates:
     *  ActionPort: '<S5>/Action Port'
     */
    SpringMotorMode_MotorDirection1(SpringMotorModel_1__M, &rtb_Merge1,
      &rtb_Merge2, &SpringMotorModel_1__P.MotorDirection1);

    /* End of Outputs for SubSystem: '<S1>/Motor Direction1' */
    break;

   case 1:
    /* Outputs for IfAction SubSystem: '<S1>/Motor Direction 2' incorporates:
     *  ActionPort: '<S4>/Action Port'
     */
    SpringMotorMode_MotorDirection1(SpringMotorModel_1__M, &rtb_Merge1,
      &rtb_Merge2, &SpringMotorModel_1__P.MotorDirection2);

    /* End of Outputs for SubSystem: '<S1>/Motor Direction 2' */
    break;

   default:
    /* Outputs for IfAction SubSystem: '<S1>/Constant Position' incorporates:
     *  ActionPort: '<S3>/Action Port'
     */
    SpringMotorMode_MotorDirection1(SpringMotorModel_1__M, &rtb_Merge1,
      &rtb_Merge2, &SpringMotorModel_1__P.ConstantPosition);

    /* End of Outputs for SubSystem: '<S1>/Constant Position' */
    break;
  }

  /* End of If: '<S1>/Choose Direction' */

  /* MATLABSystem: '<S1>/Enable' incorporates:
   *  Abs: '<S1>/Abs'
   *  Gain: '<S1>/Gain'
   */
  SpringMotorModel_1__DW.obj_b.PWMDriverObj.MW_PWM_HANDLE = MW_PWM_GetHandle(5UL);
  MW_PWM_SetDutyCycle(SpringMotorModel_1__DW.obj_b.PWMDriverObj.MW_PWM_HANDLE,
                      fmax(fmin(SpringMotorModel_1__P.Gain_Gain * fabs(rtb_Abs),
    255.0), 0.0));
  if (tmp) {
    /* Gain: '<S37>/Integral Gain' */
    SpringMotorModel_1__B.IntegralGain = SpringMotorModel_1__P.PIDController_I *
      rtb_ErrorSignal;

    /* MATLABSystem: '<S1>/Driver In1' */
    rtb_ErrorSignal = rt_roundd_snf(rtb_Merge1);
    if (rtb_ErrorSignal < 256.0) {
      if (rtb_ErrorSignal >= 0.0) {
        tmp_0 = (uint8_T)rtb_ErrorSignal;
      } else {
        tmp_0 = 0U;
      }
    } else {
      tmp_0 = MAX_uint8_T;
    }

    writeDigitalPin(30, tmp_0);

    /* End of MATLABSystem: '<S1>/Driver In1' */

    /* MATLABSystem: '<S1>/Driver In2' */
    rtb_ErrorSignal = rt_roundd_snf(rtb_Merge2);
    if (rtb_ErrorSignal < 256.0) {
      if (rtb_ErrorSignal >= 0.0) {
        tmp_0 = (uint8_T)rtb_ErrorSignal;
      } else {
        tmp_0 = 0U;
      }
    } else {
      tmp_0 = MAX_uint8_T;
    }

    writeDigitalPin(31, tmp_0);

    /* End of MATLABSystem: '<S1>/Driver In2' */

    /* MATLABSystem: '<Root>/Standard Servo Write' incorporates:
     *  Constant: '<Root>/Constant2'
     */
    if (SpringMotorModel_1__P.Constant2_Value < 0.0) {
      tmp_0 = 0U;
    } else if (SpringMotorModel_1__P.Constant2_Value > 180.0) {
      tmp_0 = 180U;
    } else {
      rtb_ErrorSignal = rt_roundd_snf(SpringMotorModel_1__P.Constant2_Value);
      if (rtb_ErrorSignal < 256.0) {
        if (rtb_ErrorSignal >= 0.0) {
          tmp_0 = (uint8_T)rtb_ErrorSignal;
        } else {
          tmp_0 = 0U;
        }
      } else {
        tmp_0 = MAX_uint8_T;
      }
    }

    MW_servoWrite(0, tmp_0);

    /* End of MATLABSystem: '<Root>/Standard Servo Write' */

    /* MATLABSystem: '<Root>/Magnet Digital Output' incorporates:
     *  Constant: '<Root>/MagnetCommand'
     */
    writeDigitalPin(51, (uint8_T)SpringMotorModel_1__P.MagnetCommand_Value);
  }

  if (rtmIsMajorTimeStep(SpringMotorModel_1__M)) {
    if (rtmIsMajorTimeStep(SpringMotorModel_1__M)) {/* Sample time: [0.001s, 0.0s] */
      extmodeErrorCode_T errorCode = EXTMODE_SUCCESS;
      extmodeSimulationTime_T extmodeTime = (extmodeSimulationTime_T)
        (((SpringMotorModel_1__M->Timing.clockTick1+
           SpringMotorModel_1__M->Timing.clockTickH1* 4294967296.0) * 1) + 0);

      /* Trigger External Mode event */
      errorCode = extmodeEvent(1, extmodeTime);
      if (errorCode != EXTMODE_SUCCESS) {
        /* Code to handle External Mode event errors
           may be added here */
      }
    }
  }                                    /* end MajorTimeStep */

  if (rtmIsMajorTimeStep(SpringMotorModel_1__M)) {
    rt_ertODEUpdateContinuousStates(&SpringMotorModel_1__M->solverInfo);

    /* Update absolute time for base rate */
    /* The "clockTick0" counts the number of times the code of this task has
     * been executed. The absolute time is the multiplication of "clockTick0"
     * and "Timing.stepSize0". Size of "clockTick0" ensures timer will not
     * overflow during the application lifespan selected.
     * Timer of this task consists of two 32 bit unsigned integers.
     * The two integers represent the low bits Timing.clockTick0 and the high bits
     * Timing.clockTickH0. When the low bit overflows to 0, the high bits increment.
     */
    if (!(++SpringMotorModel_1__M->Timing.clockTick0)) {
      ++SpringMotorModel_1__M->Timing.clockTickH0;
    }

    SpringMotorModel_1__M->Timing.t[0] = rtsiGetSolverStopTime
      (&SpringMotorModel_1__M->solverInfo);

    {
      /* Update absolute timer for sample time: [0.001s, 0.0s] */
      /* The "clockTick1" counts the number of times the code of this task has
       * been executed. The resolution of this integer timer is 0.001, which is the step size
       * of the task. Size of "clockTick1" ensures timer will not overflow during the
       * application lifespan selected.
       * Timer of this task consists of two 32 bit unsigned integers.
       * The two integers represent the low bits Timing.clockTick1 and the high bits
       * Timing.clockTickH1. When the low bit overflows to 0, the high bits increment.
       */
      SpringMotorModel_1__M->Timing.clockTick1++;
      if (!SpringMotorModel_1__M->Timing.clockTick1) {
        SpringMotorModel_1__M->Timing.clockTickH1++;
      }
    }
  }                                    /* end MajorTimeStep */
}

/* Derivatives for root system: '<Root>' */
void SpringMotorModel_1__derivatives(void)
{
  XDot_SpringMotorModel_1__T *_rtXdot;
  _rtXdot = ((XDot_SpringMotorModel_1__T *) SpringMotorModel_1__M->derivs);

  /* Derivatives for Integrator: '<S40>/Integrator' */
  _rtXdot->Integrator_CSTATE = SpringMotorModel_1__B.IntegralGain;

  /* Derivatives for Integrator: '<S35>/Filter' */
  _rtXdot->Filter_CSTATE = SpringMotorModel_1__B.FilterCoefficient;
}

/* Model initialize function */
void SpringMotorModel_1__initialize(void)
{
  /* Registration code */

  /* initialize real-time model */
  (void) memset((void *)SpringMotorModel_1__M, 0,
                sizeof(RT_MODEL_SpringMotorModel_1__T));

  {
    /* Setup solver object */
    rtsiSetSimTimeStepPtr(&SpringMotorModel_1__M->solverInfo,
                          &SpringMotorModel_1__M->Timing.simTimeStep);
    rtsiSetTPtr(&SpringMotorModel_1__M->solverInfo, &rtmGetTPtr
                (SpringMotorModel_1__M));
    rtsiSetStepSizePtr(&SpringMotorModel_1__M->solverInfo,
                       &SpringMotorModel_1__M->Timing.stepSize0);
    rtsiSetdXPtr(&SpringMotorModel_1__M->solverInfo,
                 &SpringMotorModel_1__M->derivs);
    rtsiSetContStatesPtr(&SpringMotorModel_1__M->solverInfo, (real_T **)
                         &SpringMotorModel_1__M->contStates);
    rtsiSetNumContStatesPtr(&SpringMotorModel_1__M->solverInfo,
      &SpringMotorModel_1__M->Sizes.numContStates);
    rtsiSetNumPeriodicContStatesPtr(&SpringMotorModel_1__M->solverInfo,
      &SpringMotorModel_1__M->Sizes.numPeriodicContStates);
    rtsiSetPeriodicContStateIndicesPtr(&SpringMotorModel_1__M->solverInfo,
      &SpringMotorModel_1__M->periodicContStateIndices);
    rtsiSetPeriodicContStateRangesPtr(&SpringMotorModel_1__M->solverInfo,
      &SpringMotorModel_1__M->periodicContStateRanges);
    rtsiSetContStateDisabledPtr(&SpringMotorModel_1__M->solverInfo, (boolean_T**)
      &SpringMotorModel_1__M->contStateDisabled);
    rtsiSetErrorStatusPtr(&SpringMotorModel_1__M->solverInfo,
                          (&rtmGetErrorStatus(SpringMotorModel_1__M)));
    rtsiSetRTModelPtr(&SpringMotorModel_1__M->solverInfo, SpringMotorModel_1__M);
  }

  rtsiSetSimTimeStep(&SpringMotorModel_1__M->solverInfo, MAJOR_TIME_STEP);
  rtsiSetIsMinorTimeStepWithModeChange(&SpringMotorModel_1__M->solverInfo, false);
  rtsiSetIsContModeFrozen(&SpringMotorModel_1__M->solverInfo, false);
  SpringMotorModel_1__M->intgData.y = SpringMotorModel_1__M->odeY;
  SpringMotorModel_1__M->intgData.f[0] = SpringMotorModel_1__M->odeF[0];
  SpringMotorModel_1__M->intgData.f[1] = SpringMotorModel_1__M->odeF[1];
  SpringMotorModel_1__M->intgData.f[2] = SpringMotorModel_1__M->odeF[2];
  SpringMotorModel_1__M->contStates = ((X_SpringMotorModel_1__T *)
    &SpringMotorModel_1__X);
  SpringMotorModel_1__M->contStateDisabled = ((XDis_SpringMotorModel_1__T *)
    &SpringMotorModel_1__XDis);
  SpringMotorModel_1__M->Timing.tStart = (0.0);
  rtsiSetSolverData(&SpringMotorModel_1__M->solverInfo, (void *)
                    &SpringMotorModel_1__M->intgData);
  rtsiSetSolverName(&SpringMotorModel_1__M->solverInfo,"ode3");
  rtmSetTPtr(SpringMotorModel_1__M, &SpringMotorModel_1__M->Timing.tArray[0]);
  rtmSetTFinal(SpringMotorModel_1__M, -1);
  SpringMotorModel_1__M->Timing.stepSize0 = 0.001;

  /* External mode info */
  SpringMotorModel_1__M->Sizes.checksums[0] = (1322957043U);
  SpringMotorModel_1__M->Sizes.checksums[1] = (2704235242U);
  SpringMotorModel_1__M->Sizes.checksums[2] = (2956710271U);
  SpringMotorModel_1__M->Sizes.checksums[3] = (2519135474U);

  {
    static const sysRanDType rtAlwaysEnabled = SUBSYS_RAN_BC_ENABLE;
    static RTWExtModeInfo rt_ExtModeInfo;
    static const sysRanDType *systemRan[11];
    SpringMotorModel_1__M->extModeInfo = (&rt_ExtModeInfo);
    rteiSetSubSystemActiveVectorAddresses(&rt_ExtModeInfo, systemRan);
    systemRan[0] = &rtAlwaysEnabled;
    systemRan[1] = &rtAlwaysEnabled;
    systemRan[2] = &rtAlwaysEnabled;
    systemRan[3] = &rtAlwaysEnabled;
    systemRan[4] = &rtAlwaysEnabled;
    systemRan[5] = &rtAlwaysEnabled;
    systemRan[6] = &rtAlwaysEnabled;
    systemRan[7] = &rtAlwaysEnabled;
    systemRan[8] = &rtAlwaysEnabled;
    systemRan[9] = &rtAlwaysEnabled;
    systemRan[10] = &rtAlwaysEnabled;
    rteiSetModelMappingInfoPtr(SpringMotorModel_1__M->extModeInfo,
      &SpringMotorModel_1__M->SpecialInfo.mappingInfo);
    rteiSetChecksumsPtr(SpringMotorModel_1__M->extModeInfo,
                        SpringMotorModel_1__M->Sizes.checksums);
    rteiSetTFinalTicks(SpringMotorModel_1__M->extModeInfo, -1);
  }

  /* block I/O */
  (void) memset(((void *) &SpringMotorModel_1__B), 0,
                sizeof(B_SpringMotorModel_1__T));

  /* states (continuous) */
  {
    (void) memset((void *)&SpringMotorModel_1__X, 0,
                  sizeof(X_SpringMotorModel_1__T));
  }

  /* disabled states */
  {
    (void) memset((void *)&SpringMotorModel_1__XDis, 0,
                  sizeof(XDis_SpringMotorModel_1__T));
  }

  /* states (dwork) */
  (void) memset((void *)&SpringMotorModel_1__DW, 0,
                sizeof(DW_SpringMotorModel_1__T));

  /* external outputs */
  SpringMotorModel_1__Y.motorPos_Out = 0LL;

  /* Start for MATLABSystem: '<S1>/MATLAB System' */
  /*  Constructor */
  /*  Support name-value pair arguments when constructing the object. */
  SpringMotorModel_1__DW.obj_m.matlabCodegenIsDeleted = false;
  SpringMotorModel_1__DW.objisempty_p = true;

  /*  Do not generate code for sprintf */
  SpringMotorModel_1__DW.obj_m.isInitialized = 1L;

  /*         %% Define output properties */
  /*  Call: void enc_init(int enc, int pinA, int pinB) */
  enc_init(0.0, 2.0, 3.0);
  SpringMotorModel_1__DW.obj_m.isSetupComplete = true;

  /* Start for If: '<S1>/Choose Direction' */
  SpringMotorModel_1__DW.ChooseDirection_ActiveSubsystem = -1;

  /* Start for MATLABSystem: '<S1>/Enable' */
  SpringMotorModel_1__DW.obj_b.matlabCodegenIsDeleted = false;
  SpringMotorModel_1__DW.objisempty_k = true;
  SpringMotorModel_1__DW.obj_b.isInitialized = 1L;
  SpringMotorModel_1__DW.obj_b.PWMDriverObj.MW_PWM_HANDLE = MW_PWM_Open(5UL, 0.0,
    0.0);
  SpringMotorModel_1__DW.obj_b.isSetupComplete = true;

  /* Start for MATLABSystem: '<S1>/Driver In1' */
  SpringMotorModel_1__DW.obj_l.matlabCodegenIsDeleted = false;
  SpringMotorModel_1__DW.objisempty_b = true;
  SpringMotorModel_1__DW.obj_l.isInitialized = 1L;
  digitalIOSetup(30, 1);
  SpringMotorModel_1__DW.obj_l.isSetupComplete = true;

  /* Start for MATLABSystem: '<S1>/Driver In2' */
  SpringMotorModel_1__DW.obj.matlabCodegenIsDeleted = false;
  SpringMotorModel_1__DW.objisempty_e = true;
  SpringMotorModel_1__DW.obj.isInitialized = 1L;
  digitalIOSetup(31, 1);
  SpringMotorModel_1__DW.obj.isSetupComplete = true;

  /* Start for MATLABSystem: '<Root>/Standard Servo Write' */
  SpringMotorModel_1__DW.obj_g.matlabCodegenIsDeleted = false;
  SpringMotorModel_1__DW.objisempty = true;
  SpringMotorModel_1__DW.obj_g.isInitialized = 1L;
  MW_servoAttach(0, 9);
  SpringMotorModel_1__DW.obj_g.isSetupComplete = true;

  /* Start for MATLABSystem: '<Root>/Magnet Digital Output' */
  SpringMotorModel_1__DW.obj_j.matlabCodegenIsDeleted = false;
  SpringMotorModel_1__DW.objisempty_h = true;
  SpringMotorModel_1__DW.obj_j.isInitialized = 1L;
  digitalIOSetup(51, 1);
  SpringMotorModel_1__DW.obj_j.isSetupComplete = true;

  /* InitializeConditions for Integrator: '<S40>/Integrator' */
  SpringMotorModel_1__X.Integrator_CSTATE =
    SpringMotorModel_1__P.PIDController_InitialConditio_o;

  /* InitializeConditions for Integrator: '<S35>/Filter' */
  SpringMotorModel_1__X.Filter_CSTATE =
    SpringMotorModel_1__P.PIDController_InitialConditionF;
}

/* Model terminate function */
void SpringMotorModel_1__terminate(void)
{
  /* Terminate for MATLABSystem: '<S1>/MATLAB System' */
  if (!SpringMotorModel_1__DW.obj_m.matlabCodegenIsDeleted) {
    SpringMotorModel_1__DW.obj_m.matlabCodegenIsDeleted = true;
  }

  /* End of Terminate for MATLABSystem: '<S1>/MATLAB System' */

  /* Terminate for MATLABSystem: '<S1>/Enable' */
  if (!SpringMotorModel_1__DW.obj_b.matlabCodegenIsDeleted) {
    SpringMotorModel_1__DW.obj_b.matlabCodegenIsDeleted = true;
    if ((SpringMotorModel_1__DW.obj_b.isInitialized == 1L) &&
        SpringMotorModel_1__DW.obj_b.isSetupComplete) {
      SpringMotorModel_1__DW.obj_b.PWMDriverObj.MW_PWM_HANDLE = MW_PWM_GetHandle
        (5UL);
      MW_PWM_SetDutyCycle
        (SpringMotorModel_1__DW.obj_b.PWMDriverObj.MW_PWM_HANDLE, 0.0);
      SpringMotorModel_1__DW.obj_b.PWMDriverObj.MW_PWM_HANDLE = MW_PWM_GetHandle
        (5UL);
      MW_PWM_Close(SpringMotorModel_1__DW.obj_b.PWMDriverObj.MW_PWM_HANDLE);
    }
  }

  /* End of Terminate for MATLABSystem: '<S1>/Enable' */

  /* Terminate for MATLABSystem: '<S1>/Driver In1' */
  if (!SpringMotorModel_1__DW.obj_l.matlabCodegenIsDeleted) {
    SpringMotorModel_1__DW.obj_l.matlabCodegenIsDeleted = true;
  }

  /* End of Terminate for MATLABSystem: '<S1>/Driver In1' */

  /* Terminate for MATLABSystem: '<S1>/Driver In2' */
  if (!SpringMotorModel_1__DW.obj.matlabCodegenIsDeleted) {
    SpringMotorModel_1__DW.obj.matlabCodegenIsDeleted = true;
  }

  /* End of Terminate for MATLABSystem: '<S1>/Driver In2' */

  /* Terminate for MATLABSystem: '<Root>/Standard Servo Write' */
  if (!SpringMotorModel_1__DW.obj_g.matlabCodegenIsDeleted) {
    SpringMotorModel_1__DW.obj_g.matlabCodegenIsDeleted = true;
  }

  /* End of Terminate for MATLABSystem: '<Root>/Standard Servo Write' */

  /* Terminate for MATLABSystem: '<Root>/Magnet Digital Output' */
  if (!SpringMotorModel_1__DW.obj_j.matlabCodegenIsDeleted) {
    SpringMotorModel_1__DW.obj_j.matlabCodegenIsDeleted = true;
  }

  /* End of Terminate for MATLABSystem: '<Root>/Magnet Digital Output' */
}
