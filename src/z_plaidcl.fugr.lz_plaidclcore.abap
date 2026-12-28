TYPES ty_plaidcl_stage_hdr TYPE zcl_plaidcl_stage=>ty_plaidcl_stage_hdr.
TYPES ty_plaidcl_stage_ctrl TYPE zcl_plaidcl_stage=>ty_plaidcl_stage_ctrl.
TYPES ty_plaidcl_job_input TYPE zcl_plaidcl_stage=>ty_plaidcl_job_input.
TYPES ty_plaidcl_job_key TYPE zcl_plaidcl_stage=>ty_plaidcl_job_key.

CONSTANTS gc_plaidcl_max_rows TYPE i VALUE 50000.

CLASS lcl_plaidcl_codec DEFINITION FINAL.
  PUBLIC SECTION.
    " Field delimiter |. Escapes: \ -> \\, | -> \|, LF -> \n, CR -> \r,
    " TAB -> \t, U+0000 -> \0. decode_row returns an INITIAL table for a
    " malformed line (dangling or unknown escape).
    " A ROW ALWAYS HAS AT LEAST ONE FIELD: encode_row( [''] ) = `` and
    " decode_row( `` ) = [''], so an empty IT_VALUES is invalid and no
    " caller encodes one.
    " An encoded line never contains LF, CR, TAB or U+0000, so it is safe
    " in JSON and PostgreSQL JSONB. It is NOT necessarily printable: other
    " control characters (U+0001..U+001F, U+007F) pass through unescaped.
    CLASS-METHODS encode_row   IMPORTING it_values TYPE string_table RETURNING VALUE(rv_line)   TYPE string.
    CLASS-METHODS decode_row   IMPORTING iv_line   TYPE string       RETURNING VALUE(rt_values) TYPE string_table.
    CLASS-METHODS encode_token IMPORTING it_parts  TYPE string_table RETURNING VALUE(rv_token)  TYPE string.
    CLASS-METHODS decode_token IMPORTING iv_token  TYPE string       RETURNING VALUE(rt_parts)  TYPE string_table.
ENDCLASS.

