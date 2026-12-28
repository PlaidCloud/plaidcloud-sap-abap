*&---------------------------------------------------------------------*
*& ABAP Unit tests for the Z_PLAIDCL_W posting logic. DEV ONLY: this file
*& is not part of src/ and never ships. dev/make-test-tree.sh copies src/
*& to a scratch tree and adds this file as include LZ_PLAIDCL_WT99; pull
*& that tree into a dev package and run the tests (SE80 > Run as unit test).
*&
*& The four posting BAPIs, the authority checks and the BKPF duplicate read
*& sit behind lcl_w_sap; ltd_sap replaces them with a recording double, so
*& these tests need no finance and no database.
*&---------------------------------------------------------------------*

CLASS ltd_sap DEFINITION INHERITING FROM lcl_w_sap.
  PUBLIC SECTION.
    DATA mt_calls      TYPE string_table.
    DATA mt_koart      TYPE string_table.
    DATA mv_auth_ok    TYPE abap_bool VALUE abap_true.
    DATA ms_dup        TYPE ty_w_dup.
    DATA mv_dup_bukrs  TYPE string.
    DATA mv_dup_blart  TYPE string.
    DATA mv_dup_xblnr  TYPE string.
    DATA mt_check_rows TYPE bapiret2_t.
    DATA mt_post_rows  TYPE bapiret2_t.
    DATA mt_commit_rows TYPE bapiret2_t.
    DATA mv_obj_key    TYPE ty_w_objkey.
    DATA mv_raise_in   TYPE string.
    DATA mv_rollback_ok TYPE abap_bool VALUE abap_true.
    DATA mv_rollback_raises TYPE abap_bool.
    DATA mv_company_ccy TYPE char5 VALUE 'USD'.
    DATA mv_dec_ccy    TYPE string.
    DATA mv_dec_val    TYPE i.
    DATA mv_audit_safe TYPE abap_bool.
    DATA ms_check_doc  TYPE ty_w_doc.
    DATA ms_post_doc   TYPE ty_w_doc.
    METHODS count
      IMPORTING iv_call     TYPE string
      RETURNING VALUE(rv_n) TYPE i.
    METHODS authorized REDEFINITION.
    METHODS find_duplicate REDEFINITION.
    METHODS check_doc REDEFINITION.
    METHODS post_doc REDEFINITION.
    METHODS commit_doc REDEFINITION.
    METHODS rollback_doc REDEFINITION.
    METHODS company_currency REDEFINITION.
    METHODS currency_decimals REDEFINITION.
    METHODS tax_conditions REDEFINITION.
    METHODS audit_log REDEFINITION.
    " Condition lines the double returns; none set = one input-tax line.
    DATA mt_cond       TYPE ty_w_conds.
    DATA mv_cond_set   TYPE abap_bool.
    DATA mv_tax_mwskz  TYPE string.
    DATA mv_tax_base   TYPE zplaidcl_w_item_s-amt_doccur.
    DATA mt_audit TYPE string_table.
    DATA mv_audit_raise TYPE abap_bool.
ENDCLASS.

CLASS ltd_sap IMPLEMENTATION.
  METHOD count.
    DATA lv_call TYPE string.
    LOOP AT mt_calls INTO lv_call WHERE table_line = iv_call.
      rv_n = rv_n + 1.
    ENDLOOP.
  ENDMETHOD.

  METHOD authorized.
    APPEND `auth` TO mt_calls.
    APPEND iv_koart TO mt_koart.
    rv_ok = mv_auth_ok.
  ENDMETHOD.

  METHOD find_duplicate.
    APPEND `dup` TO mt_calls.
    mv_dup_bukrs = iv_bukrs.
    mv_dup_blart = iv_blart.
    mv_dup_xblnr = iv_xblnr.
    rs_dup = ms_dup.
  ENDMETHOD.

  METHOD check_doc.
    APPEND `check` TO mt_calls.
    ms_check_doc = is_doc.
    IF mv_raise_in = 'CHECK'.
      RAISE EXCEPTION TYPE cx_sy_zerodivide.
    ENDIF.
    APPEND LINES OF mt_check_rows TO ct_return.
  ENDMETHOD.

  METHOD post_doc.
    APPEND `post` TO mt_calls.
    ms_post_doc = is_doc.
    IF mv_raise_in = 'POST'.
      RAISE EXCEPTION TYPE cx_sy_zerodivide.
    ENDIF.
    ev_obj_key = mv_obj_key.
    APPEND LINES OF mt_post_rows TO ct_return.
  ENDMETHOD.

  METHOD commit_doc.
    APPEND `commit` TO mt_calls.
    IF mv_raise_in = 'COMMIT'.
      RAISE EXCEPTION TYPE cx_sy_zerodivide.
    ENDIF.
    APPEND LINES OF mt_commit_rows TO ct_return.
  ENDMETHOD.

  METHOD rollback_doc.
    APPEND `rollback` TO mt_calls.
    IF mv_rollback_raises = abap_true.
      RAISE EXCEPTION TYPE cx_sy_zerodivide.
    ENDIF.
    rv_ok = mv_rollback_ok.
  ENDMETHOD.

  METHOD company_currency.
    rv_waers = mv_company_ccy.
  ENDMETHOD.

  METHOD currency_decimals.
    IF iv_waers = mv_dec_ccy.
      rv_dec = mv_dec_val.
    ELSE.
      rv_dec = 2.
    ENDIF.
  ENDMETHOD.

  METHOD tax_conditions.
    DATA ls_cond TYPE ty_w_cond.
    APPEND `taxcond` TO mt_calls.
    mv_tax_mwskz = iv_mwskz.
    mv_tax_base  = iv_base.
    IF mv_raise_in = 'TAX'.
      RAISE EXCEPTION TYPE cx_sy_zerodivide.
    ENDIF.
    IF mv_cond_set = abap_true.
      rt_cond = mt_cond.
      RETURN.
    ENDIF.
    ls_cond-ktosl = 'VST'.
    ls_cond-kschl = 'MWVS'.
    ls_cond-wmwst = '19.00'.
    APPEND ls_cond TO rt_cond.
  ENDMETHOD.

  METHOD audit_log.
    " Records the entry instead of calling BAL_*; not in mt_calls so call-order asserts are unchanged.
    mv_audit_safe = iv_safe.
    APPEND |{ iv_bukrs }/{ iv_xblnr }/{ iv_mode }/{ iv_outcome }/{ iv_docno }| TO mt_audit.
    IF mv_audit_raise = abap_true.
      RAISE EXCEPTION TYPE cx_sy_zerodivide.
    ENDIF.
  ENDMETHOD.
