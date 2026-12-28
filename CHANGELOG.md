# Changelog

All notable changes to this package are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [1.1.0]

### Fixed

- Activation on SAP_BASIS 7.40 SP08: the 7.55-only regular expressions replaced by POSIX ones and `matches( )`; the minimum release is now stated (7.40 SP08).
- Activation order: the classes and types that several function modules share moved into includes of the function group (`LZ_PLAIDCLCORE`, `LZ_PLAIDCLB5C`, `LZ_PLAIDCLB7C`, `LZ_PLAIDCLB14C`), so they exist before any function module regardless of creation order.
- The include shared by the function group and two reports (`Z_PLAIDCL_STAGE_TYPES`) replaced by the global class `ZCL_PLAIDCL_STAGE`.
- ABAP unit-test classes moved out of the release into `dev/tests` (built into a scratch tree by `dev/make-test-tree.sh`); the capabilities check no longer reads an SAP demo table (it uses `T000`); the unused function module `Z_PLAIDCL_NEW_TOKEN` and the four development reports (`Z_PLAIDCL_B1_CAPABILITIES`, `Z_PLAIDCL_B4_CATALOG_TCODE`, `Z_PLAIDCL_B10_AUTHORIZATION`, `Z_PLAIDCL_B11_PREDICATE`) removed.
- The table reader no longer refuses cluster and pool tables or compatibility views. Cluster and pool tables are read on primary-key predicates only, ordered by primary key; views need key fields in the dictionary.
- Documentation states what the package writes (staging records, background jobs, the reports a role allows) and the minimum release, instead of claiming it cannot write.

### Added

- Function group `Z_PLAIDCL_W` with `Z_PLAIDCL_W_POST`: checks by default and posts one accounting document only for `IW_POST = X` without `IW_TESTMODE = X`; rolls back on any error, refuses a reference SAP already holds, always returns a `ZPLAIDCL` status row. Tax and withholding amounts are sent in document currency (`TAX_AMT`, `WT_AMT`) and, for tax, also in company-code currency (`TAX_AMT_LOC`); `WT_TYPE` carries the withholding type. A commit error after a successful post call is reported as message 008 (check the ledger); a rollback SAP does not confirm skips the audit-log write. Includes dictionary structures `ZPLAIDCL_W_*`, message class `ZPLAIDCL`, and a separate posting role.
- Tax rows post per tax-code condition: `Z_PLAIDCL_W_POST` reads the code's condition lines with `CALCULATE_TAX_FROM_NET_AMOUNT` and writes one tax line per condition with its account key and condition type, so a reverse-charge code (input and output conditions netting to zero) posts. The caller sends one row with the amount as a positive magnitude; one condition keeps the caller's amount, a reverse-charge code posts plus and minus that magnitude, other multi-condition codes split it in proportion, rounded to the currency's decimals (`TCURX`, 2 when absent), with the remainder on the last line. A code with no conditions, a reverse-charge row sent as zero, or a multi-condition code whose conditions all compute zero while an amount is sent, is refused with message 007.
- Application-log object `ZPLAIDCL` / `POST`: one audit entry per posting-function call (user, company code, reference, check or post, outcome, document number); a log failure never changes the call's result.
- Fixed deny-list of secret tables (credentials, RFC destinations, roles, HR personnel data, bank details), checked before any authorization check.

## [1.0.0]

### Added

- Table catalog and keyset table reader with predicate safety.
- SQ01 query catalog, run, and selection-screen support.
- Transaction/report catalog, run, selection-screen, and variant support.
- Staged streaming for large result sets.
- Async execution for long-running extracts, with status and cancel.
- Capabilities/healthcheck function module reporting package version and environment readiness.
- Authorization preflight check.
