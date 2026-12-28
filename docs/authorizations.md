# Authorizations

The package grants nothing on its own and writes no application data. Every function module runs an `AUTHORITY-CHECK` against the calling user's own SAP authorizations before it reads or runs anything — the RFC service user sees exactly what its PFCG role allows, and no more.

At minimum, the service user needs **S_RFC** to call the function group. Beyond that, it needs the ordinary read authorizations for whatever you want it to extract — the package checks these as the user, it does not escalate or bypass them.

## Authorization objects

| Object | Fields | Purpose |
|---|---|---|
| S_RFC | RFC_TYPE = FUGR, RFC_NAME = Z_PLAIDCL (+ SYST) | Call the RFC-enabled function modules |
| S_TABU_NAM | ACTVT = 03, TABLE = \<tables to read\> | Read specific tables (table reader) |
| S_TABU_DIS | ACTVT = 03, DICBERCLS = \<auth group\> | Fallback table read, scoped by authorization group |
| S_TCODE | TCD = SA38, plus each transaction to run | Run reports and transactions |
| S_PROGRAM | P_GROUP = \<program auth group\>, P_ACTION = SUBMIT | Run programs |
| S_QUERY | ACTVT = 23 | Run SQ01 queries |
| S_DEVELOP | OBJTYPE, OBJNAME, ACTVT = 03 | Read object source where needed |

The authorization values above are display/read. Asynchronous runs also create and delete background jobs under the service user, and the standard job functions check the user's own job authorizations, so grant the user the job authorizations your Basis team requires for that. What the package itself writes: staging records in `INDX` (relids `ZA`, `ZJ`, `ZP`, `ZQ`) and background jobs it creates and deletes. It starts reports and transactions with `SUBMIT`; a report the role allows runs with everything the role allows, including any writes that report makes. Keep `S_TCODE` for `SA38` and `S_PROGRAM` narrow, and prefer granting individual transactions.

## Tables the package refuses

These tables are refused for every user, before any authorization check, and a refused table answers the same way whether or not it exists. The list is fixed in the package and cannot be changed by configuration:

`USR*`, `USH*`, `USRPWDHISTORY`, `RFCDES`, `RFCDOC`, `SECSTORE`, `RSECTAB`, `SSF*`, `OA2C_*`, `AGR_*`, `UST*`, `PA0*`, `PA9*`, `PCL*`, `HRP*`, `KNBK`, `LFBK`, `BNKA`, `TIBAN`, `BUT0BK`.

Scope `S_TABU_NAM` and `S_TCODE` to only the specific tables and transactions you intend to extract. The package enforces whatever the role grants, so a tightly scoped role is the effective control on what PlaidCloud can read.
