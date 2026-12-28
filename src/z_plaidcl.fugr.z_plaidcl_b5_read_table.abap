FUNCTION z_plaidcl_b5_read_table.
*"----------------------------------------------------------------------
*"*"Local Interface:
*"  IMPORTING
*"     VALUE(IV_TABNAME) TYPE  TABNAME
*"     VALUE(IT_KEY_FIELDS) TYPE  STRING_TABLE
*"     VALUE(IT_FIELDS) TYPE  STRING_TABLE OPTIONAL
*"     VALUE(IT_PREDICATES) TYPE  STRING_TABLE OPTIONAL
*"     VALUE(IV_ROWCOUNT) TYPE  I DEFAULT 1000
*"     VALUE(IV_CONT_STATE) TYPE  STRING OPTIONAL
*"     VALUE(IV_META_ONLY) TYPE  BOOLE_D DEFAULT ' '
*"  EXPORTING
*"     VALUE(ET_DATA) TYPE  STRING_TABLE
*"     VALUE(ET_META) TYPE  DFIES_TABLE
*"     VALUE(EV_ROW_COUNT) TYPE  I
*"     VALUE(EV_MORE) TYPE  BOOLE_D
*"     VALUE(EV_CONT_STATE) TYPE  STRING
*"  EXCEPTIONS
*"      INVALID_TABLE
*"      TABLE_NOT_FOUND
*"      VIEW_NOT_SUPPORTED
*"      NOT_AUTHORIZED
*"      INVALID_KEY_FIELDS
*"      KEY_NOT_UNIQUE
*"      INVALID_FIELD
*"      INVALID_PREDICATE
*"      INVALID_CONT_STATE
*"      INVALID_ROWCOUNT
*"      INTERNAL_ERROR
*"      ROW_BUDGET_EXCEEDED
*"----------------------------------------------------------------------



  CLEAR: et_data, et_meta, ev_row_count, ev_cont_state.
  ev_more = abap_false.

  DATA(ls_run) = lcl_b5_orchestrator=>run(
    iv_tabname    = iv_tabname
    it_key_fields = it_key_fields
    it_fields     = it_fields
    it_predicates = it_predicates
    iv_rowcount   = iv_rowcount
    iv_cont_state = iv_cont_state
    " Only 'X' selects meta-only; any other value is a normal, fully checked read.
    iv_meta_only  = xsdbool( iv_meta_only = abap_true ) ).

  CASE ls_run-error_code.
    WHEN ''.
      et_data       = ls_run-data.
      et_meta       = ls_run-meta.
      ev_row_count  = ls_run-row_count.
      ev_more       = ls_run-more.
      ev_cont_state = ls_run-cont_state.
    WHEN 'INVALID_TABLE'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING invalid_table.
    WHEN 'TABLE_NOT_FOUND'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING table_not_found.
    WHEN 'VIEW_NOT_SUPPORTED'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING view_not_supported.
    WHEN 'NOT_AUTHORIZED'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING not_authorized.
    WHEN 'INVALID_KEY_FIELDS'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING invalid_key_fields.
    WHEN 'KEY_NOT_UNIQUE'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING key_not_unique.
    WHEN 'INVALID_FIELD'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING invalid_field.
    WHEN 'INVALID_PREDICATE'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING invalid_predicate.
    WHEN 'INVALID_CONT_STATE'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING invalid_cont_state.
    WHEN 'INVALID_ROWCOUNT'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING invalid_rowcount.
    WHEN 'ROW_BUDGET_EXCEEDED'.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING row_budget_exceeded.
    WHEN OTHERS.
      MESSAGE e001(00) WITH ls_run-msgv1 ls_run-msgv2 ls_run-msgv3 ls_run-msgv4 RAISING internal_error.
  ENDCASE.

ENDFUNCTION.
