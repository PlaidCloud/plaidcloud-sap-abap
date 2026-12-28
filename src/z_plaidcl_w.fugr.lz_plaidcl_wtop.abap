FUNCTION-POOL z_plaidcl_w.

*&---------------------------------------------------------------------*
*& Function group Z_PLAIDCL_W: the write role's only entry point,
*& Z_PLAIDCL_W_POST. Own group so the write role is its own S_RFC grant.
*&
*& Design:
*&   lcl_w_sap     the seam: every call that touches SAP (authority checks,
*&                 the BKPF duplicate read, the four standard BAPIs). The
*&                 unit tests (dev/tests, not shipped) subclass it.
*&   lcl_w_poster  the posting logic. Builds a neutral document (name/value
*&                 pairs) and hands it to the seam. No FI structure is
*&                 referenced statically: the seam creates the BAPI
*&                 structures by name at run time, so this group activates
*&                 on a system without finance and fails closed there.
*&   lcl_w_msg     one place for the ZPLAIDCL status and error rows.
*&
*& Never MESSAGE A / popups. Every failure, including a caught exception,
*& is an E row in TB_RETURN: a classic exception or an empty TB_RETURN makes
*& the deployed agent drop or abort the call.
*&---------------------------------------------------------------------*

CONSTANTS gc_w_msgid TYPE sy-msgid VALUE 'ZPLAIDCL'.

* Application log (SLG0 object ZPLAIDCL, subobject POST): one entry per call.
CONSTANTS gc_w_logobj TYPE balobj_d VALUE 'ZPLAIDCL'.
CONSTANTS gc_w_logsub TYPE balsubobj VALUE 'POST'.

* FI tables are read by name so no FI table has to exist at activation.
CONSTANTS gc_w_bkpf  TYPE tabname VALUE 'BKPF'.
CONSTANTS gc_w_t003  TYPE tabname VALUE 'T003'.
CONSTANTS gc_w_t001  TYPE tabname VALUE 'T001'.
CONSTANTS gc_w_tcurx TYPE tabname VALUE 'TCURX'.

TYPES: BEGIN OF ty_w_nv,
         name  TYPE c LENGTH 30,
         value TYPE string,
       END OF ty_w_nv,
       ty_w_nvs TYPE STANDARD TABLE OF ty_w_nv WITH DEFAULT KEY.

TYPES: BEGIN OF ty_w_cond,
         ktosl TYPE c LENGTH 3,
         kschl TYPE c LENGTH 4,
         wmwst TYPE p LENGTH 15 DECIMALS 2,
       END OF ty_w_cond,
       ty_w_conds TYPE STANDARD TABLE OF ty_w_cond WITH DEFAULT KEY,
       ty_w_amts  TYPE STANDARD TABLE OF zplaidcl_w_item_s-amt_doccur WITH DEFAULT KEY.

TYPES: BEGIN OF ty_w_row,
         fields TYPE ty_w_nvs,
       END OF ty_w_row,
       ty_w_rows TYPE STANDARD TABLE OF ty_w_row WITH DEFAULT KEY.

* name = the BAPI table parameter (ACCOUNTGL, CURRENCYAMOUNT, ...)
TYPES: BEGIN OF ty_w_btab,
         name TYPE c LENGTH 30,
         rows TYPE ty_w_rows,
       END OF ty_w_btab,
       ty_w_btabs TYPE STANDARD TABLE OF ty_w_btab WITH DEFAULT KEY.

TYPES: BEGIN OF ty_w_doc,
         header TYPE ty_w_nvs,
         tables TYPE ty_w_btabs,
       END OF ty_w_doc.

TYPES: BEGIN OF ty_w_dup,
         found TYPE abap_bool,
         belnr TYPE c LENGTH 10,
         gjahr TYPE n LENGTH 4,
       END OF ty_w_dup.

TYPES ty_w_objkey TYPE c LENGTH 20.

