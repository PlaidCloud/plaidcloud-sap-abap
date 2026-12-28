FUNCTION z_plaidcl_b14_variants.
*"----------------------------------------------------------------------
*"*"Local Interface:
*"  IMPORTING
*"     VALUE(IV_TCODE) TYPE  TCODE OPTIONAL
*"     VALUE(IV_REPORT) TYPE  PROGRAMM OPTIONAL
*"  EXPORTING
*"     VALUE(EV_PROGRAM) TYPE  PROGRAMM
*"     VALUE(EV_VARIANT_COUNT) TYPE  I
*"     VALUE(ET_VARIANTS) TYPE  STRING_TABLE
*"  EXCEPTIONS
*"      INVALID_INPUT
*"      NOT_FOUND
*"      NOT_AUTHORIZED
*"----------------------------------------------------------------------



  DATA lv_v1 TYPE symsgv.
  DATA lv_v2 TYPE symsgv.
  DATA lv_v3 TYPE symsgv.
  DATA lv_v4 TYPE symsgv.

  CLEAR: ev_program, ev_variant_count, et_variants.

  DATA(ls_resolved) = lcl_b14_variants=>resolve( iv_tcode = iv_tcode iv_report = iv_report ).
  IF ls_resolved-error IS NOT INITIAL.
    lcl_plaidcl_stage=>msg_chunks( EXPORTING iv_text = ls_resolved-text
                                   IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    CASE ls_resolved-error.
      WHEN `NOT_FOUND`.
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_found.
      WHEN `NOT_AUTHORIZED`.
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_authorized.
      WHEN OTHERS.
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
    ENDCASE.
  ENDIF.

  ev_program        = ls_resolved-program.
  et_variants       = lcl_b14_variants=>list( ls_resolved-program ).
  ev_variant_count  = lines( et_variants ).

ENDFUNCTION.
