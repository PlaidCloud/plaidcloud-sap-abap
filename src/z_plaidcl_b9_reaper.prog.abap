REPORT z_plaidcl_b9_reaper.

TYPES ty_plaidcl_job_key TYPE zcl_plaidcl_stage=>ty_plaidcl_job_key.
TYPES ty_plaidcl_stage_hdr TYPE zcl_plaidcl_stage=>ty_plaidcl_stage_hdr.
TYPES ty_plaidcl_stage_ctrl TYPE zcl_plaidcl_stage=>ty_plaidcl_stage_ctrl.

CONSTANTS gc_b9_reap_ttl_secs TYPE i VALUE 86400.
" LCL_PLAIDCL_STAGE=>IS_TOKEN's shape; matches() ignores CHAR trailing blanks.
CONSTANTS gc_b9_token_regex TYPE c LENGTH 15 VALUE 'PC_[0-9A-F]{19}'.

TYPES: BEGIN OF ty_b9_stat,
         srtfd          TYPE indx-srtfd,
         last_activity  TYPE timestampl,
         age_secs       TYPE i,
         total_rows     TYPE i,
         bytes          TYPE i,
         ttl_exceeded   TYPE abap_bool,
         reaped         TYPE abap_bool,
         skipped_active TYPE abap_bool,
         stale_layout   TYPE abap_bool,
       END OF ty_b9_stat.
TYPES tt_b9_stat  TYPE STANDARD TABLE OF ty_b9_stat WITH EMPTY KEY.
TYPES tt_b9_srtfd TYPE STANDARD TABLE OF indx-srtfd WITH EMPTY KEY.

TYPES: BEGIN OF ty_b9v_job,
         jobname  TYPE tbtcjob-jobname,
         jobcount TYPE tbtcjob-jobcount,
       END OF ty_b9v_job.
TYPES tt_b9v_jobs TYPE STANDARD TABLE OF ty_b9v_job WITH EMPTY KEY.

SELECTION-SCREEN COMMENT /1(60) txt_dry.
PARAMETERS p_dryrun AS CHECKBOX DEFAULT abap_true.

INITIALIZATION.
  " SELECTION-SCREEN COMMENT names are capped at 8 characters.
  txt_dry = 'Dry run: report only, never delete (uncheck to actually reap)'.

START-OF-SELECTION.
  PERFORM run_reaper USING p_dryrun.

FORM now_timestamp CHANGING pv_now TYPE timestampl.
  GET TIME STAMP FIELD pv_now.
ENDFORM.

FORM far_past_timestamp CHANGING pv_tstmp TYPE timestampl.
  DATA lv_date TYPE d VALUE '20200101'.
  DATA lv_time TYPE t VALUE '000000'.
  CONVERT DATE lv_date TIME lv_time INTO TIME STAMP pv_tstmp TIME ZONE 'UTC'.
ENDFORM.

" TIMESTAMPL is not linear in seconds across a day/month boundary, so
" never subtract two of them with plain arithmetic.
FORM age_seconds USING pv_from TYPE timestampl
                       pv_now  TYPE timestampl
              CHANGING pv_secs TYPE i.
  " P LENGTH 8 DECIMALS 7 overflows past ~3 years of idle time (dumped
  " BCD_FIELD_OVERFLOW on A4H for a token idle since 2020).
  DATA lv_secs TYPE p LENGTH 16 DECIMALS 7.
  lv_secs = cl_abap_tstmp=>subtract( tstmp1 = pv_now tstmp2 = pv_from ).
  pv_secs = lv_secs.
ENDFORM.

FORM mark_eligible USING pv_age_secs  TYPE i
                CHANGING pv_eligible TYPE abap_bool.
  pv_eligible = boolc( pv_age_secs > gc_b9_reap_ttl_secs ).
ENDFORM.

FORM collect_tokens CHANGING pt_srtfd TYPE tt_b9_srtfd.
  DATA lv_srtfd TYPE indx-srtfd.
  " PC_ then exactly 19 single-character wildcards: SQL cannot say "hex".
  SELECT DISTINCT srtfd FROM indx INTO TABLE pt_srtfd
    WHERE relid IN ('ZP', 'ZQ', 'ZA')
      AND srtfd LIKE 'PC#____________________' ESCAPE '#'.
  LOOP AT pt_srtfd INTO lv_srtfd.
    IF NOT matches( val = lv_srtfd regex = gc_b9_token_regex ).
      DELETE pt_srtfd.
    ENDIF.
  ENDLOOP.
ENDFORM.

