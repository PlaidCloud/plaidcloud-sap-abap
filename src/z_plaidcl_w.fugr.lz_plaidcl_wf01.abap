*&---------------------------------------------------------------------*
*& Function group Z_PLAIDCL_W: implementations of the classes declared
*& in LZ_PLAIDCL_WTOP.
*&---------------------------------------------------------------------*

CLASS lcl_w_msg IMPLEMENTATION.
  METHOD row.
    DATA lv_text TYPE string.

    rs_row-type        = iv_type.
    rs_row-id          = gc_w_msgid.
    rs_row-number      = iv_number.
    rs_row-message_v1  = iv_v1.
    rs_row-message_v2  = iv_v2.
    rs_row-message_v3  = iv_v3.
    rs_row-message_v4  = iv_v4.
    rs_row-parameter   = iv_parameter.
    rs_row-field       = iv_field.

    " Same texts as message class ZPLAIDCL; filled here so a row never
    " depends on the class being readable.
    CASE iv_number.
      WHEN '001'.
        lv_text = `Checked, nothing posted`.
      WHEN '002'.
        lv_text = `Posted and committed: document &1, company &2, year &3`.
      WHEN '003'.
        lv_text = `Duplicate: company &1, reference &2 already posted as doc &3, year &4`.
      WHEN '004'.
        lv_text = `Not posted; see the preceding messages`.
      WHEN '005'.
        lv_text = `Internal error: &1`.
      WHEN '006'.
        lv_text = `Not authorized: &1`.
      WHEN '007'.
        lv_text = `Invalid input: &1`.
      WHEN '008'.
        lv_text = `Commit reported an error; check the ledger for the document`.
    ENDCASE.
    REPLACE FIRST OCCURRENCE OF `&1` IN lv_text WITH iv_v1.
    REPLACE FIRST OCCURRENCE OF `&2` IN lv_text WITH iv_v2.
    REPLACE FIRST OCCURRENCE OF `&3` IN lv_text WITH iv_v3.
    REPLACE FIRST OCCURRENCE OF `&4` IN lv_text WITH iv_v4.
    rs_row-message = lv_text.
  ENDMETHOD.

  METHOD has_error.
    LOOP AT it_return TRANSPORTING NO FIELDS WHERE type CA 'EA'.
      rv_yes = abap_true.
      RETURN.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.