ENDCLASS.

CLASS ltc_w_post DEFINITION FOR TESTING RISK LEVEL HARMLESS DURATION SHORT FINAL.
  PRIVATE SECTION.
    DATA mo_sap    TYPE REF TO ltd_sap.
    DATA mo_poster TYPE REF TO lcl_w_poster.
    DATA ms_header TYPE zplaidcl_w_header_s.
    DATA mt_items  TYPE zplaidcl_w_item_t.
    DATA mt_tax    TYPE zplaidcl_w_tax_t.
    DATA mt_wht    TYPE zplaidcl_w_wht_t.
    DATA mt_return TYPE bapiret2_t.
    DATA mv_docno  TYPE char10.
    DATA mv_ccode  TYPE char4.
    DATA mv_year   TYPE numc4.

    METHODS setup.
    METHODS run
      IMPORTING iv_post     TYPE xfeld OPTIONAL
                iv_testmode TYPE xfeld OPTIONAL.
    METHODS add_line
      IMPORTING iv_customer TYPE clike OPTIONAL
                iv_vendor   TYPE clike OPTIONAL
                iv_gl       TYPE clike OPTIONAL
                iv_amount   TYPE clike.
    METHODS set_cond
      IMPORTING iv_ktosl TYPE clike
                iv_kschl TYPE clike
                iv_amt   TYPE clike.
    METHODS last_number RETURNING VALUE(rv_n) TYPE char3.
    METHODS last_type RETURNING VALUE(rv_t) TYPE char1.
    METHODS has_number
      IMPORTING iv_number     TYPE bapiret2-number
      RETURNING VALUE(rv_yes) TYPE abap_bool.
    METHODS sap_error_row RETURNING VALUE(rs_row) TYPE bapiret2.
    METHODS good_key RETURNING VALUE(rv_key) TYPE ty_w_objkey.
    METHODS table_rows
      IMPORTING is_doc         TYPE ty_w_doc
                iv_table       TYPE clike
      RETURNING VALUE(rt_rows) TYPE ty_w_rows.
    METHODS value_of
      IMPORTING it_nv         TYPE ty_w_nvs
                iv_name       TYPE clike
      RETURNING VALUE(rv_val) TYPE string.
    METHODS amount_of
      IMPORTING it_nv         TYPE ty_w_nvs
                iv_name       TYPE clike
      RETURNING VALUE(rv_amt) TYPE zplaidcl_w_item_s-amt_doccur.
    METHODS assert_calls
      IMPORTING iv_auth     TYPE i OPTIONAL
                iv_check    TYPE i
                iv_post     TYPE i
                iv_commit   TYPE i
                iv_rollback TYPE i.
    METHODS assert_no_document.
    METHODS expect
      IMPORTING act TYPE clike
                exp TYPE clike
                msg TYPE clike OPTIONAL.
    METHODS expect_amt
      IMPORTING act TYPE zplaidcl_w_item_s-amt_doccur
                exp TYPE clike.

    " mode matrix (W0 section 1)
    METHODS default_is_check_only FOR TESTING.
    METHODS audit_entry_for_check FOR TESTING.
    METHODS audit_entry_for_post FOR TESTING.
    METHODS audit_entry_for_duplicate FOR TESTING.
    METHODS audit_failure_keeps_outcome FOR TESTING.
    METHODS testflag_alone_is_check FOR TESTING.
    METHODS marker_and_testflag_is_check FOR TESTING.
    METHODS marker_alone_posts_and_commits FOR TESTING.
    METHODS other_marker_value_is_not_set FOR TESTING.
    " status rows and failures (W0 section 1)
    METHODS zero_sap_rows_still_one_status FOR TESTING.
    METHODS check_error_rolls_back FOR TESTING.
    METHODS check_abort_rolls_back FOR TESTING.
    METHODS post_error_rolls_back FOR TESTING.
    METHODS commit_error_rolls_back FOR TESTING.
    METHODS exception_in_check_is_005 FOR TESTING.
    METHODS exception_in_post_is_005 FOR TESTING.
    METHODS exception_in_commit_is_005 FOR TESTING.
    METHODS bad_key_shape_never_a_number FOR TESTING.
    METHODS wrong_company_key_no_number FOR TESTING.
    METHODS wrong_year_key_never_a_number FOR TESTING.
    METHODS dollar_key_never_a_number FOR TESTING.
    METHODS blank_year_key_zero_refused FOR TESTING.
    METHODS blank_year_key_shape_accepted FOR TESTING.
    METHODS commit_error_names_ledger FOR TESTING.
    METHODS rollback_ok_audit_is_safe FOR TESTING.
    METHODS rollback_fail_skips_audit FOR TESTING.
    METHODS rollback_raise_skips_audit FOR TESTING.
    METHODS rollback_fail_after_exception FOR TESTING.
    " duplicate refusal
    METHODS duplicate_post_refused_early FOR TESTING.
    METHODS duplicate_check_continues FOR TESTING.
    METHODS duplicate_lookup_key FOR TESTING.
    " input and authorization
    METHODS missing_header_field_is_007 FOR TESTING.
    METHODS empty_items_is_007 FOR TESTING.
    METHODS cust_and_vendor_line_is_007 FOR TESTING.
    METHODS not_authorized_is_006 FOR TESTING.
    METHODS account_types_are_authorized FOR TESTING.
    " mapping (W0 section 3), frozen-document shapes
    METHODS ar_invoice_mapping FOR TESTING.
    METHODS ap_invoice_with_withholding FOR TESTING.
    METHODS credit_memo_signs_pass_through FOR TESTING.
    METHODS debit_memo_signs_pass_through FOR TESTING.
    METHODS given_line_numbers_are_kept FOR TESTING.
    " tax and withholding currency, withholding type
    METHODS tax_doc_amount_only_one_row FOR TESTING.
    METHODS tax_both_amounts_two_rows FOR TESTING.
    METHODS tax_loc_same_ccy_one_row FOR TESTING.
    METHODS tax_loc_foreign_refused FOR TESTING.
    METHODS tax_loc_unknown_company FOR TESTING.
    " tax conditions (rev3): keys, reverse charge, split, refusals
    METHODS tax_single_cond_has_keys FOR TESTING.
    METHODS tax_reverse_two_rows_both_ccy FOR TESTING.
    METHODS tax_split_remainder_last FOR TESTING.
    METHODS tax_reverse_zero_refused FOR TESTING.
    METHODS tax_split_jpy_no_decimals FOR TESTING.
    METHODS tax_split_kwd_sums_exact FOR TESTING.
    METHODS tax_all_zero_cond_is_007 FOR TESTING.
    METHODS tax_no_conditions_is_007 FOR TESTING.
    METHODS tax_resolver_exception_005 FOR TESTING.
    METHODS tax_zero_single_cond_kept FOR TESTING.
    METHODS wht_type_is_sent FOR TESTING.
    METHODS wht_loc_same_ccy_stands_in FOR TESTING.
    METHODS wht_loc_foreign_refused FOR TESTING.
    METHODS wht_both_amounts_refused FOR TESTING.
