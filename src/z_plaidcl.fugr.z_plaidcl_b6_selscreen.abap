
FUNCTION z_plaidcl_b6_selscreen.
*"----------------------------------------------------------------------
*"*"Local Interface:
*"  IMPORTING
*"     VALUE(IV_WORKSPACE) TYPE  STRING DEFAULT 'STANDARD'
*"     VALUE(IV_USERGROUP) TYPE  STRING
*"     VALUE(IV_QUERYNAME) TYPE  STRING
*"  EXPORTING
*"     VALUE(EV_FIELD_COUNT) TYPE  I
*"     VALUE(ET_FIELDS) TYPE  STRING_TABLE
*"  EXCEPTIONS
*"      INVALID_INPUT
*"      QUERY_NOT_FOUND
*"      NOT_AUTHORIZED
*"      QUERY_UNAVAILABLE
*"----------------------------------------------------------------------



  DATA lv_v1 TYPE symsgv.
  DATA lv_v2 TYPE symsgv.
  DATA lv_v3 TYPE symsgv.
  DATA lv_v4 TYPE symsgv.

  CLEAR: ev_field_count, et_fields.

  DATA(ls_result) = lcl_b6_query=>describe_selection( iv_workspace = iv_workspace
                                                      iv_usergroup = iv_usergroup
                                                      iv_queryname = iv_queryname ).
  IF ls_result-error IS INITIAL.
    et_fields      = ls_result-fields.
    ev_field_count = lines( et_fields ).
    RETURN.
  ENDIF.

  lcl_plaidcl_stage=>msg_chunks( EXPORTING iv_text = ls_result-text
                                 IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
  CASE ls_result-error.
    WHEN `NOT_AUTHORIZED`.
      MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_authorized.
    WHEN `QUERY_NOT_FOUND`.
      MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING query_not_found.
    WHEN `QUERY_UNAVAILABLE`.
      MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING query_unavailable.
    WHEN OTHERS.
      MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
  ENDCASE.

ENDFUNCTION.
