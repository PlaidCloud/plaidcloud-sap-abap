*&---------------------------------------------------------------------*
*& ABAP Unit tests for function group Z_PLAIDCL (the read group). DEV ONLY:
*& this file is not part of src/ and never ships. dev/make-test-tree.sh
*& copies src/ to a scratch tree and adds this file as include
*& LZ_PLAIDCLT99; pull that tree into a dev package, activate, and run the
*& tests (SE80 > Function Group Z_PLAIDCL > Run as unit test).
*&
*& Carried from the 1.0.0 release, where each class sat in the include of
*& the function module it tests. The classes under test now live in
*& LZ_PLAIDCLCORE, LZ_PLAIDCLB5C, LZ_PLAIDCLB7C and LZ_PLAIDCLB14C or still
*& in their function module's include; all are visible from here.
*&
*& Tests marked _live read the dictionary of the system they run on; they
*& report at level tolerable (a warning) when the system lacks the kind of
*& table they need.
*&---------------------------------------------------------------------*

*&---------------------------------------------------------------------*
*& LZ_PLAIDCLTOP codec, token, chunker
*&---------------------------------------------------------------------*
CLASS ltcl_plaidcl_top DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS check_row
      IMPORTING iv_name TYPE string it_fields TYPE string_table iv_row TYPE string.
    METHODS check_bad_row
      IMPORTING iv_name TYPE string iv_row TYPE string.
    METHODS check_token
      IMPORTING iv_name TYPE string it_parts TYPE string_table iv_token TYPE string.
    METHODS check_bad_token
      IMPORTING iv_name TYPE string iv_token TYPE string.
    METHODS codec_round_trip FOR TESTING.
    METHODS codec_vectors FOR TESTING.
    METHODS new_tokens_distinct FOR TESTING.
    " msg_chunks, then MESSAGE e001(00) (text &1&2&3&4) as the FMs raise it:
    " each chunk loses its trailing blanks there.
    METHODS rejoin_chunks
      IMPORTING iv_text        TYPE string
      RETURNING VALUE(rv_text) TYPE string.
    METHODS chunks_keep_boundary_blanks FOR TESTING.
    METHODS chunks_short_text FOR TESTING.
    METHODS chunks_empty_text FOR TESTING.
    METHODS chunks_long_blank_run FOR TESTING.
ENDCLASS.

