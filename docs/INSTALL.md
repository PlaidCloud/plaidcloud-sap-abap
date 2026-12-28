# Install Guide

This package installs as a single ABAP package, `ZPLAIDCL`, containing one function group, `Z_PLAIDCL`. It also contains one global class, `ZCL_PLAIDCL_STAGE`, and a small report for each of the two background programs. It lives in your own Z-namespace, so no SAP namespace registration is needed. Installing needs a user who may create repository objects in the target package (`S_DEVELOP`, and a developer key where your system requires one).

Requires SAP_BASIS 7.40 SP08 or later. Earlier releases are not supported.

## Prerequisites

- **abapGit** installed on the target system. If it isn't already, follow the standard standalone-report install at [docs.abapgit.org](https://docs.abapgit.org/).
- A target package name of **`ZPLAIDCL`**. abapGit will create it if it doesn't exist. To move the package through your landscape with transports, create it beforehand in SE80 with your transport layer, install in the development system, release the request and import it with STMS; abapGit is then not needed in the later systems.

## Path A — Offline ZIP (recommended for production)

Use this path when the SAP system has no outbound internet access, which is typical for production.

1. Download the release ZIP for the version you want to install.
2. In abapGit, choose **New Offline**.
3. Import the ZIP, targeting package **`ZPLAIDCL`**.
4. Run **Pull**, then mass-activate the imported objects.

The local classes shared by several function modules sit in includes of the function group, and the one object shared by the function group and both reports is the global class `ZCL_PLAIDCL_STAGE`, so activation does not depend on the order in which abapGit creates objects. If a mass activation reports an error, activate again once; report anything that remains.

## Path B — Online Clone (sandbox/dev with Git egress)

Use this path on systems that can reach external Git over HTTPS.

1. In abapGit, choose **New Online**.
2. Enter this repository's URL as the source.
3. Set the target package to **`ZPLAIDCL`**.
4. Run **Pull**, then activate.

HTTPS access requires the repository's certificate to be trusted in **STRUST**. Import it there first if the clone fails on a TLS handshake.

## Post-Install Verification

1. Go to **SE37**.
2. Enter function module **`Z_PLAIDCL_B1_CAPABILITIES`** and choose **Execute**.
3. Confirm `EV_PACKAGE_VERSION = 1.1.0`.
4. For Data Foundation, confirm `EV_OP_RFC_READ_TABLE` is `X` and every `ET_DDIC_READABLE` row ends in `|X`. The SQ01 catalog and SALV headless results don't matter for Data Foundation. SE37 runs the check as you. PlaidCloud's Test connection runs it again as the communication user, so that user needs `S_TABU_NAM` (display, `ACTVT` 03) for `DD02L`.

## Create the RFC Service User

Create (or designate) a background RFC/communication user for PlaidCloud to connect as, and assign it a PFCG role scoped to the tables, queries, and transactions you intend to extract. See [authorizations.md](authorizations.md) for the exact authorization objects to include.

## Cleanup job (optional)

Large results are staged in the cluster table `INDX` (relids `ZA`, `ZJ`, `ZP`, `ZQ`) until PlaidCloud fetches or closes them. Schedule the report **`Z_PLAIDCL_B9_REAPER`** (SM36, for example daily) to delete staging records that nobody collected. It deletes only records older than 24 hours that carry this package's own token format; it starts in dry-run mode, so clear the `P_DRYRUN` parameter on the step to make it delete. The user who schedules it needs the authorization to schedule background jobs.

## Update

To move to a newer release: pull the newer version in abapGit (online) or import the newer release ZIP (offline), then re-activate. Existing objects update in place.

## Uninstall

Stop PlaidCloud's use of the connection, run `Z_PLAIDCL_B9_REAPER` live once and delete its scheduled job. Then delete package **`ZPLAIDCL`** — this removes the function group, the class and the reports. Remove the PFCG role from the service user.
