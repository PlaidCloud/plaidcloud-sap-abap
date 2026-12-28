# Authorizations

The package grants nothing on its own. The extraction functions write no application data; the separate posting role (below) is the only one that posts documents. Every function module runs an `AUTHORITY-CHECK` against the calling user's own SAP authorizations before it reads or runs anything — the RFC service user sees exactly what its PFCG role allows, and no more.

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

## Posting role (function group `Z_PLAIDCL_W`)

Posting accounting documents is a separate, second role. The extraction role above never includes it, and a customer that only extracts data does not create or assign it. Without the role, every call to `Z_PLAIDCL_W_POST` is refused before it runs.

These are exactly the objects `Z_PLAIDCL_W_POST` checks itself (`F_BKPF_BUK`, `F_BKPF_BLA`, `F_BKPF_KOA`); `S_RFC` is enforced by the RFC runtime. Business-area authorization (`F_BKPF_GSB`) is not checked by the function. The audit-log write checks no authorization.

Assign it to its own RFC user (suggested name `PLAIDCL_W`), not to the extraction user. The values below are the plan; confirm each field name in SU21 and the final values with an ST01 trace of one check and one post in your test client.

| Object | Fields | Purpose |
|---|---|---|
| S_RFC | RFC_TYPE = FUGR, RFC_NAME = Z_PLAIDCL_W (+ SYST, RFC1) | Call the posting function group. The extraction role does not name this group |
| F_BKPF_BUK | ACTVT = 01, BUKRS = \<company codes in scope\> | Post (and check) in those company codes |
| F_BKPF_BLA | ACTVT = 01, BRGRU = \<authorization groups of the document types you post\> | Post the document types |
| F_BKPF_KOA | ACTVT = 01, KOART = D, K, S as needed | Customer, vendor and G/L lines |

The function runs these checks itself, as the calling user, before it touches anything; a failed check is returned as an error row, never a posting. The standard posting function checks the customer, vendor, G/L and cost-object objects for the lines it posts, so the user also needs the display authorizations your posting configuration implies for them.

What the function does with the role:

- It checks by default. A document is posted only when the call carries the post marker `IW_POST = X` and not the test flag `IW_TESTMODE = X`; any other value checks only. Checking posts nothing.
- A post is committed inside the same call and rolled back on any error.
- A reference that SAP already holds for the same company code and document type is refused, not posted again.

Never grant the posting user SAP_ALL, SA38/SE38/SE16 or table maintenance.
