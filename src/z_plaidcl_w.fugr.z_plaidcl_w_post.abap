FUNCTION z_plaidcl_w_post.
*"----------------------------------------------------------------------
*"*"Local Interface:
*"  IMPORTING
*"     VALUE(IW_POST) TYPE  XFELD OPTIONAL
*"     VALUE(IW_TESTMODE) TYPE  XFELD OPTIONAL
*"     VALUE(IWA_HEADER) TYPE  ZPLAIDCL_W_HEADER_S OPTIONAL
*"  EXPORTING
*"     VALUE(EW_DOCNO) TYPE  CHAR10
*"     VALUE(EW_CCODE) TYPE  CHAR4
*"     VALUE(EW_YEAR) TYPE  NUMC4
*"  CHANGING
*"     VALUE(TB_ITEMS) TYPE  ZPLAIDCL_W_ITEM_T OPTIONAL
*"     VALUE(TB_TAXNETAMT) TYPE  ZPLAIDCL_W_TAX_T OPTIONAL
*"     VALUE(TB_WTAX) TYPE  ZPLAIDCL_W_WHT_T OPTIONAL
*"     VALUE(TB_RETURN) TYPE  BAPIRET2_T OPTIONAL
*"----------------------------------------------------------------------

  " Checks by default. Posts and commits only for IW_POST = 'X' with
  " IW_TESTMODE not 'X'. No classic EXCEPTIONS: every failure is an E row in
  " TB_RETURN and the last row is always one ZPLAIDCL status row, because the
  " deployed agent drops a call that returns no row.
  DATA lo_sap    TYPE REF TO lcl_w_sap.
  DATA lo_poster TYPE REF TO lcl_w_poster.

  CREATE OBJECT lo_sap.
  CREATE OBJECT lo_poster
    EXPORTING
      io_sap = lo_sap.

  lo_poster->run( EXPORTING iv_post     = iw_post
                            iv_testmode = iw_testmode
                            iv_user     = sy-uname
                            is_header   = iwa_header
                            it_items    = tb_items
                            it_tax      = tb_taxnetamt
                            it_wht      = tb_wtax
                  IMPORTING ev_docno    = ew_docno
                            ev_ccode    = ew_ccode
                            ev_year     = ew_year
                  CHANGING  ct_return   = tb_return ).

ENDFUNCTION.