" A record staged under an OLDER layout of TY_PLAIDCL_STAGE_HDR/_CTRL (an
" upgrade from before a type change) dumps CX_SY_IMPORT_MISMATCH_ERROR on
" a plain IMPORT: caught here and reported via PV_STALE, never fatal. A
" record no current FM can decode is stale by definition, so the caller
" reaps it outright rather than trying to age it.
FORM last_activity USING pv_srtfd TYPE indx-srtfd
                CHANGING pv_last  TYPE timestampl
                         pv_stale TYPE abap_bool.
  DATA ls_hdr  TYPE ty_plaidcl_stage_hdr.
  DATA ls_ctrl TYPE ty_plaidcl_stage_ctrl.
  CLEAR: pv_last, pv_stale.
  TRY.
      IMPORT header = ls_hdr FROM DATABASE indx(zp) ID pv_srtfd.
    CATCH cx_sy_import_mismatch_error.
      pv_stale = abap_true.
      RETURN.
  ENDTRY.
  TRY.
      IMPORT ctrl = ls_ctrl FROM DATABASE indx(za) ID pv_srtfd.
    CATCH cx_sy_import_mismatch_error.
      pv_stale = abap_true.
      RETURN.
  ENDTRY.
  pv_last = ls_hdr-created_at.
  IF ls_ctrl-accessed > pv_last.
    pv_last = ls_ctrl-accessed.
  ENDIF.
ENDFORM.

FORM stat_for_token USING pv_srtfd TYPE indx-srtfd
                          pv_now   TYPE timestampl
                 CHANGING ps_stat  TYPE ty_b9_stat
                          pv_found TYPE abap_bool.
  DATA lt_rows  TYPE string_table.
  DATA lv_row   TYPE string.
  DATA lv_hits  TYPE i.
  DATA lv_stale TYPE abap_bool.

  CLEAR ps_stat.
  pv_found = abap_false.
  IF NOT matches( val = pv_srtfd regex = gc_b9_token_regex ).
    RETURN.
  ENDIF.

  SELECT COUNT( * ) FROM indx INTO lv_hits
    WHERE relid IN ('ZP', 'ZQ', 'ZA') AND srtfd = pv_srtfd.
  IF lv_hits = 0.
    RETURN.
  ENDIF.
  pv_found = abap_true.
  ps_stat-srtfd = pv_srtfd.

  " An upgrade from an older TY_PLAIDCL_STAGE_HDR/ROWS layout dumps a
  " plain IMPORT: caught, and the record is stale by definition (no
  " current FM can ever decode it), so the caller reaps it on sight.
  TRY.
      IMPORT rows = lt_rows FROM DATABASE indx(zp) ID pv_srtfd.
    CATCH cx_sy_import_mismatch_error.
      ps_stat-stale_layout = abap_true.
      ps_stat-ttl_exceeded = abap_true.
      RETURN.
  ENDTRY.
  LOOP AT lt_rows INTO lv_row.
    ps_stat-bytes = ps_stat-bytes + strlen( lv_row ).
  ENDLOOP.
  ps_stat-total_rows = lines( lt_rows ).

  PERFORM last_activity USING pv_srtfd CHANGING ps_stat-last_activity lv_stale.
  IF lv_stale = abap_true.
    ps_stat-stale_layout = abap_true.
    ps_stat-ttl_exceeded = abap_true.
    RETURN.
  ENDIF.
  IF ps_stat-last_activity IS INITIAL.
    ps_stat-ttl_exceeded = abap_true.
    RETURN.
  ENDIF.
  PERFORM age_seconds USING ps_stat-last_activity pv_now CHANGING ps_stat-age_secs.
  PERFORM mark_eligible USING ps_stat-age_secs CHANGING ps_stat-ttl_exceeded.
ENDFORM.

FORM reap_token USING pv_srtfd  TYPE indx-srtfd
                      pv_seen   TYPE timestampl
             CHANGING pv_reaped TYPE abap_bool.
  DATA lv_last  TYPE timestampl.
  DATA lv_stale TYPE abap_bool.

  pv_reaped = abap_false.
  PERFORM last_activity USING pv_srtfd CHANGING lv_last lv_stale.
  " Stale-layout tokens are reaped directly by SWEEP_GIVEN_TOKENS (no
  " concurrent-fetch race to protect against for a record no current FM
  " can decode); if one turns up stale only now, back off and let the
  " next run's STAT_FOR_TOKEN catch and reap it via that path instead.
  IF lv_stale = abap_true OR lv_last <> pv_seen.
    RETURN.
  ENDIF.

  DELETE FROM DATABASE indx(zp) ID pv_srtfd.
  DELETE FROM DATABASE indx(zq) ID pv_srtfd.
  DELETE FROM DATABASE indx(za) ID pv_srtfd.
  pv_reaped = abap_true.