ENDCLASS.

CLASS ltc_w_post IMPLEMENTATION.
  METHOD setup.
    CREATE OBJECT mo_sap.
    CREATE OBJECT mo_poster
      EXPORTING
        io_sap = mo_sap.
    CLEAR: ms_header, mt_items, mt_tax, mt_wht, mt_return, mv_docno, mv_ccode, mv_year.
    ms_header-comp_code  = 'KC01'.
    ms_header-ref_doc_no = 'INV-1001'.
    ms_header-pstng_date = '20261210'.
    ms_header-doc_date   = '20261210'.
    ms_header-fisc_year  = '2026'.
    ms_header-fis_period = '12'.
    ms_header-pmnttrms   = 'N30'.
    ms_header-doc_type   = 'DR'.
    mo_sap->mv_obj_key = good_key( ).
    " one customer line and one G/L line, balanced
    add_line( iv_customer = 'C100' iv_amount = '100.00' ).
    add_line( iv_gl = '400000' iv_amount = '-100.00' ).
  ENDMETHOD.

  METHOD run.
    mo_poster->run( EXPORTING iv_post     = iv_post
                              iv_testmode = iv_testmode
                              iv_user     = 'TESTUSER'
                              is_header   = ms_header
                              it_items    = mt_items
                              it_tax      = mt_tax
                              it_wht      = mt_wht
                    IMPORTING ev_docno    = mv_docno
                              ev_ccode    = mv_ccode
                              ev_year     = mv_year
                    CHANGING  ct_return   = mt_return ).
  ENDMETHOD.

  METHOD add_line.
    DATA ls_item TYPE zplaidcl_w_item_s.
    ls_item-customer   = iv_customer.
    ls_item-vendor_no  = iv_vendor.
    ls_item-gl_account = iv_gl.
    ls_item-currency   = 'USD'.
    ls_item-amt_doccur = iv_amount.
    APPEND ls_item TO mt_items.
  ENDMETHOD.

  METHOD set_cond.
    DATA ls_cond TYPE ty_w_cond.
    ls_cond-ktosl = iv_ktosl.
    ls_cond-kschl = iv_kschl.
    ls_cond-wmwst = iv_amt.
    APPEND ls_cond TO mo_sap->mt_cond.
    mo_sap->mv_cond_set = abap_true.
  ENDMETHOD.

  METHOD last_number.
    DATA ls_row TYPE bapiret2.
    READ TABLE mt_return INTO ls_row INDEX lines( mt_return ).
    rv_n = ls_row-number.
  ENDMETHOD.

  METHOD last_type.
    DATA ls_row TYPE bapiret2.
    READ TABLE mt_return INTO ls_row INDEX lines( mt_return ).
    rv_t = ls_row-type.
  ENDMETHOD.

  METHOD has_number.
    DATA ls_row TYPE bapiret2.
    LOOP AT mt_return INTO ls_row WHERE id = 'ZPLAIDCL' AND number = iv_number.
      rv_yes = abap_true.
    ENDLOOP.
  ENDMETHOD.

  METHOD sap_error_row.
    rs_row-type       = 'E'.
    rs_row-id         = 'F5'.
    rs_row-number     = '001'.
    rs_row-message    = 'SAP says no'.
  ENDMETHOD.

  METHOD good_key.
    rv_key = '0100000123KC012026'.
  ENDMETHOD.

  METHOD table_rows.
    DATA ls_tab TYPE ty_w_btab.
    READ TABLE is_doc-tables INTO ls_tab WITH KEY name = iv_table.
    rt_rows = ls_tab-rows.
  ENDMETHOD.

  METHOD value_of.
    DATA ls_nv TYPE ty_w_nv.
    READ TABLE it_nv INTO ls_nv WITH KEY name = iv_name.
    rv_val = ls_nv-value.
  ENDMETHOD.

  METHOD amount_of.
    DATA lv_val TYPE string.
    lv_val = value_of( it_nv = it_nv iv_name = iv_name ).
    rv_amt = lv_val.
  ENDMETHOD.

  METHOD assert_calls.
    IF iv_auth IS SUPPLIED.
      cl_abap_unit_assert=>assert_equals( act = mo_sap->count( `auth` ) exp = iv_auth msg = 'auth calls' ).
    ENDIF.
    cl_abap_unit_assert=>assert_equals( act = mo_sap->count( `check` )    exp = iv_check    msg = 'check calls' ).
    cl_abap_unit_assert=>assert_equals( act = mo_sap->count( `post` )     exp = iv_post     msg = 'post calls' ).
    cl_abap_unit_assert=>assert_equals( act = mo_sap->count( `commit` )   exp = iv_commit   msg = 'commit calls' ).
    cl_abap_unit_assert=>assert_equals( act = mo_sap->count( `rollback` ) exp = iv_rollback msg = 'rollback calls' ).
  ENDMETHOD.

  METHOD expect.
    " compare as text so literal and field types need not match
    cl_abap_unit_assert=>assert_equals( act = |{ act }| exp = |{ exp }| msg = msg ).
  ENDMETHOD.

  METHOD expect_amt.
    DATA lv_exp TYPE zplaidcl_w_item_s-amt_doccur.
    lv_exp = exp.
    cl_abap_unit_assert=>assert_equals( act = act exp = lv_exp ).
  ENDMETHOD.

  METHOD assert_no_document.
    cl_abap_unit_assert=>assert_initial( act = mv_docno msg = 'EW_DOCNO' ).
    cl_abap_unit_assert=>assert_initial( act = mv_ccode msg = 'EW_CCODE' ).
    cl_abap_unit_assert=>assert_initial( act = mv_year msg = 'EW_YEAR' ).
  ENDMETHOD.