CLASS lcl_w_sap IMPLEMENTATION.
  METHOD authorized.
    DATA lv_bukrs TYPE c LENGTH 4.
    DATA lv_blart TYPE c LENGTH 2.
    DATA lv_koart TYPE c LENGTH 1.
    DATA lv_brgru TYPE c LENGTH 4.

    lv_bukrs = iv_bukrs.
    lv_blart = iv_blart.
    lv_koart = iv_koart.

    " Fail closed: any return code other than 0 (no authorization, object
    " or field unknown on this release) refuses.
    IF lv_koart IS INITIAL.
      AUTHORITY-CHECK OBJECT 'F_BKPF_BUK'
        ID 'BUKRS' FIELD lv_bukrs
        ID 'ACTVT' FIELD '01'.
      IF sy-subrc <> 0.
        RETURN.
      ENDIF.
      SELECT SINGLE brgru FROM (gc_w_t003) INTO lv_brgru WHERE blart = lv_blart.
      AUTHORITY-CHECK OBJECT 'F_BKPF_BLA'
        ID 'BRGRU' FIELD lv_brgru
        ID 'ACTVT' FIELD '01'.
      IF sy-subrc <> 0.
        RETURN.
      ENDIF.
    ELSE.
      AUTHORITY-CHECK OBJECT 'F_BKPF_KOA'
        ID 'KOART' FIELD lv_koart
        ID 'ACTVT' FIELD '01'.
      IF sy-subrc <> 0.
        RETURN.
      ENDIF.
    ENDIF.
    rv_ok = abap_true.
  ENDMETHOD.

  METHOD find_duplicate.
    DATA lv_bukrs TYPE c LENGTH 4.
    DATA lv_blart TYPE c LENGTH 2.
    DATA lv_xblnr TYPE c LENGTH 16.
    DATA lv_belnr TYPE c LENGTH 10.
    DATA lv_gjahr TYPE n LENGTH 4.

    lv_bukrs = iv_bukrs.
    lv_blart = iv_blart.
    lv_xblnr = iv_xblnr.

    " Posted (BSTAT blank), not reversed (STBLG blank), any fiscal year.
    SELECT SINGLE belnr gjahr FROM (gc_w_bkpf) INTO (lv_belnr, lv_gjahr)
      WHERE bukrs = lv_bukrs
        AND bstat = space
        AND blart = lv_blart
        AND xblnr = lv_xblnr
        AND stblg = space.
    IF sy-subrc = 0.
      rs_dup-found = abap_true.
      rs_dup-belnr = lv_belnr.
      rs_dup-gjahr = lv_gjahr.
    ENDIF.
  ENDMETHOD.

  METHOD check_doc.
    call_bapi( EXPORTING iv_fm = `BAPI_ACC_DOCUMENT_CHECK` is_doc = is_doc iv_post = abap_false
               CHANGING ct_return = ct_return ).
  ENDMETHOD.

  METHOD post_doc.
    call_bapi( EXPORTING iv_fm = `BAPI_ACC_DOCUMENT_POST` is_doc = is_doc iv_post = abap_true
               IMPORTING ev_obj_key = ev_obj_key
               CHANGING ct_return = ct_return ).
  ENDMETHOD.

  METHOD commit_doc.
    DATA ls_ret TYPE bapiret2.
    CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
      EXPORTING
        wait   = 'X'
      IMPORTING
        return = ls_ret.
    IF ls_ret IS NOT INITIAL.
      APPEND ls_ret TO ct_return.
    ENDIF.
  ENDMETHOD.

  METHOD rollback_doc.
    DATA ls_ret TYPE bapiret2.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'
      IMPORTING
        return = ls_ret
      EXCEPTIONS
        OTHERS = 1.
    rv_ok = xsdbool( sy-subrc = 0 AND ls_ret-type NA 'EA' ).
  ENDMETHOD.

  METHOD tax_conditions.
    DATA lv_bukrs TYPE c LENGTH 4.
    DATA lv_mwskz TYPE c LENGTH 2.
    DATA lv_waers TYPE c LENGTH 5.
    DATA lv_wrbtr TYPE p LENGTH 7 DECIMALS 2.
    DATA lr_t     TYPE REF TO data.
    DATA lt_ptab  TYPE abap_func_parmbind_tab.
    DATA ls_p     TYPE abap_func_parmbind.
    DATA lt_exc   TYPE abap_func_excpbind_tab.
    DATA ls_e     TYPE abap_func_excpbind.
    DATA ls_cond  TYPE ty_w_cond.
    FIELD-SYMBOLS <t> TYPE STANDARD TABLE.
    FIELD-SYMBOLS <r> TYPE any.
    FIELD-SYMBOLS <f> TYPE any.

    lv_bukrs = iv_bukrs.
    lv_mwskz = iv_mwskz.
    lv_waers = iv_waers.
    lv_wrbtr = iv_base.

    " The condition table is created by name, as call_bapi does for the
    " BAPI tables, so no tax structure is referenced statically.
    CREATE DATA lr_t TYPE STANDARD TABLE OF ('RTAX1U15').
    ASSIGN lr_t->* TO <t>.

    ls_p-name  = 'I_BUKRS'.
    ls_p-kind  = abap_func_exporting.
    GET REFERENCE OF lv_bukrs INTO ls_p-value.
    INSERT ls_p INTO TABLE lt_ptab.
    ls_p-name  = 'I_MWSKZ'.
    GET REFERENCE OF lv_mwskz INTO ls_p-value.
    INSERT ls_p INTO TABLE lt_ptab.
    ls_p-name  = 'I_WAERS'.
    GET REFERENCE OF lv_waers INTO ls_p-value.
    INSERT ls_p INTO TABLE lt_ptab.
    ls_p-name  = 'I_WRBTR'.
    GET REFERENCE OF lv_wrbtr INTO ls_p-value.
    INSERT ls_p INTO TABLE lt_ptab.
    CLEAR ls_p.
    ls_p-name  = 'T_MWDAT'.
    ls_p-kind  = abap_func_tables.
    ls_p-value = lr_t.
    INSERT ls_p INTO TABLE lt_ptab.

    ls_e-name  = 'OTHERS'.
    ls_e-value = 99.
    INSERT ls_e INTO TABLE lt_exc.

    CALL FUNCTION 'CALCULATE_TAX_FROM_NET_AMOUNT'
      PARAMETER-TABLE lt_ptab
      EXCEPTION-TABLE lt_exc.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    LOOP AT <t> ASSIGNING <r>.
      CLEAR ls_cond.
      ASSIGN COMPONENT 'KTOSL' OF STRUCTURE <r> TO <f>.
      IF sy-subrc <> 0.
        CLEAR rt_cond.
        RETURN.
      ENDIF.
      ls_cond-ktosl = <f>.
      ASSIGN COMPONENT 'KSCHL' OF STRUCTURE <r> TO <f>.
      IF sy-subrc <> 0.
        CLEAR rt_cond.
        RETURN.
      ENDIF.
      ls_cond-kschl = <f>.
      ASSIGN COMPONENT 'WMWST' OF STRUCTURE <r> TO <f>.
      IF sy-subrc <> 0.
        CLEAR rt_cond.
        RETURN.
      ENDIF.
      ls_cond-wmwst = <f>.
      APPEND ls_cond TO rt_cond.
    ENDLOOP.
  ENDMETHOD.

  METHOD company_currency.
    DATA lv_bukrs TYPE c LENGTH 4.
    lv_bukrs = iv_bukrs.
    SELECT SINGLE waers FROM (gc_w_t001) INTO rv_waers WHERE bukrs = lv_bukrs.
  ENDMETHOD.

  METHOD currency_decimals.
    DATA lv_waers TYPE c LENGTH 5.
    DATA lv_dec   TYPE int1.
    lv_waers = iv_waers.
    SELECT SINGLE currdec FROM (gc_w_tcurx) INTO lv_dec WHERE currkey = lv_waers.
    IF sy-subrc = 0.
      rv_dec = lv_dec.
    ELSE.
      rv_dec = 2.
    ENDIF.
  ENDMETHOD.

  METHOD audit_log.
    DATA ls_log    TYPE bal_s_log.
    DATA lv_handle TYPE balloghndl.
    DATA lt_handle TYPE bal_t_logh.
    DATA lv_text   TYPE c LENGTH 200.

    IF iv_safe = abap_false.
      RETURN.
    ENDIF.

    ls_log-object    = gc_w_logobj.
    ls_log-subobject = gc_w_logsub.
    ls_log-extnumber = iv_xblnr.
    ls_log-aluser    = iv_user.
    ls_log-alprog    = 'Z_PLAIDCL_W_POST'.

    CALL FUNCTION 'BAL_LOG_CREATE'
      EXPORTING
        i_s_log      = ls_log
      IMPORTING
        e_log_handle = lv_handle
      EXCEPTIONS
        OTHERS       = 1.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    lv_text = |user { iv_user } Z_PLAIDCL_W_POST company { iv_bukrs } reference { iv_xblnr } mode { iv_mode } outcome { iv_outcome } document { iv_docno }|.
    CALL FUNCTION 'BAL_LOG_MSG_ADD_FREE_TEXT'
      EXPORTING
        i_log_handle = lv_handle
        i_msgty      = 'I'
        i_text       = lv_text
      EXCEPTIONS
        OTHERS       = 1.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    APPEND lv_handle TO lt_handle.
    CALL FUNCTION 'BAL_DB_SAVE'
      EXPORTING
        i_t_log_handle = lt_handle
      EXCEPTIONS
        OTHERS         = 1.
    IF sy-subrc = 0.
      " The document is already committed or rolled back; this commits only the log.
      COMMIT WORK.
    ENDIF.
  ENDMETHOD.

  METHOD struct_for.
    " BAPI table parameter -> its line structure. Created by name so no FI
    " structure is referenced statically.
    CASE iv_table.
      WHEN 'ACCOUNTGL'.
        rv_struct = `BAPIACGL09`.
      WHEN 'ACCOUNTRECEIVABLE'.
        rv_struct = `BAPIACAR09`.
      WHEN 'ACCOUNTPAYABLE'.
        rv_struct = `BAPIACAP09`.
      WHEN 'ACCOUNTTAX'.
        rv_struct = `BAPIACTX09`.
      WHEN 'CURRENCYAMOUNT'.
        rv_struct = `BAPIACCR09`.
      WHEN 'ACCOUNTWT'.
        rv_struct = `BAPIACWT09`.
    ENDCASE.
  ENDMETHOD.

  METHOD fill.
    DATA ls_nv TYPE ty_w_nv.
    DATA lx    TYPE REF TO cx_root.
    FIELD-SYMBOLS <f> TYPE any.

    LOOP AT it_nv INTO ls_nv.
      ASSIGN COMPONENT ls_nv-name OF STRUCTURE cs_row TO <f>.
      IF sy-subrc <> 0.
        ev_error = |{ iv_struct } has no field { ls_nv-name }|.
        RETURN.
      ENDIF.
      TRY.
          <f> = ls_nv-value.
        CATCH cx_root INTO lx.
          ev_error = |{ iv_struct }-{ ls_nv-name }: { lx->get_text( ) }|.
          RETURN.
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD call_bapi.
    DATA lt_ptab   TYPE abap_func_parmbind_tab.
    DATA ls_p      TYPE abap_func_parmbind.
    DATA lt_exc    TYPE abap_func_excpbind_tab.
    DATA ls_e      TYPE abap_func_excpbind.
    DATA lr_h      TYPE REF TO data.
    DATA lr_t      TYPE REF TO data.
    DATA lr_k      TYPE REF TO data.
    DATA lt_ret    TYPE bapiret2_t.
    DATA ls_btab   TYPE ty_w_btab.
    DATA ls_row    TYPE ty_w_row.
    DATA lv_struct TYPE string.
    DATA lv_error  TYPE string.
    FIELD-SYMBOLS <h> TYPE any.
    FIELD-SYMBOLS <t> TYPE STANDARD TABLE.
    FIELD-SYMBOLS <r> TYPE any.
    FIELD-SYMBOLS <k> TYPE ty_w_objkey.

    CLEAR ev_obj_key.

    CREATE DATA lr_h TYPE ('BAPIACHE09').
    ASSIGN lr_h->* TO <h>.
    fill( EXPORTING it_nv = is_doc-header iv_struct = `BAPIACHE09`
          IMPORTING ev_error = lv_error
          CHANGING cs_row = <h> ).
    IF lv_error IS NOT INITIAL.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = lv_error ) TO ct_return.
      RETURN.
    ENDIF.
    ls_p-name  = 'DOCUMENTHEADER'.
    ls_p-kind  = abap_func_exporting.
    ls_p-value = lr_h.
    INSERT ls_p INTO TABLE lt_ptab.

    LOOP AT is_doc-tables INTO ls_btab.
      lv_struct = struct_for( ls_btab-name ).
      IF lv_struct IS INITIAL.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |unknown BAPI table { ls_btab-name }| ) TO ct_return.
        RETURN.
      ENDIF.
      CREATE DATA lr_t TYPE STANDARD TABLE OF (lv_struct).
      ASSIGN lr_t->* TO <t>.
      LOOP AT ls_btab-rows INTO ls_row.
        APPEND INITIAL LINE TO <t> ASSIGNING <r>.
        fill( EXPORTING it_nv = ls_row-fields iv_struct = lv_struct
              IMPORTING ev_error = lv_error
              CHANGING cs_row = <r> ).
        IF lv_error IS NOT INITIAL.
          APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = lv_error ) TO ct_return.
          RETURN.
        ENDIF.
      ENDLOOP.
      CLEAR ls_p.
      ls_p-name  = ls_btab-name.
      ls_p-kind  = abap_func_tables.
      ls_p-value = lr_t.
      INSERT ls_p INTO TABLE lt_ptab.
    ENDLOOP.

    CLEAR ls_p.
    ls_p-name = 'RETURN'.
    ls_p-kind = abap_func_tables.
    GET REFERENCE OF lt_ret INTO ls_p-value.
    INSERT ls_p INTO TABLE lt_ptab.

    IF iv_post = abap_true.
      CREATE DATA lr_k TYPE ty_w_objkey.
      CLEAR ls_p.
      ls_p-name  = 'OBJ_KEY'.
      ls_p-kind  = abap_func_importing.
      ls_p-value = lr_k.
      INSERT ls_p INTO TABLE lt_ptab.
    ENDIF.

    ls_e-name  = 'OTHERS'.
    ls_e-value = 99.
    INSERT ls_e INTO TABLE lt_exc.

    CALL FUNCTION iv_fm
      PARAMETER-TABLE lt_ptab
      EXCEPTION-TABLE lt_exc.
    IF sy-subrc <> 0.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                             iv_v1 = |{ iv_fm } raised an exception| ) TO ct_return.
    ENDIF.
    APPEND LINES OF lt_ret TO ct_return.

    IF iv_post = abap_true AND lr_k IS BOUND.
      ASSIGN lr_k->* TO <k>.
      ev_obj_key = <k>.
    ENDIF.
  ENDMETHOD.