CLASS ltcl_plaidcl_top IMPLEMENTATION.
  METHOD check_row.
    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_codec=>encode_row( it_fields ) exp = iv_row
      msg = |encode_row vector { iv_name }| ).
    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_codec=>decode_row( iv_row ) exp = it_fields
      msg = |decode_row vector { iv_name }| ).
  ENDMETHOD.

  METHOD check_bad_row.
    DATA lt_empty TYPE string_table.
    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_codec=>decode_row( iv_row ) exp = lt_empty
      msg = |decode_row vector { iv_name } must decode to an initial table| ).
  ENDMETHOD.

  METHOD check_token.
    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_codec=>encode_token( it_parts ) exp = iv_token
      msg = |encode_token vector { iv_name }| ).
    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_codec=>decode_token( iv_token ) exp = it_parts
      msg = |decode_token vector { iv_name }| ).
  ENDMETHOD.

  METHOD check_bad_token.
    DATA lt_empty TYPE string_table.
    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_codec=>decode_token( iv_token ) exp = lt_empty
      msg = |decode_token vector { iv_name } must decode to an initial table| ).
  ENDMETHOD.

  METHOD codec_round_trip.
    DATA lt_values TYPE string_table.
    DATA lv_cr     TYPE string.
    lv_cr = substring( val = cl_abap_char_utilities=>cr_lf len = 1 ).

    APPEND `back\slash` TO lt_values.
    APPEND `pi|pe` TO lt_values.
    APPEND `line` && cl_abap_char_utilities=>newline && `feed` TO lt_values.
    APPEND `carriage` && lv_cr && `return` TO lt_values.
    APPEND `tab` && cl_abap_char_utilities=>horizontal_tab && `stop` TO lt_values.
    APPEND `nul` && cl_abap_char_utilities=>minchar && `char` TO lt_values.
    APPEND `` TO lt_values.
    APPEND `\n` TO lt_values.
    APPEND `\` TO lt_values.
    APPEND `|` TO lt_values.
    APPEND `` TO lt_values.

    DATA(lv_line) = lcl_plaidcl_codec=>encode_row( lt_values ).

    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_codec=>decode_row( lv_line ) exp = lt_values
      msg = 'decode_row( encode_row( x ) ) must equal x, trailing empty field included' ).
    cl_abap_unit_assert=>assert_equals( act = find( val = lv_line sub = cl_abap_char_utilities=>newline ) exp = -1
      msg = 'encoded line must not contain LF' ).
    cl_abap_unit_assert=>assert_equals( act = find( val = lv_line sub = lv_cr ) exp = -1
      msg = 'encoded line must not contain CR' ).
    cl_abap_unit_assert=>assert_equals( act = find( val = lv_line sub = cl_abap_char_utilities=>horizontal_tab ) exp = -1
      msg = 'encoded line must not contain TAB' ).
    cl_abap_unit_assert=>assert_equals( act = find( val = lv_line sub = cl_abap_char_utilities=>minchar ) exp = -1
      msg = 'encoded line must not contain U+0000' ).
  ENDMETHOD.

  " Mirrors test/codec_vectors.json vector for vector, in file order. Change
  " both together: the plaid/plaidlink codecs assert the same file.
  METHOD codec_vectors.
    DATA lt_list TYPE string_table.
    DATA lv_cr   TYPE string.
    DATA lv_ctl  TYPE string.
    lv_cr = substring( val = cl_abap_char_utilities=>cr_lf len = 1 ).

    CLEAR lt_list.
    APPEND `MARA` TO lt_list.
    APPEND `100` TO lt_list.
    APPEND `EUR` TO lt_list.
    check_row( iv_name = `plain` it_fields = lt_list iv_row = `MARA|100|EUR` ).
    CLEAR lt_list.
    APPEND `a\b` TO lt_list.
    check_row( iv_name = `backslash` it_fields = lt_list iv_row = `a\\b` ).
    CLEAR lt_list.
    APPEND `a|b` TO lt_list.
    check_row( iv_name = `pipe` it_fields = lt_list iv_row = `a\|b` ).
    CLEAR lt_list.
    APPEND `line1` && cl_abap_char_utilities=>newline && `line2` TO lt_list.
    check_row( iv_name = `lf` it_fields = lt_list iv_row = `line1\nline2` ).
    CLEAR lt_list.
    APPEND `a` && lv_cr && `b` TO lt_list.
    check_row( iv_name = `cr` it_fields = lt_list iv_row = `a\rb` ).
    CLEAR lt_list.
    APPEND `a` && cl_abap_char_utilities=>horizontal_tab && `b` TO lt_list.
    check_row( iv_name = `tab` it_fields = lt_list iv_row = `a\tb` ).
    CLEAR lt_list.
    APPEND `a` && cl_abap_char_utilities=>minchar && `b` TO lt_list.
    check_row( iv_name = `nul` it_fields = lt_list iv_row = `a\0b` ).
    CLEAR lt_list.
    APPEND `\|` && cl_abap_char_utilities=>newline && lv_cr && cl_abap_char_utilities=>horizontal_tab && cl_abap_char_utilities=>minchar TO lt_list.
    check_row( iv_name = `all_escapes_in_one_field` it_fields = lt_list iv_row = `\\\|\n\r\t\0` ).
    CLEAR lt_list.
    APPEND `\n` TO lt_list.
    APPEND `\0` TO lt_list.
    check_row( iv_name = `escape_lookalike` it_fields = lt_list iv_row = `\\n|\\0` ).
    CLEAR lt_list.
    APPEND `a` TO lt_list.
    APPEND `` TO lt_list.
    APPEND `b` TO lt_list.
    check_row( iv_name = `empty_middle_field` it_fields = lt_list iv_row = `a||b` ).
    CLEAR lt_list.
    APPEND `a` TO lt_list.
    APPEND `` TO lt_list.
    check_row( iv_name = `trailing_empty_field` it_fields = lt_list iv_row = `a|` ).
    CLEAR lt_list.
    APPEND `` TO lt_list.
    APPEND `` TO lt_list.
    APPEND `` TO lt_list.
    check_row( iv_name = `all_empty_fields` it_fields = lt_list iv_row = `||` ).
    CLEAR lt_list.
    APPEND `` TO lt_list.
    check_row( iv_name = `single_empty_field` it_fields = lt_list iv_row = `` ).
    CLEAR lt_list.
    APPEND `\` TO lt_list.
    check_row( iv_name = `lone_backslash` it_fields = lt_list iv_row = `\\` ).
    CLEAR lt_list.
    APPEND `abc\` TO lt_list.
    APPEND `d` TO lt_list.
    check_row( iv_name = `ends_with_backslash` it_fields = lt_list iv_row = `abc\\|d` ).
    CLEAR lt_list.
    APPEND `|` TO lt_list.
    check_row( iv_name = `just_pipe` it_fields = lt_list iv_row = `\|` ).
    CLEAR lt_list.
    APPEND `|` TO lt_list.
    APPEND `` TO lt_list.
    check_row( iv_name = `pipe_then_empty` it_fields = lt_list iv_row = `\||` ).
    CLEAR lt_list.
    APPEND `Müller` TO lt_list.
    APPEND `東京` TO lt_list.
    APPEND `€5` TO lt_list.
    check_row( iv_name = `multibyte` it_fields = lt_list iv_row = `Müller|東京|€5` ).
    CLEAR lt_list.
    APPEND ` a ` TO lt_list.
    APPEND ` ` TO lt_list.
    check_row( iv_name = `spaces_preserved` it_fields = lt_list iv_row = ` a | ` ).
    CLEAR lt_list.
    lv_ctl = `a` && cl_abap_conv_in_ce=>uccp( '0001' ) && `b` && cl_abap_conv_in_ce=>uccp( '001F' ) && `c`.
    APPEND lv_ctl TO lt_list.
    check_row( iv_name = `control_char_passthrough` it_fields = lt_list iv_row = lv_ctl ).
    check_bad_row( iv_name = `dangling_escape` iv_row = `abc\` ).
    check_bad_row( iv_name = `unknown_escape` iv_row = `a\xb` ).
    check_bad_row( iv_name = `escaped_n_uppercase` iv_row = `a\N` ).
    CLEAR lt_list.
    APPEND `MARA` TO lt_list.
    APPEND `2` TO lt_list.
    APPEND `100|A` TO lt_list.
    check_token( iv_name = `token_keyset_three_parts` it_parts = lt_list iv_token = `K1|MARA|2|100\|A` ).
    CLEAR lt_list.
    APPEND `DD03L` TO lt_list.
    APPEND `` TO lt_list.
    check_token( iv_name = `token_trailing_empty_part` it_parts = lt_list iv_token = `K1|DD03L|` ).
    CLEAR lt_list.
    APPEND `` TO lt_list.
    check_token( iv_name = `token_single_empty_part` it_parts = lt_list iv_token = `K1|` ).
    CLEAR lt_list.
    APPEND `a\b` TO lt_list.
    APPEND `x` && cl_abap_char_utilities=>newline && `y` TO lt_list.
    check_token( iv_name = `token_escaped_parts` it_parts = lt_list iv_token = `K1|a\\b|x\ny` ).
    check_bad_token( iv_name = `token_empty` iv_token = `` ).
    check_bad_token( iv_name = `token_too_short` iv_token = `K1` ).
    check_bad_token( iv_name = `token_wrong_version` iv_token = `K2|MARA` ).
    check_bad_token( iv_name = `token_lowercase_prefix` iv_token = `k1|MARA` ).
    check_bad_token( iv_name = `token_no_prefix` iv_token = `MARA|1` ).
    check_bad_token( iv_name = `token_dangling_escape` iv_token = `K1|MARA\` ).
    check_bad_token( iv_name = `token_unknown_escape` iv_token = `K1|a\x` ).
  ENDMETHOD.

  METHOD new_tokens_distinct.
    DATA lt_tokens TYPE string_table.
    DATA lv_token  TYPE string.

    DO 1000 TIMES.
      lv_token = lcl_plaidcl_stage=>new_token( ).
      cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_stage=>is_token( lv_token ) exp = abap_true
        msg = |new_token must produce PC_ + 19 hex, got [{ lv_token }]| ).
      APPEND lv_token TO lt_tokens.
    ENDDO.
    SORT lt_tokens.
    DELETE ADJACENT DUPLICATES FROM lt_tokens.
    cl_abap_unit_assert=>assert_equals( act = lines( lt_tokens ) exp = 1000
      msg = '1000 generated tokens must all be distinct' ).

    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_stage=>is_token( lv_token && `0` ) exp = abap_false
      msg = 'a 23-character token must be refused' ).
    cl_abap_unit_assert=>assert_equals( act = lcl_plaidcl_stage=>is_token( `ZZCUSTOMER` ) exp = abap_false
      msg = 'a non-PC_ id must be refused' ).
  ENDMETHOD.

  METHOD rejoin_chunks.
    DATA lv_v1 TYPE symsgv.
    DATA lv_v2 TYPE symsgv.
    DATA lv_v3 TYPE symsgv.
    DATA lv_v4 TYPE symsgv.
    lcl_plaidcl_stage=>msg_chunks( EXPORTING iv_text = iv_text
                                   IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    MESSAGE e001(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 INTO rv_text.
  ENDMETHOD.

  METHOD chunks_keep_boundary_blanks.
    " Blanks at positions 50 and 100: a chunker cutting every 50 characters
    " ends chunks 1 and 2 on them, and MESSAGE drops both.
    DATA(lv_text) = |{ repeat( val = `A` occ = 49 ) } { repeat( val = `B` occ = 49 ) } { repeat( val = `C` occ = 20 ) }|.
    cl_abap_unit_assert=>assert_equals( act = strlen( lv_text ) exp = 120 msg = 'test setup: text length' ).
    cl_abap_unit_assert=>assert_equals( act = rejoin_chunks( lv_text ) exp = lv_text
                                        msg = 'blanks at 50/100-character boundaries were lost' ).
  ENDMETHOD.

  METHOD chunks_short_text.
    DATA lv_v1 TYPE symsgv.
    DATA lv_v2 TYPE symsgv.
    DATA lv_v3 TYPE symsgv.
    DATA lv_v4 TYPE symsgv.
    DATA(lv_text) = ` Table SPFLI: not authorized`.
    lcl_plaidcl_stage=>msg_chunks( EXPORTING iv_text = lv_text
                                   IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    cl_abap_unit_assert=>assert_equals( act = |{ lv_v1 }| exp = lv_text msg = 'short text must be chunk 1 whole' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v2 msg = 'chunk 2' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v3 msg = 'chunk 3' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v4 msg = 'chunk 4' ).
    cl_abap_unit_assert=>assert_equals( act = rejoin_chunks( lv_text ) exp = lv_text msg = 'short text rejoined' ).
  ENDMETHOD.

  METHOD chunks_empty_text.
    DATA lv_v1 TYPE symsgv VALUE 'stale'.
    DATA lv_v2 TYPE symsgv VALUE 'stale'.
    DATA lv_v3 TYPE symsgv VALUE 'stale'.
    DATA lv_v4 TYPE symsgv VALUE 'stale'.
    lcl_plaidcl_stage=>msg_chunks( EXPORTING iv_text = ``
                                   IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    cl_abap_unit_assert=>assert_initial( act = lv_v1 msg = 'chunk 1' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v2 msg = 'chunk 2' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v3 msg = 'chunk 3' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v4 msg = 'chunk 4' ).
    cl_abap_unit_assert=>assert_initial( act = rejoin_chunks( `` ) msg = 'empty text rejoined' ).
  ENDMETHOD.

  METHOD chunks_long_blank_run.
    " Pins a known limit. A blank run that fills a whole chunk cannot be
    " carried: a chunk of blanks is empty after MESSAGE. msg_chunks then
    " spends one blank per remaining chunk and the text after the run is
    " lost. A cut-every-50 chunker would deliver the X in chunk 3 instead.
    DATA lv_v1 TYPE symsgv.
    DATA lv_v2 TYPE symsgv.
    DATA lv_v3 TYPE symsgv.
    DATA lv_v4 TYPE symsgv.
    DATA(lv_head) = repeat( val = `A` occ = 49 ).
    DATA(lv_text) = |{ lv_head }{ repeat( val = ` ` occ = 60 ) }X|.
    lcl_plaidcl_stage=>msg_chunks( EXPORTING iv_text = lv_text
                                   IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).
    cl_abap_unit_assert=>assert_equals( act = |{ lv_v1 }| exp = lv_head msg = 'chunk 1' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v2 msg = 'chunk 2' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v3 msg = 'chunk 3' ).
    cl_abap_unit_assert=>assert_initial( act = lv_v4 msg = 'chunk 4' ).
    cl_abap_unit_assert=>assert_equals( act = rejoin_chunks( lv_text ) exp = lv_head msg = 'rejoined text' ).
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& Z_PLAIDCL_B1_CAPABILITIES
*&---------------------------------------------------------------------*
CLASS ltcl_b1fm_codec DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS readable_flag_is_x_or_empty FOR TESTING.
ENDCLASS.

CLASS ltcl_b1fm_codec IMPLEMENTATION.
  METHOD readable_flag_is_x_or_empty.
    DATA(lv_row_true)  = lcl_plaidcl_codec=>encode_row( VALUE string_table( ( `DD02L` ) ( `X` ) ) ).
    DATA(lv_row_false) = lcl_plaidcl_codec=>encode_row( VALUE string_table( ( `ZZZPLAIDCLNOPE` ) ( `` ) ) ).

    cl_abap_unit_assert=>assert_equals( act = lv_row_true exp = `DD02L|X` msg = |row: [{ lv_row_true }]| ).
    cl_abap_unit_assert=>assert_equals( act = lv_row_false exp = `ZZZPLAIDCLNOPE|` msg = |row: [{ lv_row_false }]| ).

    DATA(lt_decoded_false) = lcl_plaidcl_codec=>decode_row( lv_row_false ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_decoded_false ) exp = 2
      msg = |decode must still yield 2 fields for an empty READABLE: [{ lv_row_false }]| ).
    cl_abap_unit_assert=>assert_equals( act = lt_decoded_false[ 2 ] exp = ``
      msg = |CT1: a false READABLE flag must decode to an EMPTY string, never a single space: [{ lv_row_false }]| ).
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& Z_PLAIDCL_B2_CATTABLE
*&---------------------------------------------------------------------*
CLASS ltcl_b2fm_codec DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS rank_note_pipe_bslash_rtrip FOR TESTING.
ENDCLASS.

CLASS ltcl_b2fm_codec IMPLEMENTATION.
  METHOD rank_note_pipe_bslash_rtrip.
    DATA(ls_result) = VALUE ty_b2_classification(
      tabname   = 'ZTEST'
      found     = abap_true
      tabclass  = 'TRANSP'
      classify  = 'CURSOR_NATIVE'
      has_stats = abap_true
      rank_note = `DD09L present: LOIO|L, path C:\temp\x` ).

    DATA(lv_row) = lcl_plaidcl_codec=>encode_row( VALUE string_table(
      ( |{ ls_result-tabname }| )
      ( CONV string( ls_result-found ) )
      ( |{ ls_result-tabclass }| )
      ( |{ ls_result-classify }| )
      ( CONV string( ls_result-has_stats ) )
      ( |{ ls_result-rank_note }| ) ) ).
    DATA(lt_decoded) = lcl_plaidcl_codec=>decode_row( lv_row ).

    cl_abap_unit_assert=>assert_equals( act = lines( lt_decoded ) exp = 6
      msg = |field count must stay 6 despite embedded \| and \\ in RANK_NOTE: [{ lv_row }]| ).
    cl_abap_unit_assert=>assert_equals( act = lt_decoded[ 6 ] exp = ls_result-rank_note
      msg = |RANK_NOTE must round-trip exactly, pipe and backslash included: [{ lv_row }]| ).
    cl_abap_unit_assert=>assert_equals( act = lt_decoded[ 1 ] exp = ls_result-tabname
      msg = |TABNAME must not have absorbed part of RANK_NOTE: [{ lv_row }]| ).
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& Z_PLAIDCL_B3_CATALOG_QUERY
*&---------------------------------------------------------------------*
CLASS ltcl_b3fm_codec DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS title_pipe_backslash_roundtrip FOR TESTING.
ENDCLASS.

CLASS ltcl_b3fm_codec IMPLEMENTATION.
  METHOD title_pipe_backslash_roundtrip.
    DATA(lv_title) = `Sales | Region report, path C:\reports\q1`.

    DATA(lv_row) = lcl_plaidcl_codec=>encode_row( VALUE string_table(
      ( `STANDARD` )
      ( `/SAPQUERY/BC` )
      ( `Q_TEST` )
      ( `NOT_GENERATED` )
      ( `NOT_GENERATED` )
      ( `0` )
      ( `0` )
      ( |{ lv_title }| ) ) ).
    DATA(lt_decoded) = lcl_plaidcl_codec=>decode_row( lv_row ).

    cl_abap_unit_assert=>assert_equals( act = lines( lt_decoded ) exp = 8
      msg = |field count must stay 8 despite embedded \| and \\ in TITLE: [{ lv_row }]| ).
    cl_abap_unit_assert=>assert_equals( act = lt_decoded[ 8 ] exp = lv_title
      msg = |TITLE must round-trip exactly, pipe and backslash included: [{ lv_row }]| ).
    cl_abap_unit_assert=>assert_equals( act = lt_decoded[ 2 ] exp = `/SAPQUERY/BC`
      msg = |USERGROUP must not have absorbed part of TITLE: [{ lv_row }]| ).
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& S3 regression, pinned at the unit level: on THIS trial Q_DR_V_01 is
*& already generated, so a live test (r_b3_resolve_status_truth in
*& z_plaidcl_verify_b1b4.abap) only ever exercises PV_PROGRAM_EXISTS=
*& abap_true. This pins the polarity of the "never generate" decision
*& itself in both states, so it stays caught even while the false branch
*& is unreachable live. It does NOT prove RESOLVE_QUERY still calls this
*& method instead of falling through to a generate call -- that half is
*& only provable live, by r_b3_resolve_status_truth's own S3 assertion,
*& once (or if) an ungenerated query becomes available on this trial.
*& Local class logic only -- no RFC, genuinely HARMLESS.
*&---------------------------------------------------------------------*
CLASS ltcl_b3fm_not_generated DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS missing_prog_not_generated FOR TESTING.
    METHODS existing_prog_is_generated FOR TESTING.
ENDCLASS.

CLASS ltcl_b3fm_not_generated IMPLEMENTATION.
  METHOD missing_prog_not_generated.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>is_not_generated( abap_false )
      exp = abap_true
      msg = 'a program absent from TRDIR must classify NOT_GENERATED' ).
  ENDMETHOD.

  METHOD existing_prog_is_generated.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>is_not_generated( abap_true )
      exp = abap_false
      msg = 'a program present in TRDIR must NOT classify NOT_GENERATED' ).
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& Pre-merge blocker regression: EXTRACT_STRUCT_NAME pinned directly
*& over a synthetic multi-include source -- no live query needed.
*& Reverting the line anchor (APPEND ... TO lt_tables_new. matching
*& again), the *DAT restriction (a non-DAT include's TABLES statement
*& winning), or the captured-character restriction all fail one of
*& these. Local class logic only -- no RFC, genuinely HARMLESS.
*&---------------------------------------------------------------------*
CLASS ltcl_b3fm_struct_name DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS append_to_tables_var_no_match FOR TESTING.
    METHODS plain_tables_in_dat_include FOR TESTING.
    METHODS chained_tables_in_dat_include FOR TESTING.
    METHODS ignores_tables_outside_dat FOR TESTING.
ENDCLASS.

CLASS ltcl_b3fm_struct_name IMPLEMENTATION.
  METHOD append_to_tables_var_no_match.
    " Coordinator's own example: a variable NAMED lt_tables_new must
    " never be misread as a TABLES statement target.
    DATA(lt_src) = VALUE ty_b7_src_lines(
      ( incl = '/1BCDWB/IQG000000000001DAT' line = 1 code = `APPEND x TO lt_tables_new.` ) ).
    cl_abap_unit_assert=>assert_initial(
      act = lcl_b3_query_catalog=>extract_struct_name( lt_src )
      msg = 'APPEND ... TO lt_tables_new. must never match as a TABLES statement' ).
  ENDMETHOD.

  METHOD plain_tables_in_dat_include.
    DATA(lt_src) = VALUE ty_b7_src_lines(
      ( incl = '/1BCDWB/IQG000000000001DAT' line = 1 code = `  TABLES /SAPQUERY/TA00.` ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>extract_struct_name( lt_src )
      exp = `/SAPQUERY/TA00`
      msg = 'leading blanks then plain TABLES <s>. must match' ).
  ENDMETHOD.

  METHOD chained_tables_in_dat_include.
    DATA(lt_src) = VALUE ty_b7_src_lines(
      ( incl = '/1BCDWB/IQG000000000001DAT' line = 1 code = `TABLES: SFLIGHT.` ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>extract_struct_name( lt_src )
      exp = `SFLIGHT`
      msg = 'chained TABLES: <s>. must still match' ).
  ENDMETHOD.

  METHOD ignores_tables_outside_dat.
    " Multi-TABLES pin: a non-DAT include's own TABLES statement (main-
    " program boilerplate, or an InfoSet join table) must be ignored even
    " though it is scanned FIRST, in favor of the real one in the *DAT
    " include that appears later.
    DATA(lt_src) = VALUE ty_b7_src_lines(
      ( incl = 'AQZZSAPQUERYBCQ_DR_V_01=====' line = 1 code = `TABLES: SSCRFIELDS.` )
      ( incl = '/1BCDWB/IQG000000000001DAT'   line = 1 code = `  TABLES /SAPQUERY/TA00.` ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>extract_struct_name( lt_src )
      exp = `/SAPQUERY/TA00`
      msg = 'a TABLES statement outside a *DAT include must never win over the real one' ).
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& Pre-merge blocker regression: BUILD_FIELD_OPTIONS pinned directly --
*& no live RFC_READ_TABLE call needed. Proves the active-version filter
*& and the .INCLUDE/.APPEND exclusion are BOTH present, and that no row
*& violates RFC_READ_TABLE's own 72-character-per-row OPTIONS limit.
*& Local class logic only -- no RFC, genuinely HARMLESS.
*&---------------------------------------------------------------------*
CLASS ltcl_b3fm_options DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS filters_active_and_markers FOR TESTING.
    METHODS rows_fit_72_char_limit FOR TESTING.
ENDCLASS.

CLASS ltcl_b3fm_options IMPLEMENTATION.
  METHOD filters_active_and_markers.
    DATA(lv_where) = concat_lines_of( table = lcl_b3_query_catalog=>build_field_options( `/SAPQUERY/TA00` ) ).
    cl_abap_unit_assert=>assert_char_cp( act = lv_where exp = `*TABNAME = '/SAPQUERY/TA00'*`
      msg = |WHERE must filter on TABNAME: [{ lv_where }]| ).
    cl_abap_unit_assert=>assert_char_cp( act = lv_where exp = `*AS4LOCAL = 'A'*`
      msg = |WHERE must filter to the active version: [{ lv_where }]| ).
    cl_abap_unit_assert=>assert_char_cp( act = lv_where exp = `*AS4VERS = '0000'*`
      msg = |WHERE must filter to version 0000: [{ lv_where }]| ).
    cl_abap_unit_assert=>assert_char_cp( act = lv_where exp = |*FIELDNAME NOT LIKE '.%'*|
      msg = |WHERE must exclude .INCLUDE/.APPEND marker rows: [{ lv_where }]| ).
  ENDMETHOD.

  METHOD rows_fit_72_char_limit.
    " A namespaced structure name near DDIC's practical maximum, so this
    " catches a future TABNAME row growing past RFC_READ_TABLE's own
    " 72-char-per-OPTIONS-row limit, not just today's short test names.
    DATA(lt_options) = lcl_b3_query_catalog=>build_field_options( `/PLAIDCLOUD_NS/A_FAIRLY_LONG_STRUCTURE_NAME` ).
    LOOP AT lt_options INTO DATA(ls_option).
      cl_abap_unit_assert=>assert_true( act = xsdbool( strlen( ls_option-text ) <= 72 )
        msg = |OPTIONS row exceeds RFC_READ_TABLE's 72-char limit: [{ ls_option-text }]| ).
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& R3 finding 2 / R4 regression: DECIDE_FIELD_CNT pinned directly, with
*& stubbed inputs -- no live 200+-field DDIC structure and no live
*& unresolved-STRUCT query needed. Reverting any branch of the fix
*& (e.g. back to "IF sy-subrc = 0. field_cnt = lines(...). ENDIF." with
*& no cap/failure/unresolved handling) fails one of these. Local class
*& logic only -- no RFC, genuinely HARMLESS.
*&---------------------------------------------------------------------*
CLASS ltcl_b3fm_field_cnt DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS read_failure_is_unknown FOR TESTING.
    METHODS exact_page_boundary_is_unknown FOR TESTING.
    METHODS under_page_is_real_count FOR TESTING.
    METHODS unresolved_struct_is_unknown FOR TESTING.
ENDCLASS.

CLASS ltcl_b3fm_field_cnt IMPLEMENTATION.
  METHOD read_failure_is_unknown.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>decide_field_cnt( pv_struct_resolved = abap_true pv_subrc = 7 pv_rows_read = 0 )
      exp = -1
      msg = 'a failed DD03L read must report -1 (unknown), never 0 fields' ).
  ENDMETHOD.

  METHOD exact_page_boundary_is_unknown.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>decide_field_cnt( pv_struct_resolved = abap_true pv_subrc = 0 pv_rows_read = 200 )
      exp = -1
      msg = 'hitting ROWCOUNT=200 exactly must report -1 (unknown), never the truncated 200' ).
  ENDMETHOD.

  METHOD under_page_is_real_count.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>decide_field_cnt( pv_struct_resolved = abap_true pv_subrc = 0 pv_rows_read = 47 )
      exp = 47
      msg = 'a read that stayed under the page must still report its real count' ).
  ENDMETHOD.

  METHOD unresolved_struct_is_unknown.
    " R4: NAME_RESOLUTION_FAILED / NOT_GENERATED / NOT_AUTHORIZED /
    " SOURCE_UNREADABLE / STRUCT_NOT_FOUND all route through this one
    " call with PV_STRUCT_RESOLVED=abap_false -- pinning it here catches
    " a revert to a fabricated 0 default without needing a live query in
    " any of those five states.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b3_query_catalog=>decide_field_cnt( pv_struct_resolved = abap_false )
      exp = -1
      msg = 'an unresolved STRUCT must report -1 (unknown), never a fabricated 0' ).
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*& Z_PLAIDCL_B5_READ_TABLE
*&---------------------------------------------------------------------*
CLASS ltcl_b5 DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS:
      rejects_injection_identifier FOR TESTING,
      rejects_unknown_operator FOR TESTING,
      where_escapes_quotes FOR TESTING RAISING lcx_b5,
      predicate_value_with_pipe FOR TESTING RAISING lcx_b5,
      token_round_trips_hard_values FOR TESTING RAISING lcx_b5,
      token_refuses_swapped_keys FOR TESTING RAISING lcx_b5,
      token_refuses_other_fprint FOR TESTING RAISING lcx_b5,
      token_refuses_other_table FOR TESTING RAISING lcx_b5,
      token_refuses_garbage FOR TESTING,
      token_refuses_other_client FOR TESTING,
      token_is_jsonb_safe FOR TESTING RAISING lcx_b5,
      fingerprint_tracks_inputs FOR TESTING RAISING lcx_b5,
      terms_composite_key FOR TESTING,
      negative_packed_leading_minus FOR TESTING,
      keys_exact_any_order FOR TESTING RAISING lcx_b5,
      keys_refuse_superset FOR TESTING,
      keys_refuse_missing FOR TESTING,
      keys_refuse_client_column FOR TESTING,
      keys_refuse_other_clnt FOR TESTING,
      identifier_namespace_syntax FOR TESTING RAISING lcx_b5,
      where_namespaced_field FOR TESTING RAISING lcx_b5,
      where_select_options FOR TESTING RAISING lcx_b5,
      like_pattern_escapes FOR TESTING,
      identifier_length_limit FOR TESTING RAISING lcx_b5,
      keys_pool_wrong_order_refused FOR TESTING,
      keys_pool_superset_refused FOR TESTING,
      keys_pool_pk_order_ok FOR TESTING RAISING lcx_b5,
      keys_view_any_order_ok FOR TESTING RAISING lcx_b5,
      nonkey_predicate_refused_live FOR TESTING,
      key_predicate_passes_live FOR TESTING.

    " First active POOL or CLUSTER table with a primary key beyond the
    " client column and a non-key column; ev_found stays false on a system
    " that has none (S/4HANA converted most of them).
    METHODS find_pool_table
      EXPORTING ev_found  TYPE abap_bool
                ev_table  TYPE tabname
                et_keys   TYPE string_table
                ev_nonkey TYPE string.

    METHODS expect_refusal
      IMPORTING iv_token TYPE string
                iv_table TYPE string
                it_keys  TYPE string_table
                iv_fp    TYPE string.

    " MANDT (client) MATNR WERKS key; ERDAT is a non-key, nullable column.
    METHODS client_table
      RETURNING VALUE(rt_cols) TYPE dfies_table.

    METHODS expect_key_refusal
      IMPORTING it_keys   TYPE string_table
                it_cols   TYPE dfies_table
                iv_clidep TYPE abap_bool DEFAULT abap_true
                iv_tabclass TYPE tabclass DEFAULT 'TRANSP'
                iv_code   TYPE string
                iv_text   TYPE string.
ENDCLASS.

CLASS ltcl_b5 IMPLEMENTATION.

  METHOD rejects_injection_identifier.
    TRY.
        lcl_b5_sql=>check_identifier( iv_name = `TABNAME; DROP TABLE X` iv_code = `INVALID_FIELD` ).
        cl_abap_unit_assert=>fail( msg = 'injection-shaped identifier was accepted' ).
      CATCH lcx_b5 INTO DATA(lx).
        cl_abap_unit_assert=>assert_equals( act = lx->code exp = `INVALID_FIELD` ).
    ENDTRY.
  ENDMETHOD.

  METHOD rejects_unknown_operator.
    " Malformed rows of either shape, each refused as INVALID_PREDICATE.
    DATA(lt_bad) = VALUE string_table(
      ( `TABNAME|DROP|x` )       " legacy row, unknown operator
      ( `TABNAME|BT|x` )         " legacy row cannot carry BT
      ( `TABNAME|X|EQ|x|` )      " SIGN not I/E
      ( `TABNAME|I|DROP|x|` )    " unknown OPTION
      ( `TABNAME|I|BT|x|` )      " BT without HIGH
      ( `TABNAME|E|NB|x|` )      " NB without HIGH
      ( `TABNAME|I|EQ|x|y` )     " EQ with HIGH
      ( `TABNAME|I|CP|x*|y` )    " CP with HIGH
      ( `TABNAME|I|EQ|x` )       " 4 fields
      ( `TABNAME|I|EQ|x|y|z` ) ) " 6 fields
      .
    LOOP AT lt_bad INTO DATA(lv_bad).
      TRY.
          lcl_b5_predicate=>to_where( lcl_b5_predicate=>decode( VALUE #( ( lv_bad ) ) ) ).
          cl_abap_unit_assert=>fail( msg = |predicate [{ lv_bad }] was accepted| ).
        CATCH lcx_b5 INTO DATA(lx).
          cl_abap_unit_assert=>assert_equals( act = lx->code exp = `INVALID_PREDICATE` msg = lv_bad ).
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD where_escapes_quotes.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_predicate=>to_where( VALUE #( ( fieldname = `TABNAME` sign = `I` option = `EQ` low = `O'BRIEN` )
                                                 ( fieldname = `FIELDNAME` sign = `I` option = `NE` low = `` ) ) )
      exp = `TABNAME = 'O''BRIEN' AND FIELDNAME <> ' '` ).
  ENDMETHOD.

  METHOD predicate_value_with_pipe.
    DATA(lt_preds) = lcl_b5_predicate=>decode( VALUE #(
      ( lcl_plaidcl_codec=>encode_row( VALUE #( ( `name` ) ( `eq` ) ( `A|B\C` ) ) ) )
      ( lcl_plaidcl_codec=>encode_row( VALUE #( ( `name` ) ( `e` ) ( `bt` ) ( `A|B` ) ( `C\D` ) ) ) ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_preds
      exp = VALUE ty_b5_predicates( ( fieldname = `NAME` option = `EQ` low = `A|B\C` )
                                    ( fieldname = `NAME` sign = `E` option = `BT` low = `A|B` high = `C\D` ) ) ).
    " Legacy rows on one field stay ANDed (a range); 5-field includes are ORed.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_predicate=>to_where( lcl_b5_predicate=>decode( VALUE #(
              ( `TABNAME|GE|DD0` ) ( `TABNAME|LT|DD1` ) ( `TABNAME|I|EQ|X1|` ) ( `TABNAME|I|EQ|X2|` ) ) ) )
      exp = `TABNAME >= 'DD0' AND TABNAME < 'DD1' AND ( TABNAME = 'X1' OR TABNAME = 'X2' )` ).
  ENDMETHOD.

  METHOD token_round_trips_hard_values.
    DATA(lt_keys) = VALUE string_table( ( `NAME` ) ( `NUMB` ) ( `TYPE` ) ).
    DATA(lt_values) = VALUE string_table( ( |A\|B\\C\nD\r\t| ) ( `0001` ) ( `` ) ).
    DATA(lv_token) = lcl_b5_keyset=>encode_token( iv_table = `TVARVC` it_keys = lt_keys
                                                  iv_fingerprint = `FP` it_values = lt_values ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_keyset=>decode_token( iv_token = lv_token iv_table = `TVARVC`
                                         it_keys = lt_keys iv_fingerprint = `FP` )
      exp = lt_values ).
  ENDMETHOD.

  METHOD token_refuses_swapped_keys.
    DATA(lv_token) = lcl_b5_keyset=>encode_token(
      iv_table = `DD03L` it_keys = VALUE #( ( `TABNAME` ) ( `FIELDNAME` ) )
      iv_fingerprint = `FP` it_values = VALUE #( ( `DD02L` ) ( `AS4DATE` ) ) ).
    expect_refusal( iv_token = lv_token iv_table = `DD03L`
                    it_keys = VALUE #( ( `FIELDNAME` ) ( `TABNAME` ) ) iv_fp = `FP` ).
  ENDMETHOD.

  METHOD token_refuses_other_fprint.
    DATA(lt_keys) = VALUE string_table( ( `TABNAME` ) ).
    DATA(lv_token) = lcl_b5_keyset=>encode_token( iv_table = `DD02L` it_keys = lt_keys
                                                  iv_fingerprint = `FP1` it_values = VALUE #( ( `X` ) ) ).
    expect_refusal( iv_token = lv_token iv_table = `DD02L` it_keys = lt_keys iv_fp = `FP2` ).
  ENDMETHOD.

  METHOD token_refuses_other_table.
    DATA(lt_keys) = VALUE string_table( ( `TABNAME` ) ).
    DATA(lv_token) = lcl_b5_keyset=>encode_token( iv_table = `DD02L` it_keys = lt_keys
                                                  iv_fingerprint = `FP` it_values = VALUE #( ( `X` ) ) ).
    expect_refusal( iv_token = lv_token iv_table = `DD03L` it_keys = lt_keys iv_fp = `FP` ).
  ENDMETHOD.

  METHOD token_refuses_garbage.
    expect_refusal( iv_token = `not-a-real-token` iv_table = `DD02L`
                    it_keys = VALUE #( ( `TABNAME` ) ) iv_fp = `FP` ).
  ENDMETHOD.

  METHOD token_refuses_other_client.
    " One client exists on A4H: edit the client/system part of a real token.
    DATA(lt_keys) = VALUE string_table( ( `TABNAME` ) ).
    DATA(lv_token) = lcl_b5_keyset=>encode_token( iv_table = `DD02L` it_keys = lt_keys
                                                  iv_fingerprint = `FP` it_values = VALUE #( ( `X` ) ) ).
    DATA(lt_parts) = lcl_plaidcl_codec=>decode_token( lv_token ).
    cl_abap_unit_assert=>assert_equals( act = lt_parts[ 2 ] exp = |{ sy-mandt }| msg = 'token client part' ).
    cl_abap_unit_assert=>assert_equals( act = lt_parts[ 3 ] exp = |{ sy-sysid }| msg = 'token system part' ).

    DATA(lt_client) = lt_parts.
    DATA(lv_client) = COND string( WHEN sy-mandt = '999' THEN `998` ELSE `999` ).
    MODIFY lt_client FROM lv_client INDEX 2.
    expect_refusal( iv_token = lcl_plaidcl_codec=>encode_token( lt_client )
                    iv_table = `DD02L` it_keys = lt_keys iv_fp = `FP` ).

    DATA(lt_system) = lt_parts.
    DATA(lv_system) = COND string( WHEN sy-sysid = 'ZZZ' THEN `ZZY` ELSE `ZZZ` ).
    MODIFY lt_system FROM lv_system INDEX 3.
    expect_refusal( iv_token = lcl_plaidcl_codec=>encode_token( lt_system )
                    iv_table = `DD02L` it_keys = lt_keys iv_fp = `FP` ).
  ENDMETHOD.

  METHOD token_is_jsonb_safe.
    " The platform stores the token in a JSONB column, which rejects only
    " U+0000. U+0001..U+001F other than TAB/LF/CR pass the codec
    " unescaped, so the token is JSONB-safe, not printable.
    DATA(lv_nul) = |{ cl_abap_char_utilities=>minchar }|.
    DATA(lt_keys) = VALUE string_table( ( `NAME` ) ( `TYPE` ) ).
    DATA(lt_values) = VALUE string_table(
      ( |A{ lv_nul }B\nC{ cl_abap_conv_in_ce=>uccp( '0001' ) }\t\r| ) ( `` ) ).
    DATA(lv_token) = lcl_b5_keyset=>encode_token( iv_table = `TVARVC` it_keys = lt_keys
                                                  iv_fingerprint = `FP` it_values = lt_values ).

    DATA(lv_len) = strlen( lv_token ).
    DO lv_len TIMES.
      DATA(lv_at) = sy-index - 1.
      cl_abap_unit_assert=>assert_differs(
        act = substring( val = lv_token off = lv_at len = 1 ) exp = lv_nul
        msg = |token has U+0000 at offset { lv_at }| ).
    ENDDO.
    cl_abap_unit_assert=>assert_not_initial( act = lcl_plaidcl_codec=>decode_token( lv_token )
                                             msg = 'token does not decode' ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_keyset=>decode_token( iv_token = lv_token iv_table = `TVARVC`
                                         it_keys = lt_keys iv_fingerprint = `FP` )
      exp = lt_values msg = 'token values do not round-trip' ).
  ENDMETHOD.

  METHOD fingerprint_tracks_inputs.
    DATA(lt_fields) = VALUE string_table( ( `NAME` ) ( `LOW` ) ).
    DATA(lt_preds) = VALUE string_table( ( `NAME|GE|Z` ) ).
    DATA(lv_base) = lcl_b5_keyset=>fingerprint( it_fields = lt_fields it_preds = lt_preds ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_keyset=>fingerprint( it_fields = lt_fields it_preds = lt_preds ) exp = lv_base ).
    cl_abap_unit_assert=>assert_differs(
      act = lcl_b5_keyset=>fingerprint( it_fields = VALUE #( ( `NAME` ) ) it_preds = lt_preds )
      exp = lv_base msg = 'changed IT_FIELDS kept the fingerprint' ).
    cl_abap_unit_assert=>assert_differs(
      act = lcl_b5_keyset=>fingerprint( it_fields = lt_fields
                                        it_preds = VALUE #( ( `NAME|GE|Y` ) ) )
      exp = lv_base msg = 'changed IT_PREDICATES kept the fingerprint' ).
  ENDMETHOD.

  METHOD terms_composite_key.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_keyset=>build_terms( it_keys   = VALUE #( ( `TABNAME` ) ( `FIELDNAME` ) )
                                        it_values = VALUE #( ( `DD02L` ) ( `` ) ) )
      exp = VALUE string_table( ( `TABNAME > 'DD02L'` )
                                ( `TABNAME = 'DD02L' AND FIELDNAME > ' '` ) ) ).
  ENDMETHOD.

  METHOD negative_packed_leading_minus.
    DATA lv_amount TYPE p LENGTH 8 DECIMALS 2 VALUE '-1000.00'.
    DATA lv_count TYPE i VALUE -5.
    DATA lv_text TYPE c LENGTH 10 VALUE 'ABC-'.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_reader=>to_text( iv_value = lv_amount iv_numeric = abap_true ) exp = `-1000.00` ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_reader=>to_text( iv_value = lv_count iv_numeric = abap_true ) exp = `-5` ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_reader=>to_text( iv_value = lv_text iv_numeric = abap_false ) exp = `ABC-` ).
  ENDMETHOD.

  METHOD keys_exact_any_order.
    lcl_b5_metadata=>check_keys( it_keys = VALUE #( ( `WERKS` ) ( `MATNR` ) ) it_cols = client_table( )
                                 iv_clidep = abap_true iv_tabclass = 'TRANSP' iv_table = `ZT` ).
  ENDMETHOD.

  METHOD keys_refuse_superset.
    " The D1 case: ERDAT, a nullable non-key column, would drop NULL rows.
    expect_key_refusal( it_keys = VALUE #( ( `ERDAT` ) ( `MATNR` ) ( `WERKS` ) ) it_cols = client_table( )
                        iv_code = `INVALID_KEY_FIELDS` iv_text = `*Missing:.*Extra: ERDAT*` ).
  ENDMETHOD.

  METHOD keys_refuse_missing.
    expect_key_refusal( it_keys = VALUE #( ( `ERDAT` ) ( `MATNR` ) ) it_cols = client_table( )
                        iv_code = `KEY_NOT_UNIQUE` iv_text = `*Missing: WERKS*Extra: ERDAT*` ).
  ENDMETHOD.

  METHOD keys_refuse_client_column.
    expect_key_refusal( it_keys = VALUE #( ( `MANDT` ) ( `MATNR` ) ( `WERKS` ) ) it_cols = client_table( )
                        iv_code = `INVALID_KEY_FIELDS` iv_text = `*MANDT*CLNT*` ).
  ENDMETHOD.

  METHOD keys_refuse_other_clnt.
    " Client-independent table: its CLNT key column is data, not the logon
    " client, and cannot be told apart from it.
    expect_key_refusal( it_keys = VALUE #( ( `MATNR` ) ( `WERKS` ) ) it_cols = client_table( )
                        iv_clidep = abap_false iv_code = `INVALID_KEY_FIELDS` iv_text = `*MANDT is CLNT*` ).
  ENDMETHOD.

  METHOD identifier_namespace_syntax.
    LOOP AT VALUE string_table( ( `FIELD` ) ( `/PLAIDCL/FIELD` ) ( `/1BCDWB/F_1` ) ) INTO DATA(lv_ok).
      lcl_b5_sql=>check_identifier( iv_name = lv_ok iv_code = `INVALID_FIELD` iv_allow_ns = abap_true ).
    ENDLOOP.
    LOOP AT VALUE string_table( ( `/NS/` ) ( `NS/FIELD` ) ( `/NS//FIELD` ) ( `/NS/FIELD/X` ) ( `//FIELD` )
                                ( `/NS/FIELD; DROP` ) ( `/N S/FIELD` ) ( `/NS/1FIELD` ) ( |FIELD\n| ) ) INTO DATA(lv_bad).
      TRY.
          lcl_b5_sql=>check_identifier( iv_name = lv_bad iv_code = `INVALID_FIELD` iv_allow_ns = abap_true ).
          cl_abap_unit_assert=>fail( msg = |identifier [{ lv_bad }] was accepted| ).
        CATCH lcx_b5 INTO DATA(lx).
          cl_abap_unit_assert=>assert_equals( act = lx->code exp = `INVALID_FIELD` ).
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD identifier_length_limit.
    DATA(lv_30)   = repeat( val = `A` occ = 30 ).
    DATA(lv_ns30) = |/PLAIDCL/{ repeat( val = `A` occ = 21 ) }|.
    lcl_b5_sql=>check_identifier( iv_name = lv_30 iv_code = `INVALID_FIELD` ).
    lcl_b5_sql=>check_identifier( iv_name = lv_30 iv_code = `INVALID_FIELD` iv_allow_ns = abap_true ).
    lcl_b5_sql=>check_identifier( iv_name = lv_ns30 iv_code = `INVALID_FIELD` iv_allow_ns = abap_true ).

    LOOP AT VALUE string_table( ( |{ lv_30 }A| ) ( |{ lv_ns30 }A| ) ) INTO DATA(lv_long).
      DO 2 TIMES.
        DATA(lv_ns) = xsdbool( sy-index = 2 ).
        TRY.
            lcl_b5_sql=>check_identifier( iv_name = lv_long iv_code = `INVALID_FIELD` iv_allow_ns = lv_ns ).
            cl_abap_unit_assert=>fail( msg = |{ strlen( lv_long ) }-character [{ lv_long }] accepted, allow_ns [{ lv_ns }]| ).
          CATCH lcx_b5 INTO DATA(lx).
            cl_abap_unit_assert=>assert_equals( act = lx->code exp = `INVALID_FIELD` msg = lx->msg ).
        ENDTRY.
      ENDDO.
    ENDLOOP.
  ENDMETHOD.

  METHOD where_namespaced_field.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_predicate=>to_where( VALUE #( ( fieldname = `/PLAIDCL/F` sign = `I` option = `EQ` low = `x` ) ) )
      exp = `/PLAIDCL/F = 'x'` ).
  ENDMETHOD.

  METHOD where_select_options.
    " Includes of one field are ORed in parentheses, excludes ANDed as the
    " complementary option, fields ANDed in first-appearance order.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_b5_predicate=>to_where( lcl_b5_predicate=>decode( VALUE #(
              ( `BUKRS|I|EQ|1000|` ) ( `GJAHR|I|GE|2020|` ) ( `BUKRS|I|EQ|2000|` )
              ( `BUKRS|E|BT|1500|1999` ) ( `NAME|E|CP|A*|` ) ) ) )
      exp = `( BUKRS = '1000' OR BUKRS = '2000' ) AND BUKRS NOT BETWEEN '1500' AND '1999' AND ` &&
            `GJAHR >= '2020' AND NAME NOT LIKE 'A%' ESCAPE '#'` ).
    DATA(lt_single) = VALUE string_table(
      ( `X|E|EQ|a|` ) ( `X|E|NE|a|` ) ( `X|E|GT|a|` ) ( `X|E|GE|a|` ) ( `X|E|LT|a|` ) ( `X|E|LE|a|` )
      ( `X|I|NB|a|b` ) ( `X|E|NB|a|b` ) ( `X|I|NP|a+|` ) ( `X|E|NP|a+|` ) ( `X|I|CP|O'B*|` ) ).
    DATA(lt_expected) = VALUE string_table(
      ( `X <> 'a'` ) ( `X = 'a'` ) ( `X <= 'a'` ) ( `X < 'a'` ) ( `X >= 'a'` ) ( `X > 'a'` )
      ( `X NOT BETWEEN 'a' AND 'b'` ) ( `X BETWEEN 'a' AND 'b'` )
      ( `X NOT LIKE 'a_' ESCAPE '#'` ) ( `X LIKE 'a_' ESCAPE '#'` ) ( `X LIKE 'O''B%' ESCAPE '#'` ) ).
    LOOP AT lt_single INTO DATA(lv_row).
      DATA(lv_index) = sy-tabix.
      cl_abap_unit_assert=>assert_equals(
        act = lcl_b5_predicate=>to_where( lcl_b5_predicate=>decode( VALUE #( ( lv_row ) ) ) )
        exp = lt_expected[ lv_index ]
        msg = lv_row ).
    ENDLOOP.
  ENDMETHOD.

  METHOD like_pattern_escapes.
    " SAP * + become % _; a literal % _ # is escaped with #; SAP's #x is x.
    cl_abap_unit_assert=>assert_equals( act = lcl_b5_predicate=>like_pattern( `50%_off*` ) exp = `50#%#_off%` ).
    cl_abap_unit_assert=>assert_equals( act = lcl_b5_predicate=>like_pattern( `a+#*b#+` ) exp = `a_*b+` ).
    cl_abap_unit_assert=>assert_equals( act = lcl_b5_predicate=>like_pattern( `#%#_##` ) exp = `#%#_##` ).
    cl_abap_unit_assert=>assert_equals( act = lcl_b5_predicate=>like_pattern( `x#` ) exp = `x##` ).
    cl_abap_unit_assert=>assert_equals( act = lcl_b5_predicate=>like_pattern( `a b` ) exp = `a b` ).
  ENDMETHOD.

  METHOD keys_pool_wrong_order_refused.
    " client_table's primary key is MATNR, WERKS. A POOL or CLUSTER table
    " is read ORDER BY PRIMARY KEY, so the keyset order must be that order.
    expect_key_refusal( it_keys = VALUE #( ( `WERKS` ) ( `MATNR` ) ) it_cols = client_table( )
                        iv_tabclass = 'POOL' iv_code = `INVALID_KEY_FIELDS`
                        iv_text = `*TABCLASS POOL*primary key order*` ).
    expect_key_refusal( it_keys = VALUE #( ( `WERKS` ) ( `MATNR` ) ) it_cols = client_table( )
                        iv_tabclass = 'CLUSTER' iv_code = `INVALID_KEY_FIELDS`
                        iv_text = `*TABCLASS CLUSTER*primary key order*` ).
  ENDMETHOD.

  METHOD keys_pool_superset_refused.
    " The exact-key rule still applies first on a pool table.
    expect_key_refusal( it_keys = VALUE #( ( `ERDAT` ) ( `MATNR` ) ( `WERKS` ) ) it_cols = client_table( )
                        iv_tabclass = 'POOL' iv_code = `INVALID_KEY_FIELDS`
                        iv_text = `*Missing:.*Extra: ERDAT*` ).
  ENDMETHOD.

  METHOD keys_pool_pk_order_ok.
    lcl_b5_metadata=>check_keys( it_keys = VALUE #( ( `MATNR` ) ( `WERKS` ) ) it_cols = client_table( )
                                 iv_clidep = abap_true iv_tabclass = 'POOL' iv_table = `ZT` ).
    lcl_b5_metadata=>check_keys( it_keys = VALUE #( ( `MATNR` ) ( `WERKS` ) ) it_cols = client_table( )
                                 iv_clidep = abap_true iv_tabclass = 'CLUSTER' iv_table = `ZT` ).
  ENDMETHOD.

  METHOD keys_view_any_order_ok.
    " Only POOL and CLUSTER need the dictionary order; a view or a
    " transparent table keeps the any-order rule.
    lcl_b5_metadata=>check_keys( it_keys = VALUE #( ( `WERKS` ) ( `MATNR` ) ) it_cols = client_table( )
                                 iv_clidep = abap_true iv_tabclass = 'VIEW' iv_table = `ZT` ).
  ENDMETHOD.

  METHOD find_pool_table.
    DATA lv_local TYPE dd02l-as4local VALUE 'A'.
    DATA lv_vers  TYPE dd02l-as4vers  VALUE '0000'.

    SELECT tabname FROM dd02l
      WHERE ( tabclass = 'POOL' OR tabclass = 'CLUSTER' )
        AND as4local = @lv_local AND as4vers = @lv_vers
      ORDER BY tabname
      INTO TABLE @DATA(lt_tables)
      UP TO 50 ROWS.
    LOOP AT lt_tables INTO DATA(ls_table).
      SELECT fieldname, keyflag, datatype FROM dd03l
        WHERE tabname = @ls_table-tabname AND as4local = @lv_local AND as4vers = @lv_vers
        ORDER BY position
        INTO TABLE @DATA(lt_cols).
      CLEAR: et_keys, ev_nonkey.
      LOOP AT lt_cols INTO DATA(ls_col) WHERE fieldname NP '.*'.
        IF ls_col-keyflag = abap_true.
          IF ls_col-datatype <> 'CLNT'.
            APPEND CONV string( ls_col-fieldname ) TO et_keys.
          ENDIF.
        ELSEIF ev_nonkey IS INITIAL.
          ev_nonkey = ls_col-fieldname.
        ENDIF.
      ENDLOOP.
      IF et_keys IS NOT INITIAL AND ev_nonkey IS NOT INITIAL.
        ev_found = abap_true.
        ev_table = ls_table-tabname.
        RETURN.
      ENDIF.
    ENDLOOP.
    CLEAR: et_keys, ev_nonkey.
  ENDMETHOD.

  METHOD nonkey_predicate_refused_live.
    find_pool_table( IMPORTING ev_found = DATA(lv_found) ev_table = DATA(lv_table)
                               et_keys = DATA(lt_keys) ev_nonkey = DATA(lv_nonkey) ).
    cl_abap_unit_assert=>assert_true( act = lv_found level = if_aunit_constants=>tolerable
      msg = 'no POOL or CLUSTER table on this system: the non-key predicate refusal is untested here' ).
    IF lv_found = abap_false.
      RETURN.
    ENDIF.

    DATA(ls_run) = lcl_b5_orchestrator=>run(
      iv_tabname    = lv_table
      it_key_fields = lt_keys
      it_fields     = lt_keys
      it_predicates = VALUE #( ( lcl_plaidcl_codec=>encode_row( VALUE #( ( lv_nonkey ) ( `I` ) ( `EQ` ) ( `X` ) ( `` ) ) ) ) )
      iv_rowcount   = 1
      iv_cont_state = ``
      iv_meta_only  = abap_false ).
    DATA(lv_text) = |{ ls_run-msgv1 }{ ls_run-msgv2 }{ ls_run-msgv3 }{ ls_run-msgv4 }|.
    cl_abap_unit_assert=>assert_equals( act = ls_run-error_code exp = `INVALID_PREDICATE`
      msg = |{ lv_table } non-key { lv_nonkey }: { lv_text }| ).
    cl_abap_unit_assert=>assert_char_cp( act = lv_text exp = '*is not a primary key field*'
      msg = |refusal must say why: [{ lv_text }]| ).
  ENDMETHOD.

  METHOD key_predicate_passes_live.
    find_pool_table( IMPORTING ev_found = DATA(lv_found) ev_table = DATA(lv_table)
                               et_keys = DATA(lt_keys) ev_nonkey = DATA(lv_nonkey) ).
    cl_abap_unit_assert=>assert_true( act = lv_found level = if_aunit_constants=>tolerable
      msg = 'no POOL or CLUSTER table on this system: the key predicate path is untested here' ).
    IF lv_found = abap_false.
      RETURN.
    ENDIF.

    DATA(ls_run) = lcl_b5_orchestrator=>run(
      iv_tabname    = lv_table
      it_key_fields = lt_keys
      it_fields     = lt_keys
      it_predicates = VALUE #( ( lcl_plaidcl_codec=>encode_row( VALUE #( ( lt_keys[ 1 ] ) ( `I` ) ( `GE` ) ( `` ) ( `` ) ) ) ) )
      iv_rowcount   = 1
      iv_cont_state = ``
      iv_meta_only  = abap_false ).
    cl_abap_unit_assert=>assert_initial( act = ls_run-error_code
      msg = |{ lv_table } key predicate on { lt_keys[ 1 ] }: { ls_run-error_code } { ls_run-msgv1 }{ ls_run-msgv2 }| ).
  ENDMETHOD.

  METHOD client_table.
    rt_cols = VALUE #( ( fieldname = 'MANDT' keyflag = 'X' datatype = 'CLNT' )
                       ( fieldname = 'MATNR' keyflag = 'X' datatype = 'CHAR' )
                       ( fieldname = 'WERKS' keyflag = 'X' datatype = 'CHAR' )
                       ( fieldname = 'ERDAT' keyflag = ' ' datatype = 'DATS' ) ).
  ENDMETHOD.

  METHOD expect_key_refusal.
    TRY.
        lcl_b5_metadata=>check_keys( it_keys = it_keys it_cols = it_cols iv_clidep = iv_clidep
                                     iv_tabclass = iv_tabclass iv_table = `ZT` ).
        cl_abap_unit_assert=>fail( msg = |keys { concat_lines_of( table = it_keys sep = `,` ) } accepted| ).
      CATCH lcx_b5 INTO DATA(lx).
        cl_abap_unit_assert=>assert_equals( act = lx->code exp = iv_code msg = lx->msg ).
        cl_abap_unit_assert=>assert_char_cp( act = lx->msg exp = iv_text ).
    ENDTRY.
  ENDMETHOD.

  METHOD expect_refusal.
    TRY.
        lcl_b5_keyset=>decode_token( iv_token = iv_token iv_table = iv_table
                                     it_keys = it_keys iv_fingerprint = iv_fp ).
        cl_abap_unit_assert=>fail( msg = |token accepted for table { iv_table }| ).
      CATCH lcx_b5 INTO DATA(lx).
        cl_abap_unit_assert=>assert_equals( act = lx->code exp = `INVALID_CONT_STATE` ).
    ENDTRY.
  ENDMETHOD.

ENDCLASS.

*&---------------------------------------------------------------------*
*& Z_PLAIDCL_B6_QUERY_WORKER
*&---------------------------------------------------------------------*
CLASS ltcl_b6_pairing DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS pair_within_its_list          FOR TESTING.
    METHODS duplicate_flpos_left_unpaired FOR TESTING.
    METHODS conflicting_partner_unpaired  FOR TESTING.
ENDCLASS.

CLASS ltcl_b6_pairing IMPLEMENTATION.

  " BT/D1's shape (FPAIRS 0006/0007), plus a T01 list reusing positions 6
  " and 7: only the requested list's columns count.
  METHOD pair_within_its_list.
    DATA(lt_pairs) = lcl_b6_query=>pair_references(
      it_fpairs  = VALUE #( ( index_a = '0006' index_u = '0007' ) )
      it_ldesc   = VALUE #( ( lid = 'G00' flpos = '0005' fnameint = 'SPFLI-CITYTO' )
                            ( lid = 'G00' flpos = '0006' fnameint = 'SFLIGHT-PAYMENTSUM' fcur = 'F' )
                            ( lid = 'G00' flpos = '0007' fnameint = 'SFLIGHT-CURRENCY-0106' fcur = 'W' )
                            ( lid = 'T01' flpos = '0006' fnameint = 'T01-SFLIGHT-PAYMENTSUM' fcur = 'F' )
                            ( lid = 'T01' flpos = '0007' fnameint = 'T01-SFLIGHT-CURRENCY' fcur = 'W' ) )
      iv_list_id = CONV #( 'G00' ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_pairs
      exp = VALUE ty_b6_pairs( ( column = `SFLIGHT-PAYMENTSUM` ref = `SFLIGHT-CURRENCY-0106` ) )
      msg = 'G00 PAYMENTSUM pairs with the G00 column at FLPOS 7 only' ).
  ENDMETHOD.

  " A multi-line list whose second line reuses positions 6 and 7. The
  " last-match-wins pairing gave SBOOK-LOCCURAM -> SBOOK-FORCURKEY and
  " SBOOK-FORCURAM -> SBOOK-FORCURKEY; neither position names one column.
  METHOD duplicate_flpos_left_unpaired.
    DATA(lt_pairs) = lcl_b6_query=>pair_references(
      it_fpairs  = VALUE #( ( index_a = '0006' index_u = '0007' )
                            ( index_a = '0009' index_u = '0007' ) )
      it_ldesc   = VALUE #( ( lid = 'G00' flpos = '0006' fnameint = 'SFLIGHT-PAYMENTSUM' fcur = 'F' )
                            ( lid = 'G00' flpos = '0007' fnameint = 'SFLIGHT-CURRENCY' fcur = 'W' )
                            ( lid = 'G00' flpos = '0006' fnameint = 'SBOOK-LOCCURAM' fcur = 'F' )
                            ( lid = 'G00' flpos = '0007' fnameint = 'SBOOK-FORCURKEY' fcur = 'W' )
                            ( lid = 'G00' flpos = '0009' fnameint = 'SBOOK-FORCURAM' fcur = 'F' ) )
      iv_list_id = CONV #( 'G00' ) ).
    cl_abap_unit_assert=>assert_initial( act = lt_pairs msg = 'an FLPOS shared by two columns must pair nothing' ).
  ENDMETHOD.

  METHOD conflicting_partner_unpaired.
    DATA(lt_pairs) = lcl_b6_query=>pair_references(
      it_fpairs  = VALUE #( ( index_a = '0006' index_u = '0007' )
                            ( index_a = '0006' index_u = '0008' ) )
      it_ldesc   = VALUE #( ( lid = 'G00' flpos = '0006' fnameint = 'SFLIGHT-PAYMENTSUM' fcur = 'F' )
                            ( lid = 'G00' flpos = '0007' fnameint = 'SFLIGHT-CURRENCY' fcur = 'W' )
                            ( lid = 'G00' flpos = '0008' fnameint = 'SCARR-CURRCODE' fcur = 'W' ) )
      iv_list_id = CONV #( 'G00' ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_pairs
      exp = VALUE ty_b6_pairs( ( column = `SFLIGHT-PAYMENTSUM` ) )
      msg = 'two FPAIRS partners for one column must leave REF_COLUMN empty' ).
  ENDMETHOD.