CLASS lcl_w_msg DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS row
      IMPORTING iv_type       TYPE bapiret2-type
                iv_number     TYPE bapiret2-number
                iv_v1         TYPE clike OPTIONAL
                iv_v2         TYPE clike OPTIONAL
                iv_v3         TYPE clike OPTIONAL
                iv_v4         TYPE clike OPTIONAL
                iv_parameter  TYPE clike OPTIONAL
                iv_field      TYPE clike OPTIONAL
      RETURNING VALUE(rs_row) TYPE bapiret2.
    CLASS-METHODS has_error
      IMPORTING it_return     TYPE bapiret2_t
      RETURNING VALUE(rv_yes) TYPE abap_bool.
ENDCLASS.

CLASS lcl_w_sap DEFINITION.
  PUBLIC SECTION.
    " iv_koart initial: company code and document-type authorization;
    " otherwise the account-type authorization (D, K or S).
    METHODS authorized
      IMPORTING iv_bukrs     TYPE clike
                iv_blart     TYPE clike
                iv_koart     TYPE clike
      RETURNING VALUE(rv_ok) TYPE abap_bool.
    METHODS find_duplicate
      IMPORTING iv_bukrs      TYPE clike
                iv_blart      TYPE clike
                iv_xblnr      TYPE clike
      RETURNING VALUE(rs_dup) TYPE ty_w_dup.
    METHODS check_doc
      IMPORTING is_doc    TYPE ty_w_doc
      CHANGING  ct_return TYPE bapiret2_t.
    METHODS post_doc
      IMPORTING is_doc     TYPE ty_w_doc
      EXPORTING ev_obj_key TYPE ty_w_objkey
      CHANGING  ct_return  TYPE bapiret2_t.
    METHODS commit_doc
      CHANGING ct_return TYPE bapiret2_t.
    " Abap_true only when SAP confirmed the rollback. Anything else leaves a
    " registered posting that the next COMMIT WORK would commit.
    METHODS rollback_doc
      RETURNING VALUE(rv_ok) TYPE abap_bool.
    " The tax code's condition lines (account key, condition type, tax
    " amount) for a net base amount. Empty when the code is unknown or the
    " standard function raises.
    METHODS tax_conditions
      IMPORTING iv_bukrs        TYPE clike
                iv_mwskz        TYPE clike
                iv_waers        TYPE clike
                iv_base         TYPE numeric
      RETURNING VALUE(rt_cond)  TYPE ty_w_conds.
    " Company-code currency (T001-WAERS), initial when the company code is unknown.
    METHODS company_currency
      IMPORTING iv_bukrs        TYPE clike
      RETURNING VALUE(rv_waers) TYPE char5.
    " Decimal places of a currency (TCURX-CURRDEC); 2 when it has no row.
    METHODS currency_decimals
      IMPORTING iv_waers      TYPE clike
      RETURNING VALUE(rv_dec) TYPE i.
    " One application-log entry per call (SLG1, object ZPLAIDCL / POST).
    " Best effort: never raises, never changes the call's outcome. With
    " iv_safe false (the rollback did not complete) it writes nothing: its
    " COMMIT WORK would commit the registered posting.
    METHODS audit_log
      IMPORTING iv_safe    TYPE abap_bool
                iv_user    TYPE syuname
                iv_bukrs   TYPE clike
                iv_xblnr   TYPE clike
                iv_mode    TYPE clike
                iv_outcome TYPE clike
                iv_docno   TYPE clike.
  PRIVATE SECTION.
    METHODS call_bapi
      IMPORTING iv_fm      TYPE string
                is_doc     TYPE ty_w_doc
                iv_post    TYPE abap_bool
      EXPORTING ev_obj_key TYPE ty_w_objkey
      CHANGING  ct_return  TYPE bapiret2_t.
    METHODS struct_for
      IMPORTING iv_table         TYPE clike
      RETURNING VALUE(rv_struct) TYPE string.
    METHODS fill
      IMPORTING it_nv     TYPE ty_w_nvs
                iv_struct TYPE string
      EXPORTING ev_error  TYPE string
      CHANGING  cs_row    TYPE any.
