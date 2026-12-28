# PlaidCloud SAP Extraction Package

A single ABAP package (`ZPLAIDCL`) that lets PlaidCloud read data from your SAP system: tables, SQ01 queries, transactions and reports, selection screens, and variants. The extraction functions read business data and do not change application tables; the optional posting function (below) posts accounting documents only under its own separate role. Its own writes are limited to temporary staging records for large results (cluster `INDX`, relids `ZA`, `ZJ`, `ZP`, `ZQ`), background jobs for asynchronous runs, and the reports a role lets it start (see [docs/authorizations.md](docs/authorizations.md)). Requires only SAP_BASIS (NetWeaver ABAP) 7.40 SP08 or later, so it installs the same way on ECC and S/4HANA with no S4CORE or ERP add-ons.

## Requirements

- SAP_BASIS / NetWeaver ABAP 7.40 SP08 or later — ECC or S/4HANA. Releases below 7.40 SP08 are not supported.
- A background RFC/communication user for PlaidCloud to connect as, with a PFCG role scoped to what you want extracted (see [docs/authorizations.md](docs/authorizations.md)).

## Install

See [docs/INSTALL.md](docs/INSTALL.md) for full steps. In short: use abapGit to bring the package into `ZPLAIDCL` — either an **offline ZIP** import (recommended for production systems with no internet access) or an **online clone** from this repo (for sandbox/dev systems with Git egress).

## Verify

After activation, run `Z_PLAIDCL_B1_CAPABILITIES` in SE37. It returns the installed package version and a healthcheck of the environment. Confirm `EV_PACKAGE_VERSION = 1.1.0` and that the capability probes come back green.

## Authorizations

The package grants nothing beyond what you assign. Every read or run is gated by a standard `AUTHORITY-CHECK` against the calling user's own SAP authorizations — the service user sees exactly what its role allows, nothing more. Tables holding credentials, RFC destinations, roles and authorizations, HR personnel data and bank details are refused whatever the role allows (a fixed list compiled into the package, listed in [docs/authorizations.md](docs/authorizations.md)). See that page to scope the PFCG role.

## Posting function (optional, separate role)

Function group `Z_PLAIDCL_W` holds one function, `Z_PLAIDCL_W_POST`, which checks or posts one accounting document (customer, vendor or G/L lines; credit and debit memos are the same call with the document type and signed amounts). It is installed with the package but is used only when you assign the separate posting role (see [docs/authorizations.md](docs/authorizations.md)).

- It checks by default through `BAPI_ACC_DOCUMENT_CHECK`. It posts through `BAPI_ACC_DOCUMENT_POST` and commits in the same call only when `IW_POST = X` and `IW_TESTMODE` is not `X`.
- Each tax row (`TB_TAXNETAMT`: line, tax code, amount) becomes one tax line per condition of the tax code, with the account key and condition type, which the function reads with `CALCULATE_TAX_FROM_NET_AMOUNT`. A reverse-charge code has two conditions (input and output) that net to zero: send the amount as a positive magnitude and it is posted as plus and minus on the two. A tax code with no conditions, or a reverse-charge row sent as zero, is refused with message 007.
- It rolls back on any error, refuses a reference SAP already holds, and always returns at least one status row in `TB_RETURN` (message class `ZPLAIDCL`, messages 001 to 008).
- It returns the document number, company code and fiscal year in `EW_DOCNO`, `EW_CCODE` and `EW_YEAR` only after a committed post.
- It writes one application-log entry per call (SLG1, object `ZPLAIDCL`, subobject `POST`): user, function, company code, reference, check or post, outcome and document number. A failure to write the log never changes the result of the call.
- Its unit tests are not part of the install tree; see `dev/make-test-tree.sh`.

## License

Apache 2.0 — see [LICENSE](LICENSE).
