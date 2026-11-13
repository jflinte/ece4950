/*
 * SpringMotorModel_1__types.h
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

#ifndef SpringMotorModel_1__types_h_
#define SpringMotorModel_1__types_h_
#include "rtwtypes.h"
#include "MW_SVD.h"
#ifndef struct_tag_bpMNyLZPCJBeBnOB7xlwFB
#define struct_tag_bpMNyLZPCJBeBnOB7xlwFB

struct tag_bpMNyLZPCJBeBnOB7xlwFB
{
  int16_T __dummy;
};

#endif                                 /* struct_tag_bpMNyLZPCJBeBnOB7xlwFB */

#ifndef typedef_b_arduinodriver_ArduinoDigita_T
#define typedef_b_arduinodriver_ArduinoDigita_T

typedef struct tag_bpMNyLZPCJBeBnOB7xlwFB b_arduinodriver_ArduinoDigita_T;

#endif                             /* typedef_b_arduinodriver_ArduinoDigita_T */

#ifndef struct_tag_ldqgYDWP5Rq6U8J4ptL7cG
#define struct_tag_ldqgYDWP5Rq6U8J4ptL7cG

struct tag_ldqgYDWP5Rq6U8J4ptL7cG
{
  boolean_T matlabCodegenIsDeleted;
  int32_T isInitialized;
  boolean_T isSetupComplete;
  b_arduinodriver_ArduinoDigita_T DigitalIODriverObj;
};

#endif                                 /* struct_tag_ldqgYDWP5Rq6U8J4ptL7cG */

#ifndef typedef_codertarget_arduinobase_block_T
#define typedef_codertarget_arduinobase_block_T

typedef struct tag_ldqgYDWP5Rq6U8J4ptL7cG codertarget_arduinobase_block_T;

#endif                             /* typedef_codertarget_arduinobase_block_T */

#ifndef struct_tag_THwWBY9YFNkNDxiODvU89D
#define struct_tag_THwWBY9YFNkNDxiODvU89D

struct tag_THwWBY9YFNkNDxiODvU89D
{
  MW_Handle_Type MW_PWM_HANDLE;
};

#endif                                 /* struct_tag_THwWBY9YFNkNDxiODvU89D */

#ifndef typedef_e_matlabshared_ioclient_perip_T
#define typedef_e_matlabshared_ioclient_perip_T

typedef struct tag_THwWBY9YFNkNDxiODvU89D e_matlabshared_ioclient_perip_T;

#endif                             /* typedef_e_matlabshared_ioclient_perip_T */

#ifndef struct_tag_c1LrmxoqxwjoXkZhzKTz4G
#define struct_tag_c1LrmxoqxwjoXkZhzKTz4G

struct tag_c1LrmxoqxwjoXkZhzKTz4G
{
  boolean_T matlabCodegenIsDeleted;
  int32_T isInitialized;
  boolean_T isSetupComplete;
  e_matlabshared_ioclient_perip_T PWMDriverObj;
};

#endif                                 /* struct_tag_c1LrmxoqxwjoXkZhzKTz4G */

#ifndef typedef_codertarget_arduinobase_inter_T
#define typedef_codertarget_arduinobase_inter_T

typedef struct tag_c1LrmxoqxwjoXkZhzKTz4G codertarget_arduinobase_inter_T;

#endif                             /* typedef_codertarget_arduinobase_inter_T */

#ifndef struct_tag_5BI4Vs8VF6VibLRLnF8B5
#define struct_tag_5BI4Vs8VF6VibLRLnF8B5

struct tag_5BI4Vs8VF6VibLRLnF8B5
{
  boolean_T matlabCodegenIsDeleted;
  int32_T isInitialized;
  boolean_T isSetupComplete;
};

#endif                                 /* struct_tag_5BI4Vs8VF6VibLRLnF8B5 */

#ifndef typedef_Encoder_arduino_SpringMotorMo_T
#define typedef_Encoder_arduino_SpringMotorMo_T

typedef struct tag_5BI4Vs8VF6VibLRLnF8B5 Encoder_arduino_SpringMotorMo_T;

#endif                             /* typedef_Encoder_arduino_SpringMotorMo_T */

#ifndef struct_tag_4qD4qQedJTlgQ31V4WZwDF
#define struct_tag_4qD4qQedJTlgQ31V4WZwDF

struct tag_4qD4qQedJTlgQ31V4WZwDF
{
  boolean_T matlabCodegenIsDeleted;
  int32_T isInitialized;
  boolean_T isSetupComplete;
};

#endif                                 /* struct_tag_4qD4qQedJTlgQ31V4WZwDF */

#ifndef typedef_codertarget_arduinobase_int_n_T
#define typedef_codertarget_arduinobase_int_n_T

typedef struct tag_4qD4qQedJTlgQ31V4WZwDF codertarget_arduinobase_int_n_T;

#endif                             /* typedef_codertarget_arduinobase_int_n_T */

/* Parameters for system: '<S1>/Motor Direction1' */
typedef struct P_MotorDirection1_SpringMotor_T_ P_MotorDirection1_SpringMotor_T;

/* Parameters (default storage) */
typedef struct P_SpringMotorModel_1__T_ P_SpringMotorModel_1__T;

/* Forward declaration for rtModel */
typedef struct tag_RTM_SpringMotorModel_1__T RT_MODEL_SpringMotorModel_1__T;

#endif                                 /* SpringMotorModel_1__types_h_ */
