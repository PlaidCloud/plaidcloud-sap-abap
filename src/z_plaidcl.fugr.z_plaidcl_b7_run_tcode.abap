FUNCTION z_plaidcl_b7_run_tcode.
*"----------------------------------------------------------------------
*"*"Local Interface:
*"  IMPORTING
*"     VALUE(IV_TCODE) TYPE  TCODE OPTIONAL
*"     VALUE(IV_REPORT) TYPE  PROGRAMM OPTIONAL
*"     VALUE(IV_MAX_ROWS) TYPE  I DEFAULT 10000
*"     VALUE(IT_SELECTION) TYPE  STRING_TABLE OPTIONAL
*"  EXPORTING
*"     VALUE(EV_TIER) TYPE  STRING
*"     VALUE(EV_TIER_LABEL) TYPE  STRING
*"     VALUE(EV_PROGRAM) TYPE  PROGRAMM
*"     VALUE(EV_TCODE) TYPE  TCODE
*"     VALUE(EV_REFUSED) TYPE  BOOLE_D
*"     VALUE(EV_REFUSAL_REASON) TYPE  STRING
*"     VALUE(EV_ROW_COUNT) TYPE  I
*"     VALUE(EV_COLUMN_COUNT) TYPE  I
*"     VALUE(EV_TRUNCATED) TYPE  BOOLE_D
*"     VALUE(EV_DELIMITER) TYPE  STRING
*"     VALUE(EV_SKIPPED_COLUMNS) TYPE  STRING
*"     VALUE(EV_WRITES_DETECTED) TYPE  BOOLE_D
*"     VALUE(EV_INDETERMINATE) TYPE  BOOLE_D
*"     VALUE(ET_FIELDS) TYPE  STRING_TABLE
*"     VALUE(ET_ROWS) TYPE  STRING_TABLE
*"  EXCEPTIONS
*"      INVALID_INPUT
*"      NOT_FOUND
*"      NOT_AUTHORIZED
*"      MAX_ROWS_EXCEEDED
*"      CAPTURE_ABORTED
*"----------------------------------------------------------------------



  DATA lv_v1      TYPE symsgv.
  DATA lv_v2      TYPE symsgv.
  DATA lv_v3      TYPE symsgv.
  DATA lv_v4      TYPE symsgv.
  DATA lt_sel     TYPE ty_b7_seltab.
  DATA lv_sel_ok  TYPE abap_bool.
  DATA lv_err     TYPE string.
  DATA lv_program TYPE programm.
  DATA ls_meta    TYPE ty_b7_meta.
  DATA lv_pgmna   TYPE tstc-pgmna.
  DATA lv_exists  TYPE trdir-name.
  DATA lv_missing TYPE string.

  CLEAR: ev_tier, ev_tier_label, ev_program, ev_tcode, ev_refused, ev_refusal_reason,
         ev_row_count, ev_column_count, ev_truncated, ev_delimiter, ev_skipped_columns,
         ev_writes_detected, ev_indeterminate, et_fields, et_rows.

  IF ( iv_tcode IS INITIAL AND iv_report IS INITIAL )
     OR ( iv_tcode IS NOT INITIAL AND iv_report IS NOT INITIAL ).
    lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = `Supply exactly one of IV_TCODE / IV_REPORT.`
                                          IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
  ENDIF.

  IF iv_max_rows < 1.
    lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = |IV_MAX_ROWS must be at least 1, got { iv_max_rows }.|
                                          IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
  ENDIF.
  IF iv_max_rows > lcl_b7_tcode_capture=>c_max_rows.
    lcl_b7_tcode_capture=>message_chunks(
      EXPORTING pv_text = |IV_MAX_ROWS { iv_max_rows } exceeds the maximum { lcl_b7_tcode_capture=>c_max_rows }.|
      IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING max_rows_exceeded.
  ENDIF.

  lcl_b7_tcode_capture=>decode_selection(
    EXPORTING pt_wire  = it_selection
    IMPORTING et_sel   = lt_sel
              ev_ok    = lv_sel_ok
              ev_error = lv_err ).
  IF lv_sel_ok = abap_false.
    lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = lv_err
                                          IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
  ENDIF.

  IF iv_report IS NOT INITIAL.
    lv_program = iv_report.
  ELSE.
    " Classic report transactions only; parameter/OO transactions refuse.
    SELECT SINGLE pgmna FROM tstc INTO lv_pgmna WHERE tcode = iv_tcode.
    IF sy-subrc <> 0.
      lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = |Transaction [{ iv_tcode }] not found in TSTC.|
                                            IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
      MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_found.
    ENDIF.
    IF lv_pgmna IS INITIAL.
      ls_meta-tcode          = iv_tcode.
      ls_meta-tier           = 'C'.
      ls_meta-tier_label     = 'REFUSED'.
      ls_meta-refused        = abap_true.
      ls_meta-refusal_reason = |Refused: transaction [{ iv_tcode }] has no TSTC-PGMNA (parameter/OO transaction).|.
      lcl_b7_tcode_capture=>flatten_meta(
        EXPORTING ps_meta            = ls_meta
        IMPORTING ev_tier            = ev_tier
                  ev_tier_label      = ev_tier_label
                  ev_program         = ev_program
                  ev_tcode           = ev_tcode
                  ev_refused         = ev_refused
                  ev_refusal_reason  = ev_refusal_reason
                  ev_row_count       = ev_row_count
                  ev_column_count    = ev_column_count
                  ev_truncated       = ev_truncated
                  ev_delimiter       = ev_delimiter
                  ev_skipped_columns = ev_skipped_columns ).
      ev_indeterminate = abap_true.
      RETURN.
    ENDIF.
    lv_program = lv_pgmna.
  ENDIF.

  SELECT SINGLE name FROM trdir INTO lv_exists WHERE name = lv_program.
  IF sy-subrc <> 0.
    lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = |Program [{ lv_program }] not found in TRDIR.|
                                          IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_found.
  ENDIF.

  " Contract 1: SAP's own S_TCODE / S_PROGRAM before any source read or SUBMIT.
  CALL FUNCTION 'Z_PLAIDCL_B10_CHECK_PROGRAM'
    EXPORTING
      iv_program        = lv_program
      iv_tcode          = iv_tcode
    EXCEPTIONS
      not_authorized    = 1
      program_not_found = 2
      OTHERS            = 3.
  CASE sy-subrc.
    WHEN 0.
    WHEN 2.
      lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = |Program [{ lv_program }] not found (authorization gate).|
                                            IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
      MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_found.
    WHEN OTHERS.
      lcl_b7_tcode_capture=>message_chunks(
        EXPORTING pv_text = |Not authorized to run program [{ lv_program }] (tcode [{ iv_tcode }]).|
        IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
      MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_authorized.
  ENDCASE.

  DATA(ls_source) = lcl_b7_tcode_capture=>read_source( lv_program ).
  IF ls_source-denied = abap_true.
    lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = ls_source-denied_reason
                                          IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_authorized.
  ENDIF.
  " An unknown SELNAME would be ignored by SUBMIT: the run would be unfiltered.
  lcl_b7_tcode_capture=>check_selnames( EXPORTING ps_source    = ls_source
                                                  pt_selection = lt_sel
                                        IMPORTING ev_ok        = lv_sel_ok
                                                  ev_error     = lv_err ).
  IF lv_sel_ok = abap_false.
    lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = lv_err
                                          IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
  ENDIF.
  DATA(ls_writes) = lcl_b7_tcode_capture=>scan_writes( ls_source ).
  ev_writes_detected = ls_writes-writes_detected.
  ev_indeterminate   = ls_writes-indeterminate.

  ls_meta       = lcl_b7_tcode_capture=>classify_source( ls_source ).
  ls_meta-tcode = iv_tcode.
  " RR2: a write scan stopped by the regex engine limit can't vouch for the source.
  IF ls_meta-refused = abap_false AND line_exists( ls_writes-findings[ stmt_type = `REGEX_TOO_COMPLEX` ] ).
    ls_meta-tier           = 'C'.
    ls_meta-tier_label     = 'REFUSED'.
    ls_meta-refused        = abap_true.
    ls_meta-refusal_reason = |Refused: the write-capability scan of [{ lv_program }] hit the regex engine's | &&
                             |complexity limit, so the source was not fully analysed.|.
  ENDIF.

  IF ls_meta-refused = abap_false.
    lcl_b7_tcode_capture=>check_coverage(
      EXPORTING ps_source         = ls_source
                pt_selection      = lt_sel
      IMPORTING ev_ok             = lv_sel_ok
                ev_missing_fields = lv_missing ).
    IF lv_sel_ok = abap_false.
      ls_meta-tier           = 'C'.
      ls_meta-tier_label     = 'REFUSED'.
      ls_meta-refused        = abap_true.
      ls_meta-refusal_reason = |Refused: obligatory selection field(s) not supplied with a value: [{ lv_missing }].|.
    ENDIF.
  ENDIF.

  IF ls_meta-refused = abap_false AND sy-batch = 'X'.
    " RB1: inside a background job (B12) the job is the isolation boundary --
    " an abort cancels it (TBTCO A -> RUN_FAILED). A NONE hop from here would
    " run the report in a DIALOG work process: cut at the dialog runtime
    " limit, out of CANCEL's reach, and holding a second work process. So the
    " worker body, gates included, runs in this process.
    DATA ls_bmeta TYPE ty_b7_meta.
    DATA lv_berr  TYPE i.
    DATA lv_btext TYPE string.
    lcl_b7_tcode_capture=>worker_body(
      EXPORTING pv_program    = lv_program
                pv_tcode      = iv_tcode
                pv_max_rows   = iv_max_rows
                pt_wire_sel   = it_selection
      IMPORTING es_meta       = ls_bmeta
                et_fields     = et_fields
                et_rows       = et_rows
                ev_error      = lv_berr
                ev_error_text = lv_btext ).
    IF lv_berr <> 0.
      lcl_b7_tcode_capture=>message_chunks( EXPORTING pv_text = lv_btext
                                            IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
      CASE lv_berr.
        WHEN lcl_b7_tcode_capture=>c_err_not_found.
          MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_found.
        WHEN lcl_b7_tcode_capture=>c_err_not_authorized.
          MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_authorized.
        WHEN lcl_b7_tcode_capture=>c_err_max_rows.
          MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING max_rows_exceeded.
        WHEN OTHERS.
          MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
      ENDCASE.
    ENDIF.
    ls_meta = ls_bmeta.
    IF ls_meta-refused = abap_true.
      CLEAR: et_fields, et_rows.
    ENDIF.
  ELSEIF ls_meta-refused = abap_false.
    " Isolation (addendum D): the SUBMIT runs in a private loopback session via
    " DESTINATION 'NONE', so an uncatchable DYNPRO_SEND_IN_BACKGROUND / MESSAGE
    " abort in the target report kills only that session and comes back as
    " SYSTEM_FAILURE -> CAPTURE_ABORTED (text carried). The connection is closed
    " after the call so the report's ABAP/SET PARAMETER memory cannot leak.
    DATA lv_msg     TYPE c LENGTH 200.
    DATA lv_wtier   TYPE string.
    DATA lv_wlabel  TYPE string.
    DATA lv_wref    TYPE boole_d.
    DATA lv_wreason TYPE string.
    CALL FUNCTION 'Z_PLAIDCL_B7_CAPTURE_WORKER' DESTINATION 'NONE'
      EXPORTING
        iv_program            = lv_program
        iv_tcode              = iv_tcode
        iv_max_rows           = iv_max_rows
        it_selection          = it_selection
      IMPORTING
        ev_tier               = lv_wtier
        ev_tier_label         = lv_wlabel
        ev_refused            = lv_wref
        ev_refusal_reason     = lv_wreason
        ev_row_count          = ls_meta-row_count
        ev_column_count       = ls_meta-column_count
        ev_truncated          = ls_meta-truncated
        ev_skipped_columns    = ls_meta-skipped_columns
        et_fields             = et_fields
        et_rows               = et_rows
      EXCEPTIONS
        invalid_input         = 1
        not_found             = 2
        not_authorized        = 3
        max_rows_exceeded     = 4
        system_failure        = 5 MESSAGE lv_msg
        communication_failure = 6 MESSAGE lv_msg
        OTHERS                = 7.
    DATA(lv_wrc) = sy-subrc.
    " A named worker exception carries the worker's own text (the gate's reason) in sy-msgv.
    lv_v1 = sy-msgv1.
    lv_v2 = sy-msgv2.
    lv_v3 = sy-msgv3.
    lv_v4 = sy-msgv4.
    CALL FUNCTION 'RFC_CONNECTION_CLOSE'
      EXPORTING  destination = 'NONE'
      EXCEPTIONS OTHERS      = 0.
    CASE lv_wrc.
      WHEN 0.
        IF lv_wref = abap_true.
          ls_meta-tier           = lv_wtier.
          ls_meta-tier_label     = lv_wlabel.
          ls_meta-refused        = abap_true.
          ls_meta-refusal_reason = lv_wreason.
          CLEAR: et_fields, et_rows.
        ENDIF.
      WHEN 1.
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING invalid_input.
      WHEN 2.
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_found.
      WHEN 3.
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING not_authorized.
      WHEN 4.
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING max_rows_exceeded.
      WHEN OTHERS.
        lcl_b7_tcode_capture=>message_chunks(
          EXPORTING pv_text = |Capture aborted for [{ lv_program }] (isolated session, rc={ lv_wrc }): { lv_msg }|
          IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
        MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 RAISING capture_aborted.
    ENDCASE.
  ENDIF.

  lcl_b7_tcode_capture=>flatten_meta(
    EXPORTING ps_meta            = ls_meta
    IMPORTING ev_tier            = ev_tier
              ev_tier_label      = ev_tier_label
              ev_program         = ev_program
              ev_tcode           = ev_tcode
              ev_refused         = ev_refused
              ev_refusal_reason  = ev_refusal_reason
              ev_row_count       = ev_row_count
              ev_column_count    = ev_column_count
              ev_truncated       = ev_truncated
              ev_delimiter       = ev_delimiter
              ev_skipped_columns = ev_skipped_columns ).

ENDFUNCTION.