ENDCLASS.

CLASS lcl_w_poster IMPLEMENTATION.
  METHOD constructor.
    mo_sap = io_sap.
  ENDMETHOD.

  METHOD run.
    DATA lt_out    TYPE bapiret2_t.
    DATA ls_doc    TYPE ty_w_doc.
    DATA ls_dup    TYPE ty_w_dup.
    DATA lv_post   TYPE abap_bool.
    DATA lv_stop   TYPE abap_bool.
    DATA lv_status TYPE abap_bool.
    DATA lv_key    TYPE ty_w_objkey.
    DATA lx        TYPE REF TO cx_root.
    DATA lo_type   TYPE REF TO cl_abap_typedescr.
    DATA lv_class  TYPE string.
    DATA lv_last   TYPE i.
    DATA ls_last   TYPE bapiret2.
    DATA lv_mode   TYPE string.
    DATA lv_outcome TYPE string.
    DATA lv_safe   TYPE abap_bool VALUE abap_true.
    DATA lv_before TYPE i.
    DATA lv_from   TYPE i.
    DATA lv_bad_commit TYPE abap_bool.

    CLEAR: ev_docno, ev_ccode, ev_year.

    " Post only for the marker 'X' with the test flag not 'X'. Any other
    " value of either is read as not set, so a lost or garbled flag checks.
    IF iv_post = 'X' AND iv_testmode <> 'X'.
      lv_post = abap_true.
    ENDIF.

    TRY.
        validate( EXPORTING is_header = is_header it_items = it_items
                  CHANGING ct_out = lt_out ).
        IF lcl_w_msg=>has_error( lt_out ) = abap_true.
          lv_stop = abap_true.
        ENDIF.

        IF lv_stop = abap_false.
          authorize( EXPORTING is_header = is_header it_items = it_items
                     CHANGING ct_out = lt_out ).
          IF lcl_w_msg=>has_error( lt_out ) = abap_true.
            lv_stop = abap_true.
          ENDIF.
        ENDIF.

        IF lv_stop = abap_false.
          ls_dup = mo_sap->find_duplicate( iv_bukrs = is_header-comp_code
                                           iv_blart = is_header-doc_type
                                           iv_xblnr = is_header-ref_doc_no ).
          IF ls_dup-found = abap_true.
            APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '003'
                                   iv_v1 = is_header-comp_code iv_v2 = is_header-ref_doc_no
                                   iv_v3 = ls_dup-belnr iv_v4 = ls_dup-gjahr
                                   iv_parameter = 'IWA_HEADER' iv_field = 'REF_DOC_NO' ) TO lt_out.
            " A post stops here and the refusal is its status row. A check
            " goes on, so one answer holds every verdict.
            IF lv_post = abap_true.
              lv_stop   = abap_true.
              lv_status = abap_true.
            ENDIF.
          ENDIF.
        ENDIF.

        IF lv_stop = abap_false.
          lv_before = lines( lt_out ).
          build_doc( EXPORTING iv_user = iv_user is_header = is_header it_items = it_items
                               it_tax = it_tax it_wht = it_wht
                     IMPORTING es_doc = ls_doc
                     CHANGING ct_out = lt_out ).
          IF lines( lt_out ) = lv_before.
            mo_sap->check_doc( EXPORTING is_doc = ls_doc CHANGING ct_return = lt_out ).
            IF lv_post = abap_true AND lcl_w_msg=>has_error( lt_out ) = abap_false.
              mo_sap->post_doc( EXPORTING is_doc = ls_doc
                                IMPORTING ev_obj_key = lv_key
                                CHANGING ct_return = lt_out ).
              IF lcl_w_msg=>has_error( lt_out ) = abap_false.
                IF key_ok( iv_key = lv_key is_header = is_header ) = abap_false.
                  APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '005'
                                         iv_v1 = 'OBJ_KEY' ) TO lt_out.
                  lv_status = abap_true.
                ELSE.
                  lv_before = lines( lt_out ).
                  mo_sap->commit_doc( CHANGING ct_return = lt_out ).
                  lv_from = lv_before + 1.
                  LOOP AT lt_out TRANSPORTING NO FIELDS FROM lv_from WHERE type CA 'EA'.
                    lv_bad_commit = abap_true.
                    EXIT.
                  ENDLOOP.
                  IF lv_bad_commit = abap_true.
                    APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '008' ) TO lt_out.
                    lv_status = abap_true.
                  ENDIF.
                ENDIF.
              ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.

        IF lv_status = abap_false.
          IF lcl_w_msg=>has_error( lt_out ) = abap_true.
            APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '004' ) TO lt_out.
          ELSEIF lv_post = abap_true.
            APPEND lcl_w_msg=>row( iv_type = 'S' iv_number = '002'
                                   iv_v1 = lv_key(10) iv_v2 = lv_key+10(4) iv_v3 = lv_key+14(4) ) TO lt_out.
            ev_docno = lv_key(10).
            ev_ccode = lv_key+10(4).
            ev_year  = lv_key+14(4).
          ELSE.
            APPEND lcl_w_msg=>row( iv_type = 'S' iv_number = '001' ) TO lt_out.
          ENDIF.
        ENDIF.

        IF lcl_w_msg=>has_error( lt_out ) = abap_true.
          lv_safe = roll_back( ).
        ENDIF.
      CATCH cx_root INTO lx.
        CLEAR: ev_docno, ev_ccode, ev_year.
        CALL METHOD cl_abap_typedescr=>describe_by_object_ref
          EXPORTING
            p_object_ref = lx
          RECEIVING
            p_descr_ref  = lo_type
          EXCEPTIONS
            OTHERS       = 1.
        IF sy-subrc = 0.
          lv_class = lo_type->get_relative_name( ).
        ENDIF.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '005' iv_v1 = lv_class ) TO lt_out.
        lv_safe = roll_back( ).
    ENDTRY.

    IF lv_safe = abap_false.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '005'
                             iv_v1 = 'rollback did not complete' ) TO lt_out.
    ENDIF.

    APPEND LINES OF lt_out TO ct_return.

    " Audit entry after the commit/rollback decision. The outcome is the
    " last row (status row): type + message number, e.g. S002, E003, E004.
    lv_last = lines( lt_out ).
    READ TABLE lt_out INDEX lv_last INTO ls_last.
    IF lv_post = abap_true.
      lv_mode = `POST`.
    ELSE.
      lv_mode = `CHECK`.
    ENDIF.
    lv_outcome = |{ ls_last-type }{ ls_last-number }|.
    TRY.
        mo_sap->audit_log( iv_safe    = lv_safe
                           iv_user    = iv_user
                           iv_bukrs   = is_header-comp_code
                           iv_xblnr   = is_header-ref_doc_no
                           iv_mode    = lv_mode
                           iv_outcome = lv_outcome
                           iv_docno   = ev_docno ).
      CATCH cx_root.
        CLEAR lv_class.
    ENDTRY.
  ENDMETHOD.

  METHOD roll_back.
    TRY.
        rv_ok = mo_sap->rollback_doc( ).
      CATCH cx_root.
        rv_ok = abap_false.
    ENDTRY.
  ENDMETHOD.

  METHOD validate.
    DATA ls_item TYPE zplaidcl_w_item_s.
    DATA lv_idx  TYPE i.

    IF is_header-comp_code IS INITIAL.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = 'COMP_CODE is required'
                             iv_parameter = 'IWA_HEADER' iv_field = 'COMP_CODE' ) TO ct_out.
    ENDIF.
    IF is_header-ref_doc_no IS INITIAL.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = 'REF_DOC_NO is required'
                             iv_parameter = 'IWA_HEADER' iv_field = 'REF_DOC_NO' ) TO ct_out.
    ENDIF.
    IF is_header-doc_type IS INITIAL.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = 'DOC_TYPE is required'
                             iv_parameter = 'IWA_HEADER' iv_field = 'DOC_TYPE' ) TO ct_out.
    ENDIF.
    IF it_items IS INITIAL.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = 'TB_ITEMS is empty'
                             iv_parameter = 'TB_ITEMS' ) TO ct_out.
    ENDIF.

    LOOP AT it_items INTO ls_item.
      lv_idx = sy-tabix.
      IF ls_item-customer IS NOT INITIAL AND ls_item-vendor_no IS NOT INITIAL.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |line { lv_idx } has both CUSTOMER and VENDOR_NO|
                               iv_parameter = 'TB_ITEMS' ) TO ct_out.
      ELSEIF ls_item-customer IS INITIAL AND ls_item-vendor_no IS INITIAL
         AND ls_item-gl_account IS INITIAL.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |line { lv_idx } has no account|
                               iv_parameter = 'TB_ITEMS' ) TO ct_out.
      ELSEIF ( ls_item-customer IS NOT INITIAL OR ls_item-vendor_no IS NOT INITIAL )
         AND ( ls_item-costcenter IS NOT INITIAL OR ls_item-wbs_element IS NOT INITIAL ).
        " Never drop a value silently: a cost object has no target on a
        " customer or vendor line.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |line { lv_idx } is a customer or vendor line with a cost object|
                               iv_parameter = 'TB_ITEMS' ) TO ct_out.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD authorize.
    DATA ls_item TYPE zplaidcl_w_item_s.
    DATA lv_d    TYPE abap_bool.
    DATA lv_k    TYPE abap_bool.
    DATA lv_s    TYPE abap_bool.

    IF mo_sap->authorized( iv_bukrs = is_header-comp_code iv_blart = is_header-doc_type
                           iv_koart = '' ) = abap_false.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '006'
                             iv_v1 = |company code { is_header-comp_code } document type { is_header-doc_type }|
                             iv_parameter = 'IWA_HEADER' ) TO ct_out.
      RETURN.
    ENDIF.

    LOOP AT it_items INTO ls_item.
      IF ls_item-customer IS NOT INITIAL.
        lv_d = abap_true.
      ELSEIF ls_item-vendor_no IS NOT INITIAL.
        lv_k = abap_true.
      ELSE.
        lv_s = abap_true.
      ENDIF.
    ENDLOOP.

    IF lv_d = abap_true
       AND mo_sap->authorized( iv_bukrs = is_header-comp_code iv_blart = is_header-doc_type
                               iv_koart = 'D' ) = abap_false.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '006' iv_v1 = 'account type D (customer)'
                             iv_parameter = 'TB_ITEMS' ) TO ct_out.
    ENDIF.
    IF lv_k = abap_true
       AND mo_sap->authorized( iv_bukrs = is_header-comp_code iv_blart = is_header-doc_type
                               iv_koart = 'K' ) = abap_false.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '006' iv_v1 = 'account type K (vendor)'
                             iv_parameter = 'TB_ITEMS' ) TO ct_out.
    ENDIF.
    IF lv_s = abap_true
       AND mo_sap->authorized( iv_bukrs = is_header-comp_code iv_blart = is_header-doc_type
                               iv_koart = 'S' ) = abap_false.
      APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '006' iv_v1 = 'account type S (G/L)'
                             iv_parameter = 'TB_ITEMS' ) TO ct_out.
    ENDIF.
  ENDMETHOD.

  METHOD key_ok.
    " OBJ_KEY = BELNR(10) + BUKRS(4) + GJAHR(4). Anything else, including
    " the '$' SAP returns when nothing was posted, is not a document.
    IF iv_key(10) CN '0123456789' OR iv_key(10) CO '0'.
      RETURN.
    ENDIF.
    IF iv_key+10(4) <> is_header-comp_code.
      RETURN.
    ENDIF.
    IF iv_key+14(4) CN '0123456789'.
      RETURN.
    ENDIF.
    IF is_header-fisc_year IS INITIAL.
      IF iv_key+14(4) = '0000'.
        RETURN.
      ENDIF.
    ELSEIF iv_key+14(4) <> is_header-fisc_year.
      RETURN.
    ENDIF.
    IF iv_key+18 IS NOT INITIAL.
      RETURN.
    ENDIF.
    rv_ok = abap_true.
  ENDMETHOD.

  METHOD spread.
    DATA ls_cond TYPE ty_w_cond.
    DATA lv_sum  TYPE p LENGTH 15 DECIMALS 2.
    DATA lv_rest TYPE zplaidcl_w_item_s-amt_doccur.
    DATA lv_part TYPE zplaidcl_w_item_s-amt_doccur.
    DATA lv_last TYPE i.
    DATA lv_idx  TYPE i.

    IF lines( it_cond ) = 1.
      APPEND iv_total TO rt_amt.
      RETURN.
    ENDIF.

    LOOP AT it_cond INTO ls_cond.
      lv_sum = lv_sum + ls_cond-wmwst.
    ENDLOOP.

    lv_last = lines( it_cond ).
    lv_rest = iv_total.
    LOOP AT it_cond INTO ls_cond.
      lv_idx = sy-tabix.
      IF lv_sum = 0.
        lv_part = sign( ls_cond-wmwst ) * abs( iv_total ).
      ELSEIF lv_idx = lv_last.
        lv_part = lv_rest.
      ELSE.
        lv_part = round( val = iv_total * ls_cond-wmwst / lv_sum dec = iv_dec ).
        lv_rest = lv_rest - lv_part.
      ENDIF.
      APPEND lv_part TO rt_amt.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_nv.
    DATA ls_nv TYPE ty_w_nv.
    IF iv_value IS INITIAL.
      RETURN.
    ENDIF.
    ls_nv-name  = iv_name.
    ls_nv-value = iv_value.
    APPEND ls_nv TO ct_nv.
  ENDMETHOD.

  METHOD add_amt.
    " Signed decimal, debit positive, exactly as the platform sent it.
    " The package never negates or rescales.
    DATA ls_nv TYPE ty_w_nv.
    ls_nv-name  = iv_name.
    ls_nv-value = |{ iv_value SIGN = LEFT }|.
    APPEND ls_nv TO ct_nv.
  ENDMETHOD.

  METHOD add_row.
    DATA ls_row TYPE ty_w_row.
    FIELD-SYMBOLS <b> TYPE ty_w_btab.

    ls_row-fields = it_nv.
    READ TABLE cs_doc-tables ASSIGNING <b> WITH KEY name = iv_table.
    IF sy-subrc <> 0.
      APPEND INITIAL LINE TO cs_doc-tables ASSIGNING <b>.
      <b>-name = iv_table.
    ENDIF.
    APPEND ls_row TO <b>-rows.
  ENDMETHOD.

  METHOD doc_amount.
    ev_doc = iv_doc.
    IF iv_loc = 0.
      RETURN.
    ENDIF.
    ev_company = mo_sap->company_currency( iv_bukrs ).
    IF ev_company IS INITIAL.
      ev_error = |{ iv_what }: company currency of { iv_bukrs } not found|.
      RETURN.
    ENDIF.
    IF iv_doc = 0.
      IF ev_company <> iv_currency.
        ev_error = |{ iv_what }: only a local-currency amount is given, the line is in { iv_currency } and the company currency is { ev_company }; send the document-currency amount|.
        RETURN.
      ENDIF.
      ev_doc = iv_loc.
    ENDIF.
  ENDMETHOD.

  METHOD build_doc.
    TYPES: BEGIN OF ty_line,
             lineno   TYPE n LENGTH 10,
             currency TYPE c LENGTH 5,
             amount   TYPE zplaidcl_w_item_s-amt_doccur,
           END OF ty_line.
    DATA lt_line TYPE STANDARD TABLE OF ty_line WITH DEFAULT KEY.
    DATA ls_line TYPE ty_line.
    DATA ls_item TYPE zplaidcl_w_item_s.
    DATA ls_tax  TYPE zplaidcl_w_tax_s.
    DATA ls_wht  TYPE zplaidcl_w_wht_s.
    DATA lt_nv   TYPE ty_w_nvs.
    DATA lv_no   TYPE n LENGTH 10.
    DATA lv_max  TYPE n LENGTH 10.
    DATA lv_apno TYPE n LENGTH 10.
    DATA lv_idx  TYPE i.
    DATA lv_doc  TYPE zplaidcl_w_item_s-amt_doccur.
    DATA lv_ccy  TYPE char5.
    DATA lv_err  TYPE string.
    DATA lt_cond TYPE ty_w_conds.
    DATA ls_cond TYPE ty_w_cond.
    DATA lt_doc  TYPE ty_w_amts.
    DATA lt_loc  TYPE ty_w_amts.
    DATA lv_sum  TYPE p LENGTH 15 DECIMALS 2.
    DATA lv_tno  TYPE n LENGTH 10.
    DATA lv_c    TYPE i.
    DATA lv_nz   TYPE i.
    DATA lv_amt  TYPE zplaidcl_w_item_s-amt_doccur.

    CLEAR es_doc.

    " DOCUMENTHEADER. BUS_ACT is left to the BAPI's default.
    add_nv( EXPORTING iv_name = 'COMP_CODE'  iv_value = is_header-comp_code  CHANGING ct_nv = es_doc-header ).
    add_nv( EXPORTING iv_name = 'DOC_DATE'   iv_value = is_header-doc_date   CHANGING ct_nv = es_doc-header ).
    add_nv( EXPORTING iv_name = 'PSTNG_DATE' iv_value = is_header-pstng_date CHANGING ct_nv = es_doc-header ).
    add_nv( EXPORTING iv_name = 'FISC_YEAR'  iv_value = is_header-fisc_year  CHANGING ct_nv = es_doc-header ).
    add_nv( EXPORTING iv_name = 'FIS_PERIOD' iv_value = is_header-fis_period CHANGING ct_nv = es_doc-header ).
    add_nv( EXPORTING iv_name = 'DOC_TYPE'   iv_value = is_header-doc_type   CHANGING ct_nv = es_doc-header ).
    add_nv( EXPORTING iv_name = 'REF_DOC_NO' iv_value = is_header-ref_doc_no CHANGING ct_nv = es_doc-header ).
    add_nv( EXPORTING iv_name = 'USERNAME'   iv_value = iv_user              CHANGING ct_nv = es_doc-header ).

    " Lines. A line number the platform did not send is its position.
    LOOP AT it_items INTO ls_item.
      lv_idx = sy-tabix.
      lv_no  = ls_item-itemno_acc.
      IF lv_no = 0.
        lv_no = lv_idx.
      ENDIF.
      IF lv_no > lv_max.
        lv_max = lv_no.
      ENDIF.
      ls_line-lineno   = lv_no.
      ls_line-currency = ls_item-currency.
      ls_line-amount   = ls_item-amt_doccur.
      APPEND ls_line TO lt_line.

      CLEAR lt_nv.
      add_nv( EXPORTING iv_name = 'ITEMNO_ACC' iv_value = lv_no CHANGING ct_nv = lt_nv ).
      IF ls_item-customer IS NOT INITIAL.
        add_nv( EXPORTING iv_name = 'CUSTOMER'   iv_value = ls_item-customer    CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'ITEM_TEXT'  iv_value = ls_item-item_text   CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'PMNTTRMS'   iv_value = is_header-pmnttrms  CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'TAX_CODE'   iv_value = ls_item-tax_code    CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'PROFIT_CTR' iv_value = ls_item-profit_ctr  CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'TRADE_ID'   iv_value = ls_item-trade_id    CHANGING ct_nv = lt_nv ).
        add_row( EXPORTING iv_table = 'ACCOUNTRECEIVABLE' it_nv = lt_nv CHANGING cs_doc = es_doc ).
      ELSEIF ls_item-vendor_no IS NOT INITIAL.
        IF lv_apno = 0.
          lv_apno = lv_no.
        ENDIF.
        add_nv( EXPORTING iv_name = 'VENDOR_NO'  iv_value = ls_item-vendor_no   CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'ITEM_TEXT'  iv_value = ls_item-item_text   CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'PMNTTRMS'   iv_value = is_header-pmnttrms  CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'TAX_CODE'   iv_value = ls_item-tax_code    CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'PROFIT_CTR' iv_value = ls_item-profit_ctr  CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'TRADE_ID'   iv_value = ls_item-trade_id    CHANGING ct_nv = lt_nv ).
        add_row( EXPORTING iv_table = 'ACCOUNTPAYABLE' it_nv = lt_nv CHANGING cs_doc = es_doc ).
      ELSE.
        add_nv( EXPORTING iv_name = 'GL_ACCOUNT'  iv_value = ls_item-gl_account   CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'ITEM_TEXT'   iv_value = ls_item-item_text    CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'COSTCENTER'  iv_value = ls_item-costcenter   CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'PROFIT_CTR'  iv_value = ls_item-profit_ctr   CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'WBS_ELEMENT' iv_value = ls_item-wbs_element  CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'TRADE_ID'    iv_value = ls_item-trade_id     CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'TAX_CODE'    iv_value = ls_item-tax_code     CHANGING ct_nv = lt_nv ).
        add_row( EXPORTING iv_table = 'ACCOUNTGL' it_nv = lt_nv CHANGING cs_doc = es_doc ).
      ENDIF.

      CLEAR lt_nv.
      add_nv( EXPORTING iv_name = 'ITEMNO_ACC' iv_value = lv_no            CHANGING ct_nv = lt_nv ).
      add_nv( EXPORTING iv_name = 'CURR_TYPE'  iv_value = '00'             CHANGING ct_nv = lt_nv ).
      add_nv( EXPORTING iv_name = 'CURRENCY'   iv_value = ls_item-currency CHANGING ct_nv = lt_nv ).
      add_amt( EXPORTING iv_name = 'AMT_DOCCUR' iv_value = ls_item-amt_doccur CHANGING ct_nv = lt_nv ).
      add_row( EXPORTING iv_table = 'CURRENCYAMOUNT' it_nv = lt_nv CHANGING cs_doc = es_doc ).
    ENDLOOP.

    " Tax lines: one row per tax-code condition line, each a new line after
    " the last with its own currency row. The tax account is the BAPI's
    " determination from the tax code and condition; the platform sends
    " neither. A code with one condition keeps the amount as sent; a
    " reverse-charge code (two conditions that net to zero) takes the sent
    " amount as its magnitude on both conditions.
    lv_tno = lv_max.
    LOOP AT it_tax INTO ls_tax.
      CLEAR ls_line.
      READ TABLE lt_line INTO ls_line WITH KEY lineno = ls_tax-itemno_acc.
      IF sy-subrc <> 0.
        READ TABLE lt_line INTO ls_line INDEX 1.
      ENDIF.

      doc_amount( EXPORTING iv_what = |tax row for line { ls_tax-itemno_acc }|
                            iv_doc = ls_tax-tax_amt iv_loc = ls_tax-tax_amt_loc
                            iv_currency = ls_line-currency iv_bukrs = is_header-comp_code
                  IMPORTING ev_doc = lv_doc ev_company = lv_ccy ev_error = lv_err ).
      IF lv_err IS NOT INITIAL.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = lv_err
                               iv_parameter = 'TB_TAXNETAMT' ) TO ct_out.
        CONTINUE.
      ENDIF.

      lt_cond = mo_sap->tax_conditions( iv_bukrs = is_header-comp_code
                                        iv_mwskz = ls_tax-tax_code
                                        iv_waers = ls_line-currency
                                        iv_base  = abs( ls_line-amount ) ).
      IF lt_cond IS INITIAL.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |tax code { ls_tax-tax_code } has no tax conditions for company { is_header-comp_code }|
                               iv_parameter = 'TB_TAXNETAMT' ) TO ct_out.
        CONTINUE.
      ENDIF.

      CLEAR: lv_sum, lv_nz.
      LOOP AT lt_cond INTO ls_cond.
        lv_sum = lv_sum + ls_cond-wmwst.
        IF ls_cond-wmwst <> 0.
          lv_nz = lv_nz + 1.
        ENDIF.
      ENDLOOP.
      IF lines( lt_cond ) > 1 AND lv_sum = 0 AND lv_doc = 0.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |reverse-charge tax code { ls_tax-tax_code } needs the tax amount as a magnitude, not zero|
                               iv_parameter = 'TB_TAXNETAMT' ) TO ct_out.
        CONTINUE.
      ENDIF.

      IF lines( lt_cond ) > 1 AND lv_nz = 0 AND lv_doc <> 0.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |tax code { ls_tax-tax_code } computes no tax on any condition (0% rate or zero base), so the amount cannot be split|
                               iv_parameter = 'TB_TAXNETAMT' ) TO ct_out.
        CONTINUE.
      ENDIF.

      lt_doc = spread( it_cond = lt_cond iv_total = lv_doc
                       iv_dec  = mo_sap->currency_decimals( ls_line-currency ) ).
      " Given in both currencies: the local amount goes in as its own row.
      IF ls_tax-tax_amt <> 0 AND ls_tax-tax_amt_loc <> 0.
        lt_loc = spread( it_cond = lt_cond iv_total = ls_tax-tax_amt_loc
                         iv_dec  = mo_sap->currency_decimals( lv_ccy ) ).
      ELSE.
        CLEAR lt_loc.
      ENDIF.

      LOOP AT lt_cond INTO ls_cond.
        lv_c   = sy-tabix.
        lv_tno = lv_tno + 1.

        CLEAR lt_nv.
        add_nv( EXPORTING iv_name = 'ITEMNO_ACC' iv_value = lv_tno           CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'TAX_CODE'   iv_value = ls_tax-tax_code  CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'ACCT_KEY'   iv_value = ls_cond-ktosl    CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'COND_KEY'   iv_value = ls_cond-kschl    CHANGING ct_nv = lt_nv ).
        add_row( EXPORTING iv_table = 'ACCOUNTTAX' it_nv = lt_nv CHANGING cs_doc = es_doc ).

        READ TABLE lt_doc INTO lv_amt INDEX lv_c.
        CLEAR lt_nv.
        add_nv( EXPORTING iv_name = 'ITEMNO_ACC' iv_value = lv_tno           CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'CURR_TYPE'  iv_value = '00'             CHANGING ct_nv = lt_nv ).
        add_nv( EXPORTING iv_name = 'CURRENCY'   iv_value = ls_line-currency CHANGING ct_nv = lt_nv ).
        add_amt( EXPORTING iv_name = 'AMT_DOCCUR' iv_value = lv_amt          CHANGING ct_nv = lt_nv ).
        add_amt( EXPORTING iv_name = 'AMT_BASE'   iv_value = ls_line-amount  CHANGING ct_nv = lt_nv ).
        add_row( EXPORTING iv_table = 'CURRENCYAMOUNT' it_nv = lt_nv CHANGING cs_doc = es_doc ).

        IF lt_loc IS NOT INITIAL.
          READ TABLE lt_loc INTO lv_amt INDEX lv_c.
          CLEAR lt_nv.
          add_nv( EXPORTING iv_name = 'ITEMNO_ACC' iv_value = lv_tno  CHANGING ct_nv = lt_nv ).
          add_nv( EXPORTING iv_name = 'CURR_TYPE'  iv_value = '10'    CHANGING ct_nv = lt_nv ).
          add_nv( EXPORTING iv_name = 'CURRENCY'   iv_value = lv_ccy  CHANGING ct_nv = lt_nv ).
          add_amt( EXPORTING iv_name = 'AMT_DOCCUR' iv_value = lv_amt CHANGING ct_nv = lt_nv ).
          add_row( EXPORTING iv_table = 'CURRENCYAMOUNT' it_nv = lt_nv CHANGING cs_doc = es_doc ).
        ENDIF.
      ENDLOOP.
    ENDLOOP.

    " Withholding lines hang on the vendor line they name, else the first
    " vendor line. The standard function takes the type, the code and the
    " amount in document currency.
    LOOP AT it_wht INTO ls_wht.
      lv_no = ls_wht-itemno_acc.
      IF lv_no = 0.
        lv_no = lv_apno.
      ENDIF.
      IF ls_wht-wt_amt <> 0 AND ls_wht-wt_amt_loc <> 0.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007'
                               iv_v1 = |withholding row for line { lv_no } has WT_AMT and WT_AMT_LOC; the standard function takes the document-currency amount only|
                               iv_parameter = 'TB_WTAX' ) TO ct_out.
        CONTINUE.
      ENDIF.
      CLEAR ls_line.
      READ TABLE lt_line INTO ls_line WITH KEY lineno = lv_no.
      doc_amount( EXPORTING iv_what = |withholding row for line { lv_no }|
                            iv_doc = ls_wht-wt_amt iv_loc = ls_wht-wt_amt_loc
                            iv_currency = ls_line-currency iv_bukrs = is_header-comp_code
                  IMPORTING ev_doc = lv_doc ev_error = lv_err ).
      IF lv_err IS NOT INITIAL.
        APPEND lcl_w_msg=>row( iv_type = 'E' iv_number = '007' iv_v1 = lv_err
                               iv_parameter = 'TB_WTAX' ) TO ct_out.
        CONTINUE.
      ENDIF.
      CLEAR lt_nv.
      add_nv( EXPORTING iv_name = 'ITEMNO_ACC' iv_value = lv_no           CHANGING ct_nv = lt_nv ).
      add_nv( EXPORTING iv_name = 'WT_TYPE'    iv_value = ls_wht-wt_type  CHANGING ct_nv = lt_nv ).
      add_nv( EXPORTING iv_name = 'WT_CODE'    iv_value = ls_wht-wt_code  CHANGING ct_nv = lt_nv ).
      add_amt( EXPORTING iv_name = 'MAN_AMT_TC' iv_value = lv_doc         CHANGING ct_nv = lt_nv ).
      add_row( EXPORTING iv_table = 'ACCOUNTWT' it_nv = lt_nv CHANGING cs_doc = es_doc ).
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
