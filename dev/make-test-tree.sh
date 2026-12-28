#!/bin/sh
# Builds a dev-only abapGit tree: src/ plus the Z_PLAIDCL_W unit tests.
# Usage: dev/make-test-tree.sh <out-dir>
# Pull <out-dir> (starting folder /src/) into a dev package, activate, then run
# the tests of function group Z_PLAIDCL_W (SE80 > Function Group > Run as unit
# test). The shipped tree under src/ never contains test code.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
out=${1:?usage: make-test-tree.sh <out-dir>}
rm -rf "$out"
mkdir -p "$out/src"
cp "$here"/.abapgit.xml "$out"/
cp "$here"/src/* "$out/src/"
cp "$here/dev/tests/z_plaidcl_w.fugr.lz_plaidcl_wt99.abap" "$out/src/"
# the test include: same PROGDIR as the other function-group includes
sed 's/LZ_PLAIDCL_WF01/LZ_PLAIDCL_WT99/' "$here/src/z_plaidcl_w.fugr.lz_plaidcl_wf01.xml" > "$out/src/z_plaidcl_w.fugr.lz_plaidcl_wt99.xml"
# list it in the function group and include it from the main program
sed 's#<SOBJ_NAME>LZ_PLAIDCL_WTOP</SOBJ_NAME>#<SOBJ_NAME>LZ_PLAIDCL_WT99</SOBJ_NAME>\n    <SOBJ_NAME>LZ_PLAIDCL_WTOP</SOBJ_NAME>#' "$here/src/z_plaidcl_w.fugr.xml" > "$out/src/z_plaidcl_w.fugr.xml"
sed 's#^\* INCLUDE LZ_PLAIDCL_WT99\.#  INCLUDE LZ_PLAIDCL_WT99.#' "$here/src/z_plaidcl_w.fugr.saplz_plaidcl_w.abap" > "$out/src/z_plaidcl_w.fugr.saplz_plaidcl_w.abap"
echo "test tree written to $out"