ENDCLASS.

CLASS lcl_w_poster DEFINITION.
  PUBLIC SECTION.
    METHODS constructor
      IMPORTING io_sap TYPE REF TO lcl_w_sap.
    METHODS run
      IMPORTING iv_post     TYPE xfeld
                iv_testmode TYPE xfeld
                iv_user     TYPE syuname
                is_header   TYPE zplaidcl_w_header_s
                it_items    TYPE zplaidcl_w_item_t
                it_tax      TYPE zplaidcl_w_tax_t
                it_wht      TYPE zplaidcl_w_wht_t
      EXPORTING ev_docno    TYPE char10
                ev_ccode    TYPE char4
                ev_year     TYPE numc4
      CHANGING  ct_return   TYPE bapiret2_t.
  PRIVATE SECTION.
    DATA mo_sap TYPE REF TO lcl_w_sap.
    METHODS validate
      IMPORTING is_header TYPE zplaidcl_w_header_s
                it_items  TYPE zplaidcl_w_item_t
      CHANGING  ct_out    TYPE bapiret2_t.
    METHODS authorize
      IMPORTING is_header TYPE zplaidcl_w_header_s
                it_items  TYPE zplaidcl_w_item_t
      CHANGING  ct_out    TYPE bapiret2_t.
    METHODS build_doc
      IMPORTING iv_user       TYPE syuname
                is_header     TYPE zplaidcl_w_header_s
                it_items      TYPE zplaidcl_w_item_t
                it_tax        TYPE zplaidcl_w_tax_t
                it_wht        TYPE zplaidcl_w_wht_t
      EXPORTING es_doc        TYPE ty_w_doc
      CHANGING  ct_out        TYPE bapiret2_t.
    METHODS key_ok
      IMPORTING iv_key       TYPE ty_w_objkey
                is_header    TYPE zplaidcl_w_header_s
      RETURNING VALUE(rv_ok) TYPE abap_bool.
    METHODS roll_back
      RETURNING VALUE(rv_ok) TYPE abap_bool.
    " The document-currency amount to post. A local-currency amount stands
    " in for a missing document-currency one only when the line is in the
    " company-code currency; otherwise ev_error says why it is refused.
    METHODS doc_amount
      IMPORTING iv_what     TYPE string
                iv_doc      TYPE numeric
                iv_loc      TYPE numeric
                iv_currency TYPE clike
                iv_bukrs    TYPE clike
      EXPORTING ev_doc      TYPE zplaidcl_w_item_s-amt_doccur
                ev_company  TYPE char5
                ev_error    TYPE string.
    " One amount per condition line. A single line takes iv_total as sent.
    " Lines that net to zero (reverse charge) each take the magnitude of
    " iv_total with the computed sign; otherwise iv_total is split in
    " proportion to the computed amounts and the last line takes the
    " rounding remainder; the split is rounded to iv_dec decimals.
    METHODS spread
      IMPORTING it_cond        TYPE ty_w_conds
                iv_total       TYPE numeric
                iv_dec         TYPE i
      RETURNING VALUE(rt_amt)  TYPE ty_w_amts.
    METHODS add_nv
      IMPORTING iv_name  TYPE clike
                iv_value TYPE clike
      CHANGING  ct_nv    TYPE ty_w_nvs.
    METHODS add_amt
      IMPORTING iv_name  TYPE clike
                iv_value TYPE numeric
      CHANGING  ct_nv    TYPE ty_w_nvs.
    METHODS add_row
      IMPORTING iv_table TYPE clike
                it_nv    TYPE ty_w_nvs
      CHANGING  cs_doc   TYPE ty_w_doc.
ENDCLASS.