ENDFORM.

FORM aggregate_budget USING pt_stats         TYPE tt_b9_stat
                   CHANGING pv_total_tokens TYPE i
                            pv_total_bytes  TYPE i
                            pv_oldest_secs  TYPE i.
  DATA ls_stat TYPE ty_b9_stat.

  pv_total_tokens = lines( pt_stats ).
  pv_total_bytes  = 0.
  pv_oldest_secs  = 0.
  LOOP AT pt_stats INTO ls_stat.
    pv_total_bytes = pv_total_bytes + ls_stat-bytes.
    IF ls_stat-age_secs > pv_oldest_secs.
      pv_oldest_secs = ls_stat-age_secs.
    ENDIF.
  ENDLOOP.
ENDFORM.

FORM write_report USING pt_stats        TYPE tt_b9_stat
                        pv_dryrun      TYPE abap_bool
                        pv_reap_cnt    TYPE i
                        pv_jobkey_cnt  TYPE i.
  DATA lv_total_tokens TYPE i.
  DATA lv_total_bytes  TYPE i.
  DATA lv_oldest_secs  TYPE i.
  DATA ls_stat         TYPE ty_b9_stat.
  DATA lv_mode         TYPE string.

  PERFORM aggregate_budget USING pt_stats CHANGING lv_total_tokens lv_total_bytes lv_oldest_secs.
  IF pv_dryrun = abap_true.
    lv_mode = 'DRY-RUN (report only, nothing deleted)'.
  ELSE.
    lv_mode = 'LIVE (idle tokens deleted)'.
  ENDIF.

  WRITE: / 'B9 STAGING REAPER -- DISK BUDGET'.
  WRITE: / 'mode:', lv_mode.
  WRITE: / 'idle ttl (seconds):', gc_b9_reap_ttl_secs.
  WRITE: / 'tokens:', lv_total_tokens.
  WRITE: / 'staged row characters:', lv_total_bytes.
  WRITE: / 'longest idle (seconds):', lv_oldest_secs.
  WRITE: / 'reaped this run:', pv_reap_cnt.
  WRITE: / 'job-key mappings (ZJ) reaped this run:', pv_jobkey_cnt.
  ULINE.
  WRITE: / 'token / idle_secs / rows / chars / ttl_exceeded / reaped / skipped_active / stale_layout'.
  LOOP AT pt_stats INTO ls_stat.
    WRITE: / ls_stat-srtfd, ls_stat-age_secs, ls_stat-total_rows, ls_stat-bytes,
             ls_stat-ttl_exceeded, ls_stat-reaped, ls_stat-skipped_active, ls_stat-stale_layout.
  ENDLOOP.
ENDFORM.

" B12's job-key->token mapping (SN1) is consumed and deleted by the worker,
" RUN_ASYNC's own submit-failure cleanup, and Z_PLAIDCL_CLOSE. A mapping
" still on file for a job that has already ended (or whose TBTCO row is
" gone) can only be an orphan -- no job step will ever run to claim it -- so
" unlike a PC_ token there is no idle grace period.
FORM collect_job_keys CHANGING pt_srtfd TYPE tt_b9_srtfd.
  SELECT DISTINCT srtfd FROM indx INTO TABLE pt_srtfd WHERE relid = 'ZJ'.
ENDFORM.