CLASS lcl_plaidcl_codec IMPLEMENTATION.
  METHOD encode_row.
    DATA lv_cr  TYPE string.
    DATA lv_sep TYPE string.
    lv_cr = substring( val = cl_abap_char_utilities=>cr_lf len = 1 ).
    LOOP AT it_values INTO DATA(lv_value).
      " Backslash first, so the escapes added below are not re-escaped.
      REPLACE ALL OCCURRENCES OF `\` IN lv_value WITH `\\`.
      REPLACE ALL OCCURRENCES OF `|` IN lv_value WITH `\|`.
      REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>newline IN lv_value WITH `\n`.
      REPLACE ALL OCCURRENCES OF lv_cr IN lv_value WITH `\r`.
      REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>horizontal_tab IN lv_value WITH `\t`.
      REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>minchar IN lv_value WITH `\0`.
      rv_line = rv_line && lv_sep && lv_value.
      lv_sep = `|`.
    ENDLOOP.
  ENDMETHOD.

  METHOD decode_row.
    DATA lv_value TYPE string.
    DATA lv_esc   TYPE string.
    DATA lv_pos   TYPE i.
    DATA lv_hit   TYPE i.
    DATA lv_len   TYPE i.

    lv_len = strlen( iv_line ).
    DO.
      lv_hit = -1.
      IF lv_pos < lv_len.
        lv_hit = find( val = iv_line regex = `[\\|]` off = lv_pos ).
      ENDIF.
      IF lv_hit < 0.
        IF lv_pos < lv_len.
          lv_value = lv_value && substring( val = iv_line off = lv_pos ).
        ENDIF.
        APPEND lv_value TO rt_values.
        RETURN.
      ENDIF.

      lv_value = lv_value && substring( val = iv_line off = lv_pos len = lv_hit - lv_pos ).
      lv_esc = substring( val = iv_line off = lv_hit len = 1 ).
      IF lv_esc = `|`.
        APPEND lv_value TO rt_values.
        CLEAR lv_value.
        lv_pos = lv_hit + 1.
        CONTINUE.
      ENDIF.

      IF lv_hit + 1 >= lv_len.
        CLEAR rt_values.
        RETURN.
      ENDIF.
      lv_esc = substring( val = iv_line off = lv_hit + 1 len = 1 ).
      CASE lv_esc.
        WHEN `\`.
          lv_value = lv_value && `\`.
        WHEN `|`.
          lv_value = lv_value && `|`.
        WHEN `n`.
          lv_value = lv_value && cl_abap_char_utilities=>newline.
        WHEN `r`.
          lv_value = lv_value && substring( val = cl_abap_char_utilities=>cr_lf len = 1 ).
        WHEN `t`.
          lv_value = lv_value && cl_abap_char_utilities=>horizontal_tab.
        WHEN `0`.
          lv_value = lv_value && cl_abap_char_utilities=>minchar.
        WHEN OTHERS.
          CLEAR rt_values.
          RETURN.
      ENDCASE.
      lv_pos = lv_hit + 2.
    ENDDO.
  ENDMETHOD.

  METHOD encode_token.
    rv_token = `K1|` && encode_row( it_parts ).
  ENDMETHOD.

  METHOD decode_token.
    DATA lv_body TYPE string.
    IF strlen( iv_token ) < 3.
      RETURN.
    ENDIF.
    IF substring( val = iv_token len = 3 ) <> `K1|`.
      RETURN.
    ENDIF.
    lv_body = substring( val = iv_token off = 3 ).
    rt_parts = decode_row( lv_body ).
  ENDMETHOD.
ENDCLASS.

CLASS lcl_plaidcl_stage DEFINITION FINAL.
  PUBLIC SECTION.
    " PC_ + 19 hex digits of GENERATE_SEC_RANDOM output = 22 characters,
    " the width of INDX-SRTFD. Initial when the random source fails.
    CLASS-METHODS new_token RETURNING VALUE(rv_token) TYPE string.
    " Exactly the new_token shape. Anything else (longer than 22, trailing
    " blanks, another prefix) would alias or reach a customer INDX record.
    CLASS-METHODS is_token IMPORTING iv_token TYPE string RETURNING VALUE(rv_ok) TYPE abap_bool.
    " Contract 3: text -> the four MESSAGE e001(00) WITH chunks.
    CLASS-METHODS msg_chunks
      IMPORTING iv_text TYPE string
      EXPORTING ev_v1   TYPE symsgv
                ev_v2   TYPE symsgv
                ev_v3   TYPE symsgv
                ev_v4   TYPE symsgv.
    " Stamps ZA-accessed now; B9 measures its TTL from this. Update-only:
    " a ctrl record B9 already reaped is never recreated (that left the
    " token NOT_READY forever). abap_false = the token is gone.
    CLASS-METHODS touch IMPORTING iv_token TYPE string RETURNING VALUE(rv_found) TYPE abap_bool.
    " Text of the message a CALL FUNCTION ... EXCEPTIONS error_message caught.
    CLASS-METHODS message_text RETURNING VALUE(rv_text) TYPE string.
ENDCLASS.

CLASS lcl_plaidcl_stage IMPLEMENTATION.
  METHOD new_token.
    DATA lv_random TYPE xstring.
    DATA lv_hex    TYPE string.
    CALL FUNCTION 'GENERATE_SEC_RANDOM'
      EXPORTING
        length         = 10
      IMPORTING
        random         = lv_random
      EXCEPTIONS
        invalid_length = 1
        no_memory      = 2
        internal_error = 3
        error_message  = 4
        OTHERS         = 5.
    IF sy-subrc <> 0 OR xstrlen( lv_random ) < 10.
      RETURN.
    ENDIF.
    lv_hex = |{ lv_random }|.
    rv_token = `PC_` && substring( val = lv_hex len = 19 ).
  ENDMETHOD.

  METHOD is_token.
    rv_ok = xsdbool( matches( val = iv_token regex = `PC_[0-9A-F]{19}` ) ).
  ENDMETHOD.

  METHOD msg_chunks.
    " MESSAGE ... WITH drops each variable's trailing blanks, so a chunk never
    " ends on a blank: the blanks open the next chunk, where they survive.
    DATA lv_rest  TYPE string.
    DATA lv_len   TYPE i.
    DATA lv_chunk TYPE symsgv.
    CLEAR: ev_v1, ev_v2, ev_v3, ev_v4.
    lv_rest = iv_text.
    DO 4 TIMES.
      DATA(lv_part) = sy-index.
      lv_len = nmin( val1 = strlen( lv_rest ) val2 = 50 ).
      WHILE lv_len > 1 AND lv_len < strlen( lv_rest ) AND substring( val = lv_rest off = lv_len - 1 len = 1 ) = ` `.
        lv_len = lv_len - 1.
      ENDWHILE.
      lv_chunk = substring( val = lv_rest len = lv_len ).
      CASE lv_part.
        WHEN 1. ev_v1 = lv_chunk.
        WHEN 2. ev_v2 = lv_chunk.
        WHEN 3. ev_v3 = lv_chunk.
        WHEN 4. ev_v4 = lv_chunk.
      ENDCASE.
      lv_rest = substring( val = lv_rest off = lv_len ).
    ENDDO.
  ENDMETHOD.

  METHOD touch.
    DATA ls_ctrl TYPE ty_plaidcl_stage_ctrl.
    DATA lv_id   TYPE indx-srtfd.
    lv_id = iv_token.
    IMPORT ctrl = ls_ctrl FROM DATABASE indx(za) ID lv_id.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.
    GET TIME STAMP FIELD ls_ctrl-accessed.
    EXPORT ctrl = ls_ctrl TO DATABASE indx(za) ID lv_id.
    rv_found = abap_true.
  ENDMETHOD.

  METHOD message_text.
    MESSAGE ID sy-msgid TYPE 'I' NUMBER sy-msgno WITH sy-msgv1 sy-msgv2 sy-msgv3 sy-msgv4 INTO rv_text.
  ENDMETHOD.
ENDCLASS.
