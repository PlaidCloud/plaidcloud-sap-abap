#!/bin/sh
# Builds a dev-only abapGit tree: src/ plus the unit tests of both function
# groups and the reports.
# Usage: dev/make-test-tree.sh <out-dir>
# Pull <out-dir> (starting folder /src/) into a dev package, activate, then
# run the tests: SE80 > Function Group > Run as unit test for Z_PLAIDCL and
# Z_PLAIDCL_W, and Run as unit test for the reports Z_PLAIDCL_B9_REAPER,
# Z_PLAIDCL_B1_CAPABILITIES, Z_PLAIDCL_B10_AUTHORIZATION and
# Z_PLAIDCL_B11_PREDICATE. The shipped tree under src/ never contains test
# code; the three dev reports exist only in the scratch tree.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
out=${1:?usage: make-test-tree.sh <out-dir>}
rm -rf "$out"
mkdir -p "$out/src"
cp "$here"/.abapgit.xml "$out"/
cp "$here"/src/* "$out/src/"

# Z_PLAIDCL_W: the test include has the same PROGDIR as the other
# function-group includes; list it in the group, include it from the main program.
cp "$here/dev/tests/z_plaidcl_w.fugr.lz_plaidcl_wt99.abap" "$out/src/"
sed 's/LZ_PLAIDCL_WF01/LZ_PLAIDCL_WT99/' "$here/src/z_plaidcl_w.fugr.lz_plaidcl_wf01.xml" > "$out/src/z_plaidcl_w.fugr.lz_plaidcl_wt99.xml"
sed 's#<SOBJ_NAME>LZ_PLAIDCL_WTOP</SOBJ_NAME>#<SOBJ_NAME>LZ_PLAIDCL_WT99</SOBJ_NAME>\n    <SOBJ_NAME>LZ_PLAIDCL_WTOP</SOBJ_NAME>#' "$here/src/z_plaidcl_w.fugr.xml" > "$out/src/z_plaidcl_w.fugr.xml"
sed 's#^\* INCLUDE LZ_PLAIDCL_WT99\.#  INCLUDE LZ_PLAIDCL_WT99.#' "$here/src/z_plaidcl_w.fugr.saplz_plaidcl_w.abap" > "$out/src/z_plaidcl_w.fugr.saplz_plaidcl_w.abap"

# Z_PLAIDCL: the same, for the read group's tests.
cp "$here/dev/tests/z_plaidcl.fugr.lz_plaidclt99.abap" "$out/src/"
sed 's/LZ_PLAIDCLCORE/LZ_PLAIDCLT99/' "$here/src/z_plaidcl.fugr.lz_plaidclcore.xml" > "$out/src/z_plaidcl.fugr.lz_plaidclt99.xml"
sed 's#<SOBJ_NAME>LZ_PLAIDCLTOP</SOBJ_NAME>#<SOBJ_NAME>LZ_PLAIDCLT99</SOBJ_NAME>\n    <SOBJ_NAME>LZ_PLAIDCLTOP</SOBJ_NAME>#' "$here/src/z_plaidcl.fugr.xml" > "$out/src/z_plaidcl.fugr.xml"
sed 's#^\* INCLUDE LZ_PLAIDCLT99\.#  INCLUDE LZ_PLAIDCLT99.#' "$here/src/z_plaidcl.fugr.saplz_plaidcl.abap" > "$out/src/z_plaidcl.fugr.saplz_plaidcl.abap"

# The reaper's tests call its FORMs, so they are appended to its source.
{ cat "$here/src/z_plaidcl_b9_reaper.prog.abap"; printf '\n'; cat "$here/dev/tests/z_plaidcl_b9_reaper.prog.tests.abap"; } > "$out/src/z_plaidcl_b9_reaper.prog.abap"

# Dev-only reports that exist only in this tree.
for n in b1_capabilities b10_authorization b11_predicate; do
  cp "$here/dev/tests/z_plaidcl_$n.prog.abap" "$here/dev/tests/z_plaidcl_$n.prog.xml" "$out/src/"
done
echo "test tree written to $out"