ENDCLASS.

*&---------------------------------------------------------------------*
*& Z_PLAIDCL_B6_SELSCREEN
*&---------------------------------------------------------------------*
CLASS ltcl_b6_selscreen DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS obligatory_and_rollname  FOR TESTING.
    METHODS parameter_without_ddic   FOR TESTING.
    METHODS dot_text_takes_ddic_text FOR TESTING.
ENDCLASS.

CLASS ltcl_b6_selscreen IMPLEMENTATION.

  METHOD obligatory_and_rollname.
    DATA(lt_parts) = lcl_plaidcl_codec=>decode_row( lcl_b6_query=>selection_field_row(
      VALUE #( kind = 'S' spname = 'S_X' obligatory = 'X' fname = 'SPFLI-CARRID'
               ftext = 'Air|line' type = 'C' length = '003' ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_parts
      exp = VALUE string_table( ( `S_X` ) ( `S` ) ( `X` ) ( `S_CARR_ID` ) ( `Air|line` ) ( `` ) ( `C` ) ( `3` ) ) ).
  ENDMETHOD.

  METHOD parameter_without_ddic.
    DATA(lt_parts) = lcl_plaidcl_codec=>decode_row( lcl_b6_query=>selection_field_row(
      VALUE #( kind = 'P' spname = 'PA_CANC' ftext = 'Also display' type = 'C' length = '001' che_rad = 'C' ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lt_parts
      exp = VALUE string_table( ( `PA_CANC` ) ( `P` ) ( `` ) ( `` ) ( `Also display` )
                                ( `Query parameter without a DDIC reference. Checkbox.` ) ( `C` ) ( `1` ) ) ).
    lt_parts = lcl_plaidcl_codec=>decode_row( lcl_b6_query=>selection_field_row(
      VALUE #( kind = 'S' spname = 'SP$00001' fname = 'ZZ_NO_SUCH_TABLE-NOFIELD' ftext = '.' type = 'C' length = '003' ) ) ).
    cl_abap_unit_assert=>assert_equals( act = lt_parts[ 4 ] exp = `` ).
    cl_abap_unit_assert=>assert_equals( act = lt_parts[ 5 ] exp = `` ).
    cl_abap_unit_assert=>assert_equals( act = lt_parts[ 6 ] exp = `InfoSet field [ZZ_NO_SUCH_TABLE-NOFIELD] has no DDIC data element.` ).
  ENDMETHOD.

  METHOD dot_text_takes_ddic_text.
    SELECT SINGLE scrtext_m FROM dd04t INTO @DATA(lv_expected)
      WHERE rollname = 'S_CARR_ID' AND ddlanguage = @sy-langu AND as4local = 'A'.
    DATA(lt_parts) = lcl_plaidcl_codec=>decode_row( lcl_b6_query=>selection_field_row(
      VALUE #( kind = 'S' spname = 'CARRID' fname = 'SPFLI-CARRID' ftext = '.' type = 'C' length = '003' ) ) ).
    cl_abap_unit_assert=>assert_not_initial( act = lv_expected msg = 'S_CARR_ID has a DD04T text in the logon language' ).
    cl_abap_unit_assert=>assert_equals( act = lt_parts[ 5 ] exp = |{ lv_expected }| ).
  ENDMETHOD.

ENDCLASS.

*&---------------------------------------------------------------------*
*& Z_PLAIDCL_B10_AUTHORIZATION
*&---------------------------------------------------------------------*
CLASS ltcl_b10_auth DEFINITION FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS table_rules_are_display_check FOR TESTING.
    METHODS wire_rows_are_codec_rows      FOR TESTING.
    METHODS msgv_splits_in_fifties        FOR TESTING.
    METHODS check_refuses_off_declaration FOR TESTING.
    METHODS no_grant_without_a_check      FOR TESTING.
    METHODS source_check_is_s_develop     FOR TESTING.
    METHODS oo_code_checks_owning_object  FOR TESTING.
    METHODS report_tcode_is_submitted     FOR TESTING.
    METHODS non_report_tcode_refused      FOR TESTING.
    METHODS declared_objects_are_checked  FOR TESTING.
    METHODS deny_list_secret_tables       FOR TESTING.
    METHODS deny_list_hr_tables           FOR TESTING.
    METHODS deny_list_before_lookup       FOR TESTING.
    METHODS tables_off_the_deny_list      FOR TESTING.
    METHODS expect_denied
      IMPORTING iv_table TYPE string.
ENDCLASS.

CLASS ltcl_b10_auth IMPLEMENTATION.

  METHOD table_rules_are_display_check.
    DATA lt_pairs TYPE string_table.

    DATA(lt_rules) = lcl_b10_auth=>rules( ).
    LOOP AT lt_rules INTO DATA(ls_rule) WHERE path = lcl_b10_auth=>c_path_table.
      APPEND |{ ls_rule-object }.{ ls_rule-field }={ ls_rule-fixed_value }| TO lt_pairs.
    ENDLOOP.

    cl_abap_unit_assert=>assert_equals(
      act = lt_pairs
      exp = VALUE string_table( ( `S_TABU_NAM.ACTVT=03` ) ( `S_TABU_NAM.TABLE=` )
                                ( `S_TABU_DIS.ACTVT=03` ) ( `S_TABU_DIS.DICBERCLS=` ) )
      msg = 'table rules must declare exactly SAP''s display check: S_TABU_NAM or S_TABU_DIS, ACTVT 03' ).
  ENDMETHOD.

  METHOD wire_rows_are_codec_rows.
    " Free text with the delimiter, a backslash and a line feed must survive.
    DATA(lv_text) = `line` && cl_abap_char_utilities=>newline && `feed`.
    DATA(lt_rows) = lcl_b10_auth=>rules_wire(
      VALUE #( ( path = lcl_b10_auth=>c_path_run object = 'S_PROGRAM' field = 'P_GROUP'
                 value_hint = `a|b` applies_when = `back\slash` purpose = lv_text ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lcl_plaidcl_codec=>decode_row( lt_rows[ 1 ] )
      exp = VALUE string_table( ( `S_PROGRAM` ) ( `P_GROUP` ) ( `a|b` ) ( `back\slash` ) ( |{ lv_text }| ) )
      msg = |rule text must round-trip through the codec: [{ lt_rows[ 1 ] }]| ).

    lt_rows = lcl_b10_auth=>rules_wire( lcl_b10_auth=>rules( ) ).
    cl_abap_unit_assert=>assert_equals(
      act = lines( lt_rows ) exp = lines( lcl_b10_auth=>rules( ) )
      msg = 'one wire row per rule' ).
    LOOP AT lt_rows INTO DATA(lv_row).
      DATA(lt_fields) = lcl_plaidcl_codec=>decode_row( lv_row ).
      cl_abap_unit_assert=>assert_equals(
        act = lines( lt_fields ) exp = 5
        msg = |row must decode to exactly 5 fields: [{ lv_row }]| ).
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals(
      act = lcl_plaidcl_codec=>decode_row( lt_rows[ 1 ] )
      exp = VALUE string_table( ( `S_TABU_NAM` ) ( `ACTVT` ) ( `03` )
                                ( `every table read` )
                                ( `Display authorization for the named table. Either S_TABU_NAM or S_TABU_DIS must grant it.` ) )
      msg = 'the fixed value must be on the wire in the VALUE field' ).
  ENDMETHOD.

  METHOD msgv_splits_in_fifties.
    DATA lv_v1 TYPE symsgv.
    DATA lv_v2 TYPE symsgv.
    DATA lv_v3 TYPE symsgv.
    DATA lv_v4 TYPE symsgv.

    DATA(lv_text) = repeat( val = `abcdefghij` occ = 23 ).
    lcl_b10_auth=>to_msgv( EXPORTING iv_text = lv_text
                           IMPORTING ev_v1 = lv_v1 ev_v2 = lv_v2 ev_v3 = lv_v3 ev_v4 = lv_v4 ).

    cl_abap_unit_assert=>assert_equals(
      act = |{ lv_v1 }{ lv_v2 }{ lv_v3 }{ lv_v4 }|
      exp = substring( val = lv_text off = 0 len = 200 )
      msg = 'four 50-character pieces must reassemble the first 200 characters' ).
  ENDMETHOD.

  METHOD check_refuses_off_declaration.
    " None of these reaches AUTHORITY-CHECK.
    DATA(ls_check) = lcl_b10_auth=>check( iv_path = lcl_b10_auth=>c_path_run iv_object = 'S_DEVELOP' ).
    cl_abap_unit_assert=>assert_equals( act = ls_check-rc exp = lcl_b10_auth=>c_undeclared
      msg = 'an object the path does not declare must be refused' ).

    ls_check = lcl_b10_auth=>check( iv_path   = lcl_b10_auth=>c_path_source
                                    iv_object = lcl_b10_auth=>c_s_develop
                                    it_values = VALUE #( ( field = 'OBJNAME' value = 'RSPARAM' ) ) ).
    cl_abap_unit_assert=>assert_equals( act = ls_check-rc exp = lcl_b10_auth=>c_undeclared
      msg = 'a missing caller-supplied field must be refused' ).

    " SA38 is fixed for run-by-name; a caller cannot substitute a tcode it holds.
    ls_check = lcl_b10_auth=>check( iv_path   = lcl_b10_auth=>c_path_by_name
                                    iv_object = lcl_b10_auth=>c_s_tcode
                                    it_values = VALUE #( ( field = 'TCD' value = 'SE16' ) ) ).
    cl_abap_unit_assert=>assert_equals( act = ls_check-rc exp = lcl_b10_auth=>c_undeclared
      msg = 'a caller value for a fixed or undeclared field must be refused' ).
  ENDMETHOD.

  METHOD no_grant_without_a_check.
    DATA lt_checks  TYPE ty_b10_checks.
    DATA lv_program TYPE programm.

    DATA(ls_decision) = lcl_b10_auth=>decide( iv_action = `x` it_checks = lt_checks ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_denied
      msg = 'no check run must deny' ).

    lt_checks = VALUE #( ( label = `A` rc = 0 ) ).
    ls_decision = lcl_b10_auth=>decide( iv_action = `x` it_checks = lt_checks ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_granted
      msg = 'one passing check grants' ).

    lt_checks = VALUE #( ( label = `A` rc = 0 ) ( label = `B` rc = 12 ) ).
    ls_decision = lcl_b10_auth=>decide( iv_action = `x` it_checks = lt_checks ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_denied
      msg = 'any failing check denies' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-reason exp = '*B rc=12*'
      msg = |reason must name the failing check: [{ ls_decision-reason }]| ).

    " Every check_program input shape runs at least one check. Run by name
    " without a group is the shape that used to run none.
    SELECT SINGLE name FROM trdir WHERE secu = @space AND subc = '1' INTO @lv_program.
    ls_decision = lcl_b10_auth=>check_program( iv_program = lv_program iv_tcode = space ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_decision-checks ) exp = 1
      msg = |{ lv_program } by name, no group: exactly S_TCODE SA38 must run| ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ] exp = 'S_TCODE TCD=SA38 rc=*'
      msg = |{ lv_program } by name: [{ ls_decision-checks[ 1 ] }]| ).

    SELECT SINGLE name FROM trdir WHERE secu <> @space AND subc = '1' INTO @lv_program.
    ls_decision = lcl_b10_auth=>check_program( iv_program = lv_program iv_tcode = space ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_decision-checks ) exp = 2
      msg = |{ lv_program } by name, grouped: S_TCODE SA38 and S_PROGRAM must run| ).
  ENDMETHOD.

  METHOD report_tcode_is_submitted.
    " ST22 is a plain report transaction for RSSHOWRABAX (TSTC-CINFO X'80',
    " no TSTCP row, no TRDIR-SECU): S_TCODE and AUTHORITY_CHECK_TCODE run.
    DATA(ls_decision) = lcl_b10_auth=>check_program( iv_program = 'RSSHOWRABAX' iv_tcode = 'ST22' ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_granted
      msg = |ST22 starts RSSHOWRABAX by SUBMIT, so it must run: [{ ls_decision-reason }]| ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_decision-checks ) exp = 2
      msg = 'by transaction: S_TCODE and AUTHORITY_CHECK_TCODE must run' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ] exp = 'S_TCODE TCD=ST22 rc=*'
      msg = |first check: [{ ls_decision-checks[ 1 ] }]| ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 2 ] exp = '*AUTHORITY_CHECK_TCODE rc=*'
      msg = |second check: [{ ls_decision-checks[ 2 ] }]| ).
  ENDMETHOD.

  METHOD non_report_tcode_refused.
    " Each is refused before any authorization check, so DEVELOPER's
    " authorizations cannot grant it.
    " SA38: dialog transaction (CINFO X'00') of module pool SAPMS38M.
    DATA(ls_decision) = lcl_b10_auth=>check_program( iv_program = 'SAPMS38M' iv_tcode = 'SA38' ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_denied
      msg = 'a dialog transaction must be refused' ).
    cl_abap_unit_assert=>assert_initial( act = ls_decision-checks
      msg = 'a dialog transaction must be refused before any check' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-reason exp = '*SA38 is not a report transaction*'
      msg = |reason: [{ ls_decision-reason }]| ).

    " RDDPRCHK_AUDIT: report transaction with start variant SAP&_AUDIT_ALL (CINFO X'90').
    ls_decision = lcl_b10_auth=>check_program( iv_program = 'RDDPRCHK' iv_tcode = 'RDDPRCHK_AUDIT' ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_denied
      msg = 'a report transaction with a start variant must be refused' ).
    cl_abap_unit_assert=>assert_initial( act = ls_decision-checks
      msg = 'a start-variant transaction must be refused before any check' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-reason exp = '*RDDPRCHK_AUDIT defines a start variant*'
      msg = |reason: [{ ls_decision-reason }]| ).

    " SYMN: parameter transaction over SAPMSNUM (CINFO X'02', TSTCP /NSNUM ...).
    ls_decision = lcl_b10_auth=>check_program( iv_program = 'SAPMSNUM' iv_tcode = 'SYMN' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-reason exp = '*SYMN is a parameter or variant transaction*'
      msg = |a parameter transaction must be refused: [{ ls_decision-reason }]| ).

    ls_decision = lcl_b10_auth=>check_program( iv_program = 'SAPMS38M' iv_tcode = 'ST22' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-reason exp = '*ST22 does not start program SAPMS38M'
      msg = |a transaction must not run another program: [{ ls_decision-reason }]| ).
  ENDMETHOD.

  METHOD source_check_is_s_develop.
    " Function-group code is checked as SAP checks it: FUGR <group>, and a
    " blank TRDIR-SECU is not checked at all.
    DATA(ls_decision) = lcl_b10_auth=>check_source( 'LZ_PLAIDCLTOP' ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_decision-checks ) exp = 1
      msg = 'a source read runs exactly one check' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ]
      exp = 'S_DEVELOP *OBJTYPE=FUGR OBJNAME=Z_PLAIDCL *ACTVT=03 rc=*'
      msg = |a function-group include must check FUGR Z_PLAIDCL: [{ ls_decision-checks[ 1 ] }]| ).
    cl_abap_unit_assert=>assert_char_np( act = ls_decision-checks[ 1 ] exp = '*P_GROUP=*'
      msg = |a blank TRDIR-SECU must not be checked: [{ ls_decision-checks[ 1 ] }]| ).

    ls_decision = lcl_b10_auth=>check_source( 'SAPLZ_PLAIDCL' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ]
      exp = 'S_DEVELOP *OBJTYPE=FUGR OBJNAME=Z_PLAIDCL *ACTVT=03 rc=*'
      msg = |a function pool must check FUGR Z_PLAIDCL: [{ ls_decision-checks[ 1 ] }]| ).

    ls_decision = lcl_b10_auth=>check_source( 'RSPARAM' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ]
      exp = 'S_DEVELOP *OBJTYPE=PROG OBJNAME=RSPARAM *ACTVT=03 rc=*'
      msg = |a report must check PROG and its own name: [{ ls_decision-checks[ 1 ] }]| ).

    ls_decision = lcl_b10_auth=>check_source( 'Z_PLAIDCL_NO_SUCH_PROGRAM' ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_not_found
      msg = 'a missing program must be NOT_FOUND' ).
  ENDMETHOD.

  METHOD oo_code_checks_owning_object.
    " Class and interface includes are checked as SAP displays them: the
    " owning CLAS/INTF with its package and no P_GROUP. An enhancement
    " include is its ENHO. A gate that checked PROG <include> fails all four.
    DATA(ls_decision) = lcl_b10_auth=>check_source( 'CL_ABAP_TYPEDESCR=============CP' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ]
      exp = 'S_DEVELOP DEVCLASS=SABP_RTTI OBJTYPE=CLAS OBJNAME=CL_ABAP_TYPEDESCR ACTVT=03 rc=*'
      msg = |a class pool must check CLAS CL_ABAP_TYPEDESCR: [{ ls_decision-checks[ 1 ] }]| ).

    ls_decision = lcl_b10_auth=>check_source( 'CL_ABAP_TYPEDESCR=============CU' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ]
      exp = 'S_DEVELOP DEVCLASS=SABP_RTTI OBJTYPE=CLAS OBJNAME=CL_ABAP_TYPEDESCR ACTVT=03 rc=*'
      msg = |a class section include must check CLAS CL_ABAP_TYPEDESCR: [{ ls_decision-checks[ 1 ] }]| ).

    ls_decision = lcl_b10_auth=>check_source( 'IF_TRAN_WBI_P=================IP' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ]
      exp = 'S_DEVELOP DEVCLASS=STRAN_DT OBJTYPE=INTF OBJNAME=IF_TRAN_WBI_P ACTVT=03 rc=*'
      msg = |an interface pool must check INTF IF_TRAN_WBI_P: [{ ls_decision-checks[ 1 ] }]| ).

    ls_decision = lcl_b10_auth=>check_source( 'DTS_BADI_CCMS_NOTIFY==========E' ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-checks[ 1 ]
      exp = 'S_DEVELOP DEVCLASS=SCSM OBJTYPE=ENHO OBJNAME=DTS_BADI_CCMS_NOTIFY *ACTVT=03 rc=*'
      msg = |an enhancement include must check ENHO DTS_BADI_CCMS_NOTIFY: [{ ls_decision-checks[ 1 ] }]| ).
  ENDMETHOD.

  METHOD declared_objects_are_checked.
    " Every declared path/object is one the gates check, and fits check()'s
    " five IDs. TSTCA is checked by AUTHORITY_CHECK_TCODE, TABLE rules by
    " VIEW_AUTHORITY_CHECK.
    DATA lt_pairs TYPE string_table.
    DATA lv_count TYPE i.

    DATA(lt_rules) = lcl_b10_auth=>rules( ).
    LOOP AT lt_rules INTO DATA(ls_rule).
      APPEND |{ ls_rule-path }.{ ls_rule-object }| TO lt_pairs.
    ENDLOOP.
    SORT lt_pairs.
    DELETE ADJACENT DUPLICATES FROM lt_pairs.
    cl_abap_unit_assert=>assert_equals(
      act = lt_pairs
      exp = VALUE string_table( ( `BY_NAME.S_TCODE` ) ( `BY_TCODE.S_TCODE` ) ( `BY_TCODE.TSTCA` )
                                ( `RUN.S_PROGRAM` ) ( `SOURCE.S_DEVELOP` )
                                ( `TABLE.S_TABU_DIS` ) ( `TABLE.S_TABU_NAM` ) )
      msg = 'declared path/object pairs must be exactly the ones the gates check' ).

    DATA(lt_all) = lt_rules.
    LOOP AT lt_rules INTO ls_rule WHERE path <> lcl_b10_auth=>c_path_table AND object <> lcl_b10_auth=>c_tstca.
      CLEAR lv_count.
      LOOP AT lt_all TRANSPORTING NO FIELDS WHERE path = ls_rule-path AND object = ls_rule-object.
        lv_count = lv_count + 1.
      ENDLOOP.
      cl_abap_unit_assert=>assert_number_between( lower = 1 upper = 5 number = lv_count
        msg = |{ ls_rule-path }.{ ls_rule-object }: { lv_count } fields, check() supports 1 to 5| ).
    ENDLOOP.
  ENDMETHOD.

  METHOD expect_denied.
    DATA(ls_decision) = lcl_b10_auth=>check_table( CONV #( iv_table ) ).
    cl_abap_unit_assert=>assert_equals( act = ls_decision-outcome exp = lcl_b10_auth=>c_denied
      msg = |{ iv_table } must be denied| ).
    cl_abap_unit_assert=>assert_char_cp( act = ls_decision-reason exp = '*PlaidCloud deny-list*'
      msg = |{ iv_table } must be refused by the deny-list: [{ ls_decision-reason }]| ).
    cl_abap_unit_assert=>assert_initial( act = ls_decision-checks
      msg = |{ iv_table } must be refused before any authorization check| ).
  ENDMETHOD.

  METHOD deny_list_secret_tables.
    LOOP AT VALUE string_table( ( `USR02` ) ( `usr02` ) ( `USH02` ) ( `USRPWDHISTORY` ) ( `RFCDES` ) ( `RFCDOC` )
                                ( `SECSTORE` ) ( `RSECTAB` ) ( `SSFAPPLIC` ) ( `OA2C_CLIENTS` ) ( `AGR_USERS` )
                                ( `UST04` ) ( `KNBK` ) ( `LFBK` ) ( `BNKA` ) ( `TIBAN` ) ( `BUT0BK` ) ) INTO DATA(lv_table).
      expect_denied( lv_table ).
    ENDLOOP.
  ENDMETHOD.

  METHOD deny_list_hr_tables.
    " PA0* (HR master data) and PA9* (customer infotypes) are denied by
    " pattern, not by name; PCL* and HRP* likewise.
    LOOP AT VALUE string_table( ( `PA0001` ) ( `PA0008` ) ( `PA0002` ) ( `pa0105` ) ( `PA9001` ) ( `PA9999` )
                                ( `PCL1` ) ( `PCL2` ) ( `HRP1000` ) ( `HRP1001` ) ) INTO DATA(lv_table).
      expect_denied( lv_table ).
    ENDLOOP.
  ENDMETHOD.

  METHOD deny_list_before_lookup.
    " A denied name answers the same whether or not the table exists here.
    expect_denied( `PA0ZZ_NO_SUCH_TABLE` ).
    expect_denied( `USRZZ_NO_SUCH_TABLE` ).
  ENDMETHOD.

  METHOD tables_off_the_deny_list.
    " PAYR (payment medium check register) starts with PA but is not HR
    " data; a customer table that only contains a denied prefix is not
    " denied either. Whatever the decision is, it is not the deny-list's.
    LOOP AT VALUE string_table( ( `PAYR` ) ( `T000` ) ( `ZPA0_CUSTOM` ) ( `ZUSR_CUSTOM` ) ( `DD02L` ) ) INTO DATA(lv_table).
      DATA(ls_decision) = lcl_b10_auth=>check_table( CONV #( lv_table ) ).
      cl_abap_unit_assert=>assert_char_np( act = ls_decision-reason exp = '*PlaidCloud deny-list*'
        msg = |{ lv_table } must not be on the deny-list: [{ ls_decision-reason }]| ).
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