* ---------------------------------------------------------------- mode matrix

  METHOD default_is_check_only.
    run( ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 0 ).
    expect( act = last_number( ) exp = '001' ).
    expect( act = last_type( ) exp = 'S' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD audit_entry_for_check.
    run( ).
    expect( act = lines( mo_sap->mt_audit ) exp = 1 ).
    expect( act = mo_sap->mt_audit[ 1 ] exp = 'KC01/INV-1001/CHECK/S001/' ).
  ENDMETHOD.

  METHOD audit_entry_for_post.
    run( iv_post = 'X' ).
    expect( act = lines( mo_sap->mt_audit ) exp = 1 ).
    expect( act = mo_sap->mt_audit[ 1 ] exp = |KC01/INV-1001/POST/S002/{ mv_docno }| ).
  ENDMETHOD.

  METHOD audit_entry_for_duplicate.
    mo_sap->ms_dup-found = abap_true.
    mo_sap->ms_dup-belnr = '1900000001'.
    mo_sap->ms_dup-gjahr = '2026'.
    run( iv_post = 'X' ).
    expect( act = lines( mo_sap->mt_audit ) exp = 1 ).
    expect( act = mo_sap->mt_audit[ 1 ] exp = 'KC01/INV-1001/POST/E003/' ).
  ENDMETHOD.

  METHOD audit_failure_keeps_outcome.
    mo_sap->mv_audit_raise = abap_true.
    run( iv_post = 'X' ).
    expect( act = last_number( ) exp = '002' ).
    expect( act = last_type( ) exp = 'S' ).
    expect( act = mv_docno exp = mo_sap->mv_obj_key(10) ).
  ENDMETHOD.

  METHOD testflag_alone_is_check.
    run( iv_testmode = 'X' ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 0 ).
    expect( act = last_number( ) exp = '001' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD marker_and_testflag_is_check.
    run( iv_post = 'X' iv_testmode = 'X' ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 0 ).
    expect( act = last_number( ) exp = '001' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD marker_alone_posts_and_commits.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 1 iv_rollback = 0 ).
    cl_abap_unit_assert=>assert_equals( act = mo_sap->mt_calls exp = VALUE string_table( ( `auth` ) ( `auth` ) ( `auth` ) ( `dup` ) ( `check` ) ( `post` ) ( `commit` ) ) msg = 'order' ).
    expect( act = last_number( ) exp = '002' ).
    expect( act = last_type( ) exp = 'S' ).
    expect( act = mv_docno exp = '0100000123' ).
    expect( act = mv_ccode exp = 'KC01' ).
    expect( act = mv_year exp = '2026' ).
  ENDMETHOD.

  METHOD other_marker_value_is_not_set.
    run( iv_post = 'x' ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 0 ).
    assert_no_document( ).
    CLEAR: mt_return, mo_sap->mt_calls.
    run( iv_post = '1' ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 0 ).
    assert_no_document( ).
  ENDMETHOD.

* ---------------------------------------------------------------- status rows

  METHOD zero_sap_rows_still_one_status.
    " SAP returned nothing at all: the call must still return exactly one row
    CLEAR: mo_sap->mt_check_rows, mo_sap->mt_post_rows, mo_sap->mt_commit_rows.
    run( ).
    cl_abap_unit_assert=>assert_equals( act = lines( mt_return ) exp = 1 ).
    expect( act = last_number( ) exp = '001' ).
    CLEAR mt_return.
    run( iv_post = 'X' ).
    cl_abap_unit_assert=>assert_equals( act = lines( mt_return ) exp = 1 ).
    expect( act = last_number( ) exp = '002' ).
  ENDMETHOD.

  METHOD check_error_rolls_back.
    APPEND sap_error_row( ) TO mo_sap->mt_check_rows.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '004' ).
    expect( act = last_type( ) exp = 'E' ).
    cl_abap_unit_assert=>assert_equals( act = lines( mt_return ) exp = 2 ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD check_abort_rolls_back.
    DATA ls_row TYPE bapiret2.
    ls_row = sap_error_row( ).
    ls_row-type = 'A'.
    APPEND ls_row TO mo_sap->mt_check_rows.
    run( ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD post_error_rolls_back.
    APPEND sap_error_row( ) TO mo_sap->mt_post_rows.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD commit_error_rolls_back.
    APPEND sap_error_row( ) TO mo_sap->mt_commit_rows.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 1 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '008' ).
    expect( act = last_type( ) exp = 'E' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD commit_error_names_ledger.
    " The commit's own E row stays; the status row says the document may
    " exist and must be looked up, not that nothing was posted.
    DATA ls_row TYPE bapiret2.
    APPEND sap_error_row( ) TO mo_sap->mt_commit_rows.
    run( iv_post = 'X' ).
    cl_abap_unit_assert=>assert_equals( act = lines( mt_return ) exp = 2 ).
    READ TABLE mt_return INTO ls_row INDEX 1.
    expect( act = ls_row-message exp = 'SAP says no' ).
    READ TABLE mt_return INTO ls_row INDEX 2.
    cl_abap_unit_assert=>assert_char_cp( act = ls_row-message exp = '*commit*error*check the ledger*' ).
    cl_abap_unit_assert=>assert_true( act = xsdbool( strlen( ls_row-message ) <= 73 ) ).
    expect( act = mo_sap->mt_audit[ 1 ] exp = 'KC01/INV-1001/POST/E008/' ).
  ENDMETHOD.

  METHOD rollback_ok_audit_is_safe.
    APPEND sap_error_row( ) TO mo_sap->mt_post_rows.
    run( iv_post = 'X' ).
    expect( act = mo_sap->mv_audit_safe exp = abap_true ).
  ENDMETHOD.

  METHOD rollback_fail_skips_audit.
    " A rollback SAP did not confirm leaves the registered posting alive:
    " the audit write must not run its COMMIT WORK.
    APPEND sap_error_row( ) TO mo_sap->mt_post_rows.
    mo_sap->mv_rollback_ok = abap_false.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 0 iv_rollback = 1 ).
    expect( act = mo_sap->mv_audit_safe exp = abap_false ).
    expect( act = last_number( ) exp = '005' ).
    expect( act = last_type( ) exp = 'E' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD rollback_raise_skips_audit.
    APPEND sap_error_row( ) TO mo_sap->mt_post_rows.
    mo_sap->mv_rollback_raises = abap_true.
    run( iv_post = 'X' ).
    expect( act = mo_sap->mv_audit_safe exp = abap_false ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD rollback_fail_after_exception.
    mo_sap->mv_raise_in = 'POST'.
    mo_sap->mv_rollback_ok = abap_false.
    run( iv_post = 'X' ).
    expect( act = mo_sap->mv_audit_safe exp = abap_false ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD exception_in_check_is_005.
    mo_sap->mv_raise_in = 'CHECK'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    expect( act = last_type( ) exp = 'E' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD exception_in_post_is_005.
    mo_sap->mv_raise_in = 'POST'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD exception_in_commit_is_005.
    mo_sap->mv_raise_in = 'COMMIT'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 1 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD bad_key_shape_never_a_number.
    mo_sap->mv_obj_key = '12345'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD wrong_company_key_no_number.
    mo_sap->mv_obj_key = '0100000123KC022026'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD wrong_year_key_never_a_number.
    mo_sap->mv_obj_key = '0100000123KC012025'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD dollar_key_never_a_number.
    " SAP returns '$' as the key when nothing was posted
    mo_sap->mv_obj_key = '$'.
    run( iv_post = 'X' ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
    CLEAR mt_return.
    mo_sap->mv_obj_key = '0000000000KC012026'.
    run( iv_post = 'X' ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD blank_year_key_zero_refused.
    " No FISC_YEAR sent: the year the BAPI returns is checked for shape only.
    CLEAR ms_header-fisc_year.
    mo_sap->mv_obj_key = '0100000123KC010000'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 1 iv_post = 1 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
    CLEAR mt_return.
    mo_sap->mv_obj_key = '0100000123KC01ABCD'.
    run( iv_post = 'X' ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD blank_year_key_shape_accepted.
    CLEAR ms_header-fisc_year.
    mo_sap->mv_obj_key = '0100000123KC012025'.
    run( iv_post = 'X' ).
    expect( act = last_number( ) exp = '002' ).
    expect( act = mv_docno exp = '0100000123' ).
    expect( act = mv_year exp = '2025' ).
  ENDMETHOD.

* ---------------------------------------------------------------- duplicate

  METHOD duplicate_post_refused_early.
    mo_sap->ms_dup-found = abap_true.
    mo_sap->ms_dup-belnr = '0100000099'.
    mo_sap->ms_dup-gjahr = '2026'.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_equals( act = lines( mt_return ) exp = 1 ).
    expect( act = last_number( ) exp = '003' ).
    expect( act = last_type( ) exp = 'E' ).
    assert_no_document( ).
    " company, reference, existing document, year
    DATA ls_row TYPE bapiret2.
    READ TABLE mt_return INTO ls_row INDEX 1.
    expect( act = ls_row-message_v1 exp = 'KC01' ).
    expect( act = ls_row-message_v2 exp = 'INV-1001' ).
    expect( act = ls_row-message_v3 exp = '0100000099' ).
    expect( act = ls_row-message_v4 exp = '2026' ).
    expect( act = ls_row-parameter exp = 'IWA_HEADER' ).
    expect( act = ls_row-field exp = 'REF_DOC_NO' ).
  ENDMETHOD.

  METHOD duplicate_check_continues.
    " a check returns 003 and still runs the check, so one answer holds every verdict
    mo_sap->ms_dup-found = abap_true.
    mo_sap->ms_dup-belnr = '0100000099'.
    mo_sap->ms_dup-gjahr = '2026'.
    APPEND sap_error_row( ) TO mo_sap->mt_check_rows.
    run( ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '003' ) ).
    cl_abap_unit_assert=>assert_equals( act = lines( mt_return ) exp = 3 ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD duplicate_lookup_key.
    " company code, document type and reference; the SELECT excludes reversed
    " and other-type documents (verified on a real system only)
    ms_header-doc_type = 'Z7'.
    run( ).
    expect( act = mo_sap->mv_dup_bukrs exp = 'KC01' ).
    expect( act = mo_sap->mv_dup_blart exp = 'Z7' ).
    expect( act = mo_sap->mv_dup_xblnr exp = 'INV-1001' ).
    assert_calls( iv_check = 1 iv_post = 0 iv_commit = 0 iv_rollback = 0 ).
  ENDMETHOD.

* ---------------------------------------------------------------- input

  METHOD missing_header_field_is_007.
    CLEAR ms_header-ref_doc_no.
    run( iv_post = 'X' ).
    assert_calls( iv_auth = 0 iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD empty_items_is_007.
    CLEAR mt_items.
    run( ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    expect( act = last_number( ) exp = '004' ).
  ENDMETHOD.

  METHOD cust_and_vendor_line_is_007.
    CLEAR mt_items.
    add_line( iv_customer = 'C100' iv_vendor = 'V200' iv_amount = '1.00' ).
    run( ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    expect( act = last_number( ) exp = '004' ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
  ENDMETHOD.

  METHOD not_authorized_is_006.
    mo_sap->mv_auth_ok = abap_false.
    run( iv_post = 'X' ).
    assert_calls( iv_auth = 1 iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '006' ) ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
    cl_abap_unit_assert=>assert_equals( act = mo_sap->count( `dup` ) exp = 0 msg = 'no lookup before authorization' ).
  ENDMETHOD.

  METHOD account_types_are_authorized.
    CLEAR mt_items.
    add_line( iv_customer = 'C100' iv_amount = '3.00' ).
    add_line( iv_vendor = 'V200' iv_amount = '-1.00' ).
    add_line( iv_gl = '400000' iv_amount = '-2.00' ).
    run( ).
    " company code / document type first, then D, K, S
    cl_abap_unit_assert=>assert_equals( act = mo_sap->mt_koart exp = VALUE string_table( ( `` ) ( `D` ) ( `K` ) ( `S` ) ) ).
  ENDMETHOD.

* ---------------------------------------------------------------- mapping

  METHOD ar_invoice_mapping.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    DATA ls_row TYPE ty_w_row.

    CLEAR mt_items.
    add_line( iv_customer = 'C100' iv_amount = '119.00' ).
    add_line( iv_gl = '400000' iv_amount = '-100.00' ).
    mt_items[ 1 ]-item_text = 'Invoice 1001'.
    mt_items[ 2 ]-costcenter = '1000'.
    mt_items[ 2 ]-profit_ctr = '2000'.
    mt_items[ 2 ]-tax_code = 'A1'.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A1'.
    ls_tax-tax_amt = '-19.00'.
    APPEND ls_tax TO mt_tax.
    run( ).

    DATA(ls_doc) = mo_sap->ms_check_doc.
    " header
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'COMP_CODE' ) exp = 'KC01' ).
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'DOC_TYPE' ) exp = 'DR' ).
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'REF_DOC_NO' ) exp = 'INV-1001' ).
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'PSTNG_DATE' ) exp = '20261210' ).
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'FISC_YEAR' ) exp = '2026' ).
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'FIS_PERIOD' ) exp = '12' ).
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'USERNAME' ) exp = 'TESTUSER' ).
    " receivable line 1
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'ACCOUNTRECEIVABLE' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000001' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'CUSTOMER' ) exp = 'C100' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'PMNTTRMS' ) exp = 'N30' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEM_TEXT' ) exp = 'Invoice 1001' ).
    " G/L line 2
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'ACCOUNTGL' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000002' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'GL_ACCOUNT' ) exp = '400000' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'COSTCENTER' ) exp = '1000' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'PROFIT_CTR' ) exp = '2000' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'TAX_CODE' ) exp = 'A1' ).
    " tax: a new line 3 after the last
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'ACCOUNTTAX' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000003' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'TAX_CODE' ) exp = 'A1' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ACCT_KEY' ) exp = 'VST' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'COND_KEY' ) exp = 'MWVS' ).
    " amounts: one currency row per line plus the tax line, signed as sent
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 3 ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'CURR_TYPE' ) exp = '00' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'CURRENCY' ) exp = 'USD' ).
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_DOCCUR' ) exp = '119.00' ).
    READ TABLE lt_rows INTO ls_row INDEX 2.
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_DOCCUR' ) exp = '-100.00' ).
    READ TABLE lt_rows INTO ls_row INDEX 3.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000003' ).
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_DOCCUR' ) exp = '-19.00' ).
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_BASE' ) exp = '-100.00' ).
    " no payable, no withholding
    cl_abap_unit_assert=>assert_initial( table_rows( is_doc = ls_doc iv_table = 'ACCOUNTPAYABLE' ) ).
    cl_abap_unit_assert=>assert_initial( table_rows( is_doc = ls_doc iv_table = 'ACCOUNTWT' ) ).
  ENDMETHOD.

  METHOD ap_invoice_with_withholding.
    DATA ls_wht TYPE zplaidcl_w_wht_s.
    DATA lt_rows TYPE ty_w_rows.
    DATA ls_row TYPE ty_w_row.

    CLEAR mt_items.
    add_line( iv_gl = '600000' iv_amount = '1000.00' ).
    add_line( iv_vendor = 'V200' iv_amount = '-1000.00' ).
    ls_wht-wt_type = 'WT'.
    ls_wht-wt_code = 'W1'.
    ls_wht-wt_amt = '50.00'.
    APPEND ls_wht TO mt_wht.
    run( ).

    DATA(ls_doc) = mo_sap->ms_check_doc.
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'ACCOUNTPAYABLE' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'VENDOR_NO' ) exp = 'V200' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000002' ).
    " the withholding row hangs on the first vendor line
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'ACCOUNTWT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000002' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'WT_TYPE' ) exp = 'WT' ).
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'WT_CODE' ) exp = 'W1' ).
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'MAN_AMT_TC' ) exp = '50.00' ).
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 2 ).
  ENDMETHOD.

  METHOD credit_memo_signs_pass_through.
    " a credit memo is the same call with the credit document type and the
    " signs the platform sends: the receivable is negative, nothing is flipped
    DATA lt_rows TYPE ty_w_rows.
    DATA ls_row TYPE ty_w_row.

    ms_header-doc_type = 'Z7'.
    CLEAR mt_items.
    add_line( iv_customer = 'C100' iv_amount = '-119.00' ).
    add_line( iv_gl = '400000' iv_amount = '119.00' ).
    run( iv_post = 'X' ).

    DATA(ls_doc) = mo_sap->ms_post_doc.
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'DOC_TYPE' ) exp = 'Z7' ).
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'CURRENCYAMOUNT' ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_DOCCUR' ) exp = '-119.00' ).
    READ TABLE lt_rows INTO ls_row INDEX 2.
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_DOCCUR' ) exp = '119.00' ).
    expect( act = mo_sap->mv_dup_blart exp = 'Z7' ).
    expect( act = last_number( ) exp = '002' ).
  ENDMETHOD.

  METHOD debit_memo_signs_pass_through.
    DATA lt_rows TYPE ty_w_rows.
    DATA ls_row TYPE ty_w_row.

    ms_header-doc_type = 'D5'.
    CLEAR mt_items.
    add_line( iv_customer = 'C100' iv_amount = '40.00' ).
    add_line( iv_gl = '400000' iv_amount = '-40.00' ).
    run( iv_post = 'X' ).

    DATA(ls_doc) = mo_sap->ms_post_doc.
    expect( act = value_of( it_nv = ls_doc-header iv_name = 'DOC_TYPE' ) exp = 'D5' ).
    lt_rows = table_rows( is_doc = ls_doc iv_table = 'CURRENCYAMOUNT' ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_DOCCUR' ) exp = '40.00' ).
    READ TABLE lt_rows INTO ls_row INDEX 2.
    expect_amt( act = amount_of( it_nv = ls_row-fields iv_name = 'AMT_DOCCUR' ) exp = '-40.00' ).
  ENDMETHOD.

  METHOD given_line_numbers_are_kept.
    DATA lt_rows TYPE ty_w_rows.
    DATA ls_row TYPE ty_w_row.
    mt_items[ 1 ]-itemno_acc = 10.
    mt_items[ 2 ]-itemno_acc = 20.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'ACCOUNTGL' ).
    READ TABLE lt_rows INTO ls_row INDEX 1.
    expect( act = value_of( it_nv = ls_row-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000020' ).
  ENDMETHOD.

  METHOD tax_doc_amount_only_one_row.
    " Document-currency tax only: one '00' row, as before.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A1'.
    ls_tax-tax_amt = '-19.00'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 3 ).
    expect( act = value_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'CURR_TYPE' ) exp = '00' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '-19.00' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_both_amounts_two_rows.
    " Both currencies: a '00' row in the line's currency and a '10' row in
    " the company-code currency, each with its own amount.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    mo_sap->mv_company_ccy = 'EUR'.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A1'.
    ls_tax-tax_amt = '-19.00'.
    ls_tax-tax_amt_loc = '-17.50'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 4 ).
    expect( act = value_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'CURR_TYPE' ) exp = '00' ).
    expect( act = value_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'CURRENCY' ) exp = 'USD' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '-19.00' ).
    expect( act = value_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000003' ).
    expect( act = value_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'CURR_TYPE' ) exp = '10' ).
    expect( act = value_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'CURRENCY' ) exp = 'EUR' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '-17.50' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_loc_same_ccy_one_row.
    " Only a local amount, and the line is in the company currency: it is
    " the document-currency amount.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A1'.
    ls_tax-tax_amt_loc = '-19.00'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 3 ).
    expect( act = value_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'CURR_TYPE' ) exp = '00' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '-19.00' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_loc_foreign_refused.
    " Only a local amount on a foreign-currency line: no guess, a 007 row
    " and no call to the standard function.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    mo_sap->mv_company_ccy = 'EUR'.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A1'.
    ls_tax-tax_amt_loc = '-17.50'.
    APPEND ls_tax TO mt_tax.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD tax_loc_unknown_company.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    CLEAR mo_sap->mv_company_ccy.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_amt_loc = '-19.00'.
    APPEND ls_tax TO mt_tax.
    run( ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
  ENDMETHOD.

  METHOD tax_single_cond_has_keys.
    " One condition line: keys filled, the caller's amount, never the computed one.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A1'.
    ls_tax-tax_amt = '-18.99'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'ACCOUNTTAX' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    expect( act = value_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'ACCT_KEY' ) exp = 'VST' ).
    expect( act = value_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'COND_KEY' ) exp = 'MWVS' ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 3 ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '-18.99' ).
    expect( act = mo_sap->mv_tax_mwskz exp = 'A1' ).
    expect_amt( act = mo_sap->mv_tax_base exp = '100.00' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_reverse_two_rows_both_ccy.
    " Reverse charge: the caller sends the magnitude once; the package posts
    " +X on one account key and -X on the other, in both currencies.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    mo_sap->mv_company_ccy = 'EUR'.
    set_cond( iv_ktosl = 'VS1' iv_kschl = 'MWVS' iv_amt = '19.00' ).
    set_cond( iv_ktosl = 'AS1' iv_kschl = 'MWAS' iv_amt = '-19.00' ).
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'R1'.
    ls_tax-tax_amt = '19.00'.
    ls_tax-tax_amt_loc = '17.50'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'ACCOUNTTAX' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 2 ).
    expect( act = value_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000003' ).
    expect( act = value_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'ACCT_KEY' ) exp = 'VS1' ).
    expect( act = value_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'COND_KEY' ) exp = 'MWVS' ).
    expect( act = value_of( it_nv = lt_rows[ 2 ]-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000004' ).
    expect( act = value_of( it_nv = lt_rows[ 2 ]-fields iv_name = 'ACCT_KEY' ) exp = 'AS1' ).
    expect( act = value_of( it_nv = lt_rows[ 2 ]-fields iv_name = 'COND_KEY' ) exp = 'MWAS' ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 6 ).
    expect( act = value_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'CURR_TYPE' ) exp = '00' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '19.00' ).
    expect( act = value_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'CURR_TYPE' ) exp = '10' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '17.50' ).
    expect( act = value_of( it_nv = lt_rows[ 5 ]-fields iv_name = 'ITEMNO_ACC' ) exp = '0000000004' ).
    expect( act = value_of( it_nv = lt_rows[ 5 ]-fields iv_name = 'CURR_TYPE' ) exp = '00' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 5 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '-19.00' ).
    expect( act = value_of( it_nv = lt_rows[ 6 ]-fields iv_name = 'CURR_TYPE' ) exp = '10' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 6 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '-17.50' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_split_remainder_last.
    " Conditions that do not net to zero: the caller's amount is split in
    " proportion and the last line takes the rounding remainder.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    set_cond( iv_ktosl = 'VS1' iv_kschl = 'MWVS' iv_amt = '1.00' ).
    set_cond( iv_ktosl = 'VS2' iv_kschl = 'MWV2' iv_amt = '1.00' ).
    set_cond( iv_ktosl = 'VS3' iv_kschl = 'MWV3' iv_amt = '1.00' ).
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'M1'.
    ls_tax-tax_amt = '100.00'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 5 ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '33.33' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '33.33' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 5 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '33.34' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_reverse_zero_refused.
    " A reverse-charge row sent as zero is refused: the caller sends the magnitude.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    set_cond( iv_ktosl = 'VS1' iv_kschl = 'MWVS' iv_amt = '19.00' ).
    set_cond( iv_ktosl = 'AS1' iv_kschl = 'MWAS' iv_amt = '-19.00' ).
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'R1'.
    APPEND ls_tax TO mt_tax.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD tax_split_jpy_no_decimals.
    " A zero-decimal currency splits into whole units; the last line takes the remainder.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA ls_item TYPE zplaidcl_w_item_s.
    DATA lt_rows TYPE ty_w_rows.
    LOOP AT mt_items INTO ls_item.
      ls_item-currency = 'JPY'.
      MODIFY mt_items FROM ls_item.
    ENDLOOP.
    mo_sap->mv_dec_ccy = 'JPY'.
    mo_sap->mv_dec_val = 0.
    set_cond( iv_ktosl = 'VS1' iv_kschl = 'MWVS' iv_amt = '1.00' ).
    set_cond( iv_ktosl = 'VS2' iv_kschl = 'MWV2' iv_amt = '1.00' ).
    set_cond( iv_ktosl = 'VS3' iv_kschl = 'MWV3' iv_amt = '1.00' ).
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'M1'.
    ls_tax-tax_amt = '100'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 5 ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '33' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '33' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 5 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '34' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_split_kwd_sums_exact.
    " Three decimals: 100.000 over 1:1:1 is 33.333, 33.333, 33.334.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA ls_item TYPE zplaidcl_w_item_s.
    DATA lt_rows TYPE ty_w_rows.
    DATA lv_sum TYPE zplaidcl_w_item_s-amt_doccur.
    LOOP AT mt_items INTO ls_item.
      ls_item-currency = 'KWD'.
      MODIFY mt_items FROM ls_item.
    ENDLOOP.
    mo_sap->mv_dec_ccy = 'KWD'.
    mo_sap->mv_dec_val = 3.
    set_cond( iv_ktosl = 'VS1' iv_kschl = 'MWVS' iv_amt = '1.00' ).
    set_cond( iv_ktosl = 'VS2' iv_kschl = 'MWV2' iv_amt = '1.00' ).
    set_cond( iv_ktosl = 'VS3' iv_kschl = 'MWV3' iv_amt = '1.00' ).
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'M1'.
    ls_tax-tax_amt = '100.000'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 5 ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '33.333' ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 5 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '33.334' ).
    lv_sum = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' )
           + amount_of( it_nv = lt_rows[ 4 ]-fields iv_name = 'AMT_DOCCUR' )
           + amount_of( it_nv = lt_rows[ 5 ]-fields iv_name = 'AMT_DOCCUR' ).
    expect_amt( act = lv_sum exp = '100.000' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD tax_all_zero_cond_is_007.
    " Every condition computes zero (0% rate) and the caller sends an amount: nothing to split on.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    set_cond( iv_ktosl = 'VS1' iv_kschl = 'MWVS' iv_amt = '0.00' ).
    set_cond( iv_ktosl = 'AS1' iv_kschl = 'MWAS' iv_amt = '0.00' ).
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'Z0'.
    ls_tax-tax_amt = '19.00'.
    APPEND ls_tax TO mt_tax.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    cl_abap_unit_assert=>assert_true( xsdbool( find( val = mt_return[ 1 ]-message sub = 'Z0' ) >= 0 ) ).
    expect( act = last_number( ) exp = '004' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD tax_no_conditions_is_007.
    " The tax code resolves to no condition line: nothing is posted.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    mo_sap->mv_cond_set = abap_true.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'ZZ'.
    ls_tax-tax_amt = '-19.00'.
    APPEND ls_tax TO mt_tax.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    cl_abap_unit_assert=>assert_true( xsdbool( find( val = mt_return[ 1 ]-message sub = 'ZZ' ) >= 0 ) ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD tax_resolver_exception_005.
    " The resolver dies with an exception: 005 status, rolled back, no post.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    mo_sap->mv_raise_in = 'TAX'.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A1'.
    ls_tax-tax_amt = '-19.00'.
    APPEND ls_tax TO mt_tax.
    run( iv_post = 'X' ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    expect( act = last_number( ) exp = '005' ).
    assert_no_document( ).
  ENDMETHOD.

  METHOD tax_zero_single_cond_kept.
    " Zero amount on a single-condition code: as before, one row at zero.
    DATA ls_tax TYPE zplaidcl_w_tax_s.
    DATA lt_rows TYPE ty_w_rows.
    ls_tax-itemno_acc = 2.
    ls_tax-tax_code = 'A0'.
    APPEND ls_tax TO mt_tax.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'CURRENCYAMOUNT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 3 ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 3 ]-fields iv_name = 'AMT_DOCCUR' ) exp = '0.00' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD wht_type_is_sent.
    DATA ls_wht TYPE zplaidcl_w_wht_s.
    DATA lt_rows TYPE ty_w_rows.
    CLEAR mt_items.
    add_line( iv_gl = '600000' iv_amount = '1000.00' ).
    add_line( iv_vendor = 'V200' iv_amount = '-1000.00' ).
    ls_wht-wt_type = 'WT'.
    ls_wht-wt_code = 'W1'.
    ls_wht-wt_amt = '50.00'.
    APPEND ls_wht TO mt_wht.
    run( iv_post = 'X' ).
    lt_rows = table_rows( is_doc = mo_sap->ms_post_doc iv_table = 'ACCOUNTWT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    expect( act = value_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'WT_TYPE' ) exp = 'WT' ).
    expect( act = value_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'WT_CODE' ) exp = 'W1' ).
    expect( act = last_number( ) exp = '002' ).
  ENDMETHOD.

  METHOD wht_loc_same_ccy_stands_in.
    DATA ls_wht TYPE zplaidcl_w_wht_s.
    DATA lt_rows TYPE ty_w_rows.
    CLEAR mt_items.
    add_line( iv_gl = '600000' iv_amount = '1000.00' ).
    add_line( iv_vendor = 'V200' iv_amount = '-1000.00' ).
    ls_wht-wt_type = 'WT'.
    ls_wht-wt_code = 'W1'.
    ls_wht-wt_amt_loc = '50.00'.
    APPEND ls_wht TO mt_wht.
    run( ).
    lt_rows = table_rows( is_doc = mo_sap->ms_check_doc iv_table = 'ACCOUNTWT' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_rows ) exp = 1 ).
    expect_amt( act = amount_of( it_nv = lt_rows[ 1 ]-fields iv_name = 'MAN_AMT_TC' ) exp = '50.00' ).
    expect( act = last_number( ) exp = '001' ).
  ENDMETHOD.

  METHOD wht_loc_foreign_refused.
    DATA ls_wht TYPE zplaidcl_w_wht_s.
    mo_sap->mv_company_ccy = 'EUR'.
    CLEAR mt_items.
    add_line( iv_gl = '600000' iv_amount = '1000.00' ).
    add_line( iv_vendor = 'V200' iv_amount = '-1000.00' ).
    ls_wht-wt_type = 'WT'.
    ls_wht-wt_code = 'W1'.
    ls_wht-wt_amt_loc = '45.00'.
    APPEND ls_wht TO mt_wht.
    run( ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
    expect( act = last_number( ) exp = '004' ).
  ENDMETHOD.

  METHOD wht_both_amounts_refused.
    " The standard withholding structure has no local-currency amount, so
    " a second value cannot be passed on and is not dropped quietly.
    DATA ls_wht TYPE zplaidcl_w_wht_s.
    CLEAR mt_items.
    add_line( iv_gl = '600000' iv_amount = '1000.00' ).
    add_line( iv_vendor = 'V200' iv_amount = '-1000.00' ).
    ls_wht-wt_code = 'W1'.
    ls_wht-wt_amt = '50.00'.
    ls_wht-wt_amt_loc = '45.00'.
    APPEND ls_wht TO mt_wht.
    run( ).
    assert_calls( iv_check = 0 iv_post = 0 iv_commit = 0 iv_rollback = 1 ).
    cl_abap_unit_assert=>assert_true( has_number( '007' ) ).
  ENDMETHOD.
ENDCLASS.