FORM sweep_given_job_keys USING pt_srtfd    TYPE tt_b9_srtfd
                                pv_dryrun   TYPE abap_bool
                       CHANGING pv_reap_cnt TYPE i.
  DATA lv_id          TYPE indx-srtfd.
  DATA ls_jobkey      TYPE ty_plaidcl_job_key.
  DATA lv_status      TYPE tbtco-status.
  DATA lv_ended       TYPE abap_bool.
  DATA lv_import_rc   TYPE i.
  DATA lv_recomputed  TYPE indx-srtfd.

  pv_reap_cnt = 0.
  LOOP AT pt_srtfd INTO lv_id.
    CLEAR ls_jobkey.
    TRY.
        IMPORT jobkey = ls_jobkey FROM DATABASE indx(zj) ID lv_id.
        lv_import_rc = sy-subrc.
      CATCH cx_sy_import_mismatch_error.
        CONTINUE.
    ENDTRY.
    IF lv_import_rc <> 0.
      CONTINUE.
    ENDIF.
    " SC1: recompute the key from the payload's own jobname+jobcount via
    " the shared LCL_PLAIDCL_B12_JOBKEY=>DERIVE, and only act on a row
    " that produces exactly this id. A foreign or stale-layout INDX(ZJ)
    " record (or one whose mismatched IMPORT was just caught above) is
    " left alone -- this is a stronger check than a shape regex, and
    " needs no separate JOBCOUNT-from-id substring.
    lv_recomputed = zcl_plaidcl_stage=>derive_jobkey( iv_jobname = ls_jobkey-jobname iv_jobcount = ls_jobkey-jobcount ).
    IF lv_recomputed <> lv_id.
      CONTINUE.
    ENDIF.
    CLEAR lv_status.
    SELECT SINGLE status FROM tbtco INTO lv_status
      WHERE jobname = ls_jobkey-jobname AND jobcount = ls_jobkey-jobcount.
    lv_ended = xsdbool( sy-subrc <> 0 OR lv_status = 'F' OR lv_status = 'A' ).
    IF lv_ended = abap_true AND pv_dryrun = abap_false.
      DELETE FROM DATABASE indx(zj) ID lv_id.
      pv_reap_cnt = pv_reap_cnt + 1.
    ENDIF.
  ENDLOOP.
ENDFORM.

" Takes an explicit id list so the DANGEROUS tests sweep only what they staged.
FORM sweep_given_tokens USING pt_srtfd     TYPE tt_b9_srtfd
                              pv_dryrun    TYPE abap_bool
                     CHANGING pt_stats     TYPE tt_b9_stat
                              pv_reap_cnt  TYPE i.
  DATA lv_now    TYPE timestampl.
  DATA lv_srtfd  TYPE indx-srtfd.
  DATA ls_stat   TYPE ty_b9_stat.
  DATA lv_found  TYPE abap_bool.
  DATA lv_reaped TYPE abap_bool.

  CLEAR pt_stats.
  pv_reap_cnt = 0.
  PERFORM now_timestamp CHANGING lv_now.

  LOOP AT pt_srtfd INTO lv_srtfd.
    PERFORM stat_for_token USING lv_srtfd lv_now CHANGING ls_stat lv_found.
    IF lv_found = abap_false.
      CONTINUE.
    ENDIF.
    IF ls_stat-stale_layout = abap_true.
      " Stale by definition (no current FM can decode it): no idle grace
      " period, and no concurrent-fetch race to protect against the way
      " REAP_TOKEN does for an idle-but-servable record, so delete it
      " directly here rather than through REAP_TOKEN's re-check.
      IF pv_dryrun = abap_false.
        DELETE FROM DATABASE indx(zp) ID lv_srtfd.
        DELETE FROM DATABASE indx(zq) ID lv_srtfd.
        DELETE FROM DATABASE indx(za) ID lv_srtfd.
        ls_stat-reaped = abap_true.
        pv_reap_cnt = pv_reap_cnt + 1.
      ENDIF.
      APPEND ls_stat TO pt_stats.
      CONTINUE.
    ENDIF.
    IF ls_stat-ttl_exceeded = abap_true AND pv_dryrun = abap_false.
      PERFORM reap_token USING lv_srtfd ls_stat-last_activity CHANGING lv_reaped.
      IF lv_reaped = abap_true.
        ls_stat-reaped = abap_true.
        pv_reap_cnt = pv_reap_cnt + 1.
      ELSE.
        ls_stat-skipped_active = abap_true.
      ENDIF.
    ENDIF.
    APPEND ls_stat TO pt_stats.
  ENDLOOP.
ENDFORM.

FORM run_reaper USING pv_dryrun TYPE abap_bool.
  DATA lt_srtfd       TYPE tt_b9_srtfd.
  DATA lt_stats       TYPE tt_b9_stat.
  DATA lv_reap_cnt    TYPE i.
  DATA lt_jobkeys     TYPE tt_b9_srtfd.
  DATA lv_jobkey_cnt  TYPE i.

  PERFORM collect_tokens CHANGING lt_srtfd.
  PERFORM sweep_given_tokens USING lt_srtfd pv_dryrun CHANGING lt_stats lv_reap_cnt.
  PERFORM collect_job_keys CHANGING lt_jobkeys.
  PERFORM sweep_given_job_keys USING lt_jobkeys pv_dryrun CHANGING lv_jobkey_cnt.
  PERFORM write_report USING lt_stats pv_dryrun lv_reap_cnt lv_jobkey_cnt.
ENDFORM.
