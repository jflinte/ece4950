/*
 * SpringMotorModel_1__data.c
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

#include "SpringMotorModel_1_.h"

/* Block parameters (default storage) */
P_SpringMotorModel_1__T SpringMotorModel_1__P = {
  /* Mask Parameter: PIDController_D
   * Referenced by: '<S33>/Derivative Gain'
   */
  0.05,

  /* Mask Parameter: PIDController_I
   * Referenced by: '<S37>/Integral Gain'
   */
  0.01,

  /* Mask Parameter: PIDController_InitialConditionF
   * Referenced by: '<S35>/Filter'
   */
  0.0,

  /* Mask Parameter: PIDController_InitialConditio_o
   * Referenced by: '<S40>/Integrator'
   */
  0.0,

  /* Mask Parameter: PIDController_N
   * Referenced by: '<S43>/Filter Coefficient'
   */
  100.0,

  /* Mask Parameter: PIDController_P
   * Referenced by: '<S45>/Proportional Gain'
   */
  0.5,

  /* Expression: 0.001
   * Referenced by: '<S1>/MATLAB System'
   */
  0.001,

  /* Expression: 225
   * Referenced by: '<Root>/Constant1'
   */
  225.0,

  /* Expression: 0
   * Referenced by: '<Root>/desiredPosition'
   */
  0.0,

  /* Expression: 0
   * Referenced by: '<Root>/Constant'
   */
  0.0,

  /* Expression: 0
   * Referenced by: '<Root>/Switch'
   */
  0.0,

  /* Expression: 5
   * Referenced by: '<S1>/Saturation'
   */
  5.0,

  /* Expression: -5
   * Referenced by: '<S1>/Saturation'
   */
  -5.0,

  /* Expression: 255/3
   * Referenced by: '<S1>/Gain'
   */
  85.0,

  /* Expression: 10
   * Referenced by: '<Root>/Constant2'
   */
  10.0,

  /* Computed Parameter: angular_positionrelative_countC
   * Referenced by: '<S1>/angular_position =  [relative_count//COUNTS_PER_REV] *360 degrees'
   */
  1105604738L,

  /* Computed Parameter: MagnetCommand_Value
   * Referenced by: '<Root>/MagnetCommand'
   */
  true,

  /* Start of '<S1>/Constant Position' */
  {
    /* Expression: 0
     * Referenced by: '<S3>/Constant'
     */
    0.0,

    /* Expression: 0
     * Referenced by: '<S3>/Constant1'
     */
    0.0
  }
  ,

  /* End of '<S1>/Constant Position' */

  /* Start of '<S1>/Motor Direction 2' */
  {
    /* Expression: 0
     * Referenced by: '<S4>/Constant'
     */
    0.0,

    /* Expression: 1
     * Referenced by: '<S4>/Constant1'
     */
    1.0
  }
  ,

  /* End of '<S1>/Motor Direction 2' */

  /* Start of '<S1>/Motor Direction1' */
  {
    /* Expression: 1
     * Referenced by: '<S5>/Constant'
     */
    1.0,

    /* Expression: 0
     * Referenced by: '<S5>/Constant1'
     */
    0.0
  }
  /* End of '<S1>/Motor Direction1' */
};
