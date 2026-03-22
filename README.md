# Turbine

Turbine is a Clarity smart contract deployed on the Stacks blockchain that serves as a decentralized registry for clean energy technology intellectual property. It enables inventors, research institutions, and energy companies to file patents, manage licensing agreements, process royalty payments, track real-world deployments, and receive peer endorsements — all on-chain, from lab to grid.

---

## Table of Contents

- [Features](#features)
- [Technology Categories](#technology-categories)
- [Development Stages](#development-stages)
- [Contract Architecture](#contract-architecture)
- [Contract Functions](#contract-functions)
  - [Patent Management](#patent-management)
  - [Ownership Transfer](#ownership-transfer)
  - [Licensing](#licensing)
  - [Usage Reporting](#usage-reporting)
  - [Endorsements](#endorsements)
  - [Admin Functions](#admin-functions)
  - [Read-Only Functions](#read-only-functions)
- [Error Codes](#error-codes)
- [Constants and Limits](#constants-and-limits)
- [Fee Structure](#fee-structure)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Features

- **On-chain IP Registration** — File clean energy patents with metadata including title, abstract, efficiency gains, CO2 reduction estimates, and an IPFS content identifier for full documentation.
- **Development Stage Tracking** — Progress patents through five defined stages from initial lab research through to full grid integration.
- **Flexible Licensing** — Grant exclusive, non-exclusive, or field-of-use licenses with configurable royalty rates, upfront fees, and durations.
- **Automated Royalty Processing** — Licensees pay royalties against reported revenue; the contract automatically splits payments between the patent owner and the platform treasury.
- **Two-Step Ownership Transfer** — Patent ownership changes require both an initiation by the current owner and an explicit acceptance (with optional fee payment) by the incoming owner.
- **Deployment Reporting** — Active licensees file usage reports capturing megawatts deployed, kilowatt-hours generated, and CO2 avoided, creating a verifiable on-chain impact record.
- **Peer Endorsements** — Any principal other than the patent owner may endorse a patent with a comment, one endorsement per address, providing a lightweight technical validation layer.
- **Configurable Platform Governance** — The contract owner can adjust the platform fee (capped at 5%) and redirect the treasury address at any time.

---

## Technology Categories

| Constant            | Value | Description                   |
|---------------------|-------|-------------------------------|
| `CATEGORY-SOLAR`    | `1`   | Solar energy technologies     |
| `CATEGORY-WIND`     | `2`   | Wind energy technologies      |
| `CATEGORY-HYDRO`    | `3`   | Hydroelectric technologies    |
| `CATEGORY-GEOTHERMAL` | `4` | Geothermal energy systems     |
| `CATEGORY-STORAGE`  | `5`   | Energy storage solutions      |
| `CATEGORY-EFFICIENCY` | `6` | Efficiency improvement innovations |
| `CATEGORY-GRID`     | `7`   | Grid integration technologies |
| `CATEGORY-OTHER`    | `8`   | Other clean energy innovations|

---

## Development Stages

| Constant            | Value | Description                    |
|---------------------|-------|--------------------------------|
| `STAGE-LAB`         | `1`   | Lab / research phase           |
| `STAGE-PILOT`       | `2`   | Pilot / prototype              |
| `STAGE-DEMO`        | `3`   | Demonstration project          |
| `STAGE-COMMERCIAL`  | `4`   | Commercial deployment          |
| `STAGE-GRID`        | `5`   | Full grid integration          |

Stages are strictly ordered. A patent may only advance forward, never backward.

---

## Contract Architecture

The contract maintains the following primary data maps:

| Map                  | Key                              | Description                                          |
|----------------------|----------------------------------|------------------------------------------------------|
| `patents`            | `{ patent-id: uint }`            | Core IP records including owner, metadata, and stats |
| `owner-patents`      | `{ owner: principal }`           | Index of patent IDs per owner (max 50)               |
| `licenses`           | `{ license-id: uint }`           | License agreements tied to patents                   |
| `licensee-licenses`  | `{ licensee: principal }`        | Index of license IDs per licensee (max 50)           |
| `pending-transfers`  | `{ patent-id: uint }`            | Pending two-step ownership transfers                 |
| `royalty-payments`   | `{ payment-id: uint }`           | Historical royalty payment records                   |
| `usage-reports`      | `{ report-id: uint }`            | Deployment and impact reports from licensees         |
| `endorsements`       | `{ patent-id, endorser }`        | One endorsement record per principal per patent      |
| `endorsement-counts` | `{ patent-id: uint }`            | Running endorsement totals per patent                |

---

## Contract Functions

### Patent Management

---

#### `file-patent`

Files a new clean energy IP patent and assigns it to the caller.

**Parameters**

| Name              | Type                    | Description                                                        |
|-------------------|-------------------------|--------------------------------------------------------------------|
| `title`           | `(string-ascii 128)`    | Human-readable patent title                                        |
| `abstract`        | `(string-ascii 512)`    | Technical summary of the innovation                                |
| `ipfs-doc-hash`   | `(string-ascii 64)`     | IPFS CID pointing to full technical documentation                  |
| `category`        | `uint`                  | Technology category (1–8, see [Technology Categories](#technology-categories)) |
| `stage`           | `uint`                  | Current development stage (1–5, see [Development Stages](#development-stages)) |
| `efficiency-gain` | `uint`                  | Efficiency improvement over baseline in basis points (e.g., `1500` = 15%) |
| `co2-reduction`   | `uint`                  | Estimated tonnes of CO2 avoided per year at full scale             |
| `royalty-bps`     | `uint`                  | Default royalty rate in basis points (max `3000` = 30%)            |
| `duration-years`  | `uint`                  | Patent validity duration in years (minimum 1)                      |

**Returns** `(ok uint)` — the newly assigned patent ID, or an error.

**Errors** `ERR-INVALID-PARAMS` if category, stage, royalty rate, duration, title, or abstract are invalid.

---

#### `advance-stage`

Advances a patent to a higher development stage. The caller must be the patent owner and the new stage must be numerically greater than the current stage.

**Parameters**

| Name        | Type   | Description                   |
|-------------|--------|-------------------------------|
| `patent-id` | `uint` | ID of the patent to advance   |
| `new-stage` | `uint` | Target stage value (2–5)      |

**Returns** `(ok uint)` — the new stage value.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-STAGE-INVALID`, `ERR-PATENT-REVOKED`.

---

#### `update-doc-hash`

Replaces the IPFS documentation hash on an active patent. Useful when technical documentation is revised. Caller must be the patent owner.

**Parameters**

| Name        | Type                  | Description               |
|-------------|-----------------------|---------------------------|
| `patent-id` | `uint`                | ID of the patent          |
| `new-hash`  | `(string-ascii 64)`   | New IPFS CID              |

**Returns** `(ok true)`.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-PATENT-REVOKED`.

---

#### `revoke-patent`

Permanently sets a patent's status to `REVOKED`. This action is irreversible. Caller must be the patent owner.

**Parameters**

| Name        | Type   | Description              |
|-------------|--------|--------------------------|
| `patent-id` | `uint` | ID of the patent to revoke |

**Returns** `(ok true)`.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`.

---

### Ownership Transfer

---

#### `initiate-transfer`

Begins a two-step transfer of patent ownership by recording the intended new owner and an optional transfer fee. The patent must be active and have no transfer already in progress.

**Parameters**

| Name           | Type        | Description                                         |
|----------------|-------------|-----------------------------------------------------|
| `patent-id`    | `uint`      | ID of the patent to transfer                        |
| `new-owner`    | `principal` | Stacks address of the intended new owner            |
| `transfer-fee` | `uint`      | STX amount the new owner will pay to the current owner (0 for free transfers) |

**Returns** `(ok true)`.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-SELF-OPERATION`, `ERR-PATENT-REVOKED`, `ERR-TRANSFER-PENDING`.

---

#### `accept-transfer`

Completes a pending ownership transfer. The caller must be the designated new owner. If a transfer fee was set, it is transferred from the caller to the current owner at this point.

**Parameters**

| Name        | Type   | Description                        |
|-------------|--------|------------------------------------|
| `patent-id` | `uint` | ID of the patent being transferred |

**Returns** `(ok true)`.

**Errors** `ERR-NO-PENDING-TRANSFER`, `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-PATENT-REVOKED`.

---

#### `cancel-transfer`

Cancels a pending ownership transfer. Only the current patent owner may cancel.

**Parameters**

| Name        | Type   | Description                        |
|-------------|--------|------------------------------------|
| `patent-id` | `uint` | ID of the patent with the pending transfer |

**Returns** `(ok true)`.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-NO-PENDING-TRANSFER`.

---

### Licensing

---

#### `grant-license`

Creates a new license agreement granting a licensee the right to use a patent. The caller must be the patent owner. If an upfront fee is specified, it is collected from the licensee and split between the owner and the platform treasury at the time of grant.

**Parameters**

| Name             | Type                   | Description                                                        |
|------------------|------------------------|--------------------------------------------------------------------|
| `patent-id`      | `uint`                 | ID of the patent to license                                        |
| `licensee`       | `principal`            | Stacks address of the party receiving the license                  |
| `license-type`   | `(string-ascii 32)`    | License type label (e.g., `"exclusive"`, `"non-exclusive"`, `"field-of-use"`) |
| `field-notes`    | `(string-ascii 256)`   | Scope or field-of-use restrictions                                 |
| `royalty-bps`    | `uint`                 | Ongoing royalty rate in basis points (max `3000`)                  |
| `upfront-fee`    | `uint`                 | One-time STX fee paid by the licensee at grant time (0 if none)    |
| `duration-years` | `uint`                 | License validity in years (minimum 1)                              |

**Returns** `(ok uint)` — the newly assigned license ID.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-SELF-OPERATION`, `ERR-PATENT-REVOKED`, `ERR-INVALID-PARAMS`.

---

#### `revoke-license`

Deactivates an existing license. Only the original licensor (patent owner at the time of grant) may revoke.

**Parameters**

| Name         | Type   | Description                      |
|--------------|--------|----------------------------------|
| `license-id` | `uint` | ID of the license to revoke      |

**Returns** `(ok true)`.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`.

---

#### `pay-royalties`

Processes a royalty payment from a licensee based on a reported revenue amount. The contract computes the royalty using the license's configured rate, deducts a platform fee, and transfers the net royalty to the licensor and the platform fee to the treasury. The patent's cumulative earnings are updated accordingly.

**Parameters**

| Name             | Type   | Description                                              |
|------------------|--------|----------------------------------------------------------|
| `license-id`     | `uint` | ID of the license under which royalties are being paid   |
| `revenue-amount` | `uint` | Gross revenue amount in microSTX from which royalties are computed |

**Returns** `(ok uint)` — the newly assigned payment ID.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-LICENSE-EXPIRED`, `ERR-ZERO-ROYALTY`.

---

### Usage Reporting

---

#### `file-usage-report`

Allows an active licensee to submit a deployment and impact report. Reports are immutable once filed and contribute to the patent's verifiable on-chain environmental record.

**Parameters**

| Name            | Type                   | Description                                              |
|-----------------|------------------------|----------------------------------------------------------|
| `license-id`    | `uint`                 | ID of the associated active license                      |
| `deployment-mw` | `uint`                 | Megawatts of capacity deployed during the reporting period |
| `kwh-generated` | `uint`                 | Kilowatt-hours of electricity generated                  |
| `co2-avoided`   | `uint`                 | Tonnes of CO2 avoided                                    |
| `notes`         | `(string-ascii 256)`   | Free-form notes about the deployment period              |

**Returns** `(ok uint)` — the newly assigned report ID.

**Errors** `ERR-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-LICENSE-EXPIRED`.

---

### Endorsements

---

#### `endorse-patent`

Records a peer technical endorsement for an active patent. Each Stacks address may endorse a given patent only once, and the patent owner may not endorse their own patent.

**Parameters**

| Name        | Type                   | Description                                 |
|-------------|------------------------|---------------------------------------------|
| `patent-id` | `uint`                 | ID of the patent to endorse                 |
| `comment`   | `(string-ascii 256)`   | Technical commentary or validation rationale |

**Returns** `(ok true)`.

**Errors** `ERR-NOT-FOUND`, `ERR-PATENT-REVOKED`, `ERR-SELF-OPERATION`, `ERR-ALREADY-EXISTS`.

---

### Admin Functions

These functions are restricted to the `CONTRACT-OWNER` (the deploying address).

---

#### `set-platform-fee`

Updates the platform fee rate. The fee is applied to all upfront license payments and royalty transactions. The maximum allowable fee is 5% (500 basis points).

**Parameters**

| Name      | Type   | Description                             |
|-----------|--------|-----------------------------------------|
| `new-bps` | `uint` | New fee rate in basis points (max `500`) |

**Returns** `(ok uint)` — the updated fee.

**Errors** `ERR-NOT-AUTHORIZED`, `ERR-INVALID-PARAMS`.

---

#### `set-treasury`

Updates the Stacks address to which platform fees are forwarded.

**Parameters**

| Name            | Type        | Description                          |
|-----------------|-------------|--------------------------------------|
| `new-treasury`  | `principal` | New treasury address                 |

**Returns** `(ok true)`.

**Errors** `ERR-NOT-AUTHORIZED`.

---

### Read-Only Functions

These functions do not modify state and may be called without a transaction.

| Function                  | Parameters                             | Returns                                                                        |
|---------------------------|----------------------------------------|--------------------------------------------------------------------------------|
| `get-patent`              | `patent-id: uint`                      | Full patent record or `none`                                                   |
| `get-license`             | `license-id: uint`                     | Full license record or `none`                                                  |
| `get-royalty-payment`     | `payment-id: uint`                     | Full payment record or `none`                                                  |
| `get-usage-report`        | `report-id: uint`                      | Full usage report or `none`                                                    |
| `get-owner-patents`       | `owner: principal`                     | `{ ids: (list 50 uint) }` — patent IDs owned by the principal                 |
| `get-licensee-licenses`   | `licensee: principal`                  | `{ ids: (list 50 uint) }` — license IDs held by the licensee                  |
| `get-pending-transfer`    | `patent-id: uint`                      | Pending transfer record or `none`                                              |
| `get-endorsement`         | `patent-id: uint`, `endorser: principal` | Endorsement record or `none`                                                 |
| `get-endorsement-count`   | `patent-id: uint`                      | `{ count: uint }` — total endorsements for the patent                         |
| `get-platform-info`       | —                                      | Platform fee, treasury, cumulative royalties, and next ID counters             |
| `is-license-valid`        | `license-id: uint`                     | `bool` — true if the license is active and not expired                         |
| `is-patent-active`        | `patent-id: uint`                      | `bool` — true if the patent has active status and has not expired              |
| `compute-royalty-due`     | `license-id: uint`, `revenue: uint`    | `(ok { gross-royalty, platform-fee, net-to-owner })` or `ERR-NOT-FOUND`       |
| `get-patent-stats`        | `patent-id: uint`                      | Enriched summary including endorsement count and active status, or `ERR-NOT-FOUND` |

---

## Error Codes

| Constant                   | Code   | Description                                                       |
|----------------------------|--------|-------------------------------------------------------------------|
| `ERR-NOT-AUTHORIZED`       | `u1000` | Caller does not have permission for this operation               |
| `ERR-NOT-FOUND`            | `u1001` | The referenced patent, license, payment, or report does not exist |
| `ERR-ALREADY-EXISTS`       | `u1002` | The resource already exists (e.g., duplicate endorsement)        |
| `ERR-INVALID-PARAMS`       | `u1003` | One or more input parameters failed validation                   |
| `ERR-ALREADY-LICENSED`     | `u1004` | Reserved — the target is already licensed                        |
| `ERR-LICENSE-EXPIRED`      | `u1005` | The license is inactive or past its expiry block                 |
| `ERR-INSUFFICIENT-PAYMENT` | `u1006` | Reserved — payment amount does not meet the required minimum     |
| `ERR-PATENT-REVOKED`       | `u1007` | The patent has been revoked or has expired                       |
| `ERR-TRANSFER-PENDING`     | `u1008` | A transfer is already in progress for this patent                |
| `ERR-NO-PENDING-TRANSFER`  | `u1009` | No pending transfer exists for this patent                       |
| `ERR-SELF-OPERATION`       | `u1010` | Owner and target are the same principal                          |
| `ERR-ZERO-ROYALTY`         | `u1011` | Computed royalty amount is zero; transaction not worthwhile      |
| `ERR-STAGE-INVALID`        | `u1012` | Requested stage is not valid or is not an advancement            |

---

## Constants and Limits

| Constant           | Value    | Notes                                          |
|--------------------|----------|------------------------------------------------|
| `BASIS-POINTS`     | `10000`  | Denominator for percentage calculations        |
| `MAX-ROYALTY-BPS`  | `3000`   | Maximum royalty rate of 30%                    |
| `BLOCKS-PER-YEAR`  | `52560`  | Approximate Stacks blocks per year (~10 min/block) |
| Max owner patents  | 50       | Per-principal index limit                      |
| Max licensee licenses | 50    | Per-principal index limit                      |

---

## Fee Structure

All percentage values are expressed in basis points (1 bp = 0.01%).

- **Platform fee** — Default `100` bps (1%). Applied to both upfront license fees and ongoing royalty payments. Configurable by the contract owner up to a maximum of `500` bps (5%).
- **Royalty rate** — Set per license by the patent owner. Maximum `3000` bps (30%).
- **Transfer fee** — Optionally set by the current patent owner when initiating a transfer. Paid by the incoming owner upon acceptance. This fee is peer-to-peer and does not incur a platform fee.

**Royalty payment flow:**

```
Licensee pays: royalty = revenue * royalty-bps / 10000
Platform fee:  plat    = royalty * platform-fee-bps / 10000
Net to owner:  net     = royalty - plat
```

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) v18 or later (for JavaScript test runners, if used)
- A Stacks wallet and STX for mainnet deployment

### Install Clarinet

**macOS (Homebrew)**

```bash
brew install clarinet
```

**Linux / macOS (installer script)**

```bash
curl -L https://install.clarinet.io | sh
```

**Verify the installation**

```bash
clarinet --version
```

### Clone the Repository

```bash
git clone https://github.com/your-org/turbine.git
cd turbine
```

### Project Structure

```
turbine/
├── contracts/
│   └── turbine.clar          # Main contract
├── tests/
│   └── turbine_test.ts       # Clarinet test suite
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
└── README.md
```

### Initialize a New Clarinet Project (if starting from scratch)

```bash
clarinet new turbine
cd turbine
clarinet contract new turbine
```

Copy the contract source into `contracts/turbine.clar`.

---

## Testing

Clarinet provides an integrated test environment with a simulated Stacks chain.

### Run the Check (Static Analysis)

```bash
clarinet check
```

This validates syntax, type correctness, and map/variable usage across all contracts in the project.

### Launch the Clarinet Console (REPL)

```bash
clarinet console
```

Example REPL interactions:

```clarity
;; File a patent
(contract-call? .turbine file-patent
  "High-Efficiency Perovskite Solar Cell"
  "A novel tandem perovskite-silicon cell achieving 35% conversion efficiency."
  "QmXoypizjW3WknFiJnKLwHCnL72vedxjQkDDP1mXWo6uco"
  u1   ;; CATEGORY-SOLAR
  u1   ;; STAGE-LAB
  u3500 ;; 35% efficiency gain
  u2000 ;; 2000 tonnes CO2/year
  u500  ;; 5% royalty
  u20   ;; 20-year duration
)

;; Read it back
(contract-call? .turbine get-patent-stats u1)

;; Check platform info
(contract-call? .turbine get-platform-info)
```

### Run Automated Tests

```bash
clarinet test
```

Tests are written using the Clarinet Deno test harness in `tests/turbine_test.ts`.

### Run Tests with Coverage

```bash
clarinet test --coverage
```

---

## Deployment

### Deploy to Devnet (Local)

Start a local Stacks devnet:

```bash
clarinet devnet start
```

The contract is automatically deployed to the simulated network using the configuration in `settings/Devnet.toml`.

### Deploy to Testnet

1. Configure your deployer address in `settings/Testnet.toml`:

```toml
[network]
name = "testnet"

[accounts.deployer]
mnemonic = "your testnet mnemonic here"
```

2. Deploy using the Clarinet CLI:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

3. Confirm the deployment on [explorer.hiro.so](https://explorer.hiro.so/?chain=testnet).

### Deploy to Mainnet

1. Configure your deployer address in `settings/Mainnet.toml`:

```toml
[network]
name = "mainnet"

[accounts.deployer]
mnemonic = "your mainnet mnemonic here"
```

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

4. Confirm the deployment on [explorer.hiro.so](https://explorer.hiro.so/).

> Note: Mainnet deployments require STX to cover transaction fees. Ensure your deployer account is funded before applying the deployment plan.

### Post-Deployment Configuration

After deploying, the contract owner may optionally:

- Update the platform treasury address: `(contract-call? .turbine set-treasury 'SP...)`
- Adjust the platform fee: `(contract-call? .turbine set-platform-fee u200)` — sets to 2%

---

## Security Considerations

- **Owner index limits** — Each principal is limited to 50 patents and 50 licenses in the index maps. Exceeding this limit will cause the transaction to panic via `unwrap-panic`. Plan for this constraint in production deployments.
- **Irreversible revocation** — Both `revoke-patent` and `revoke-license` are permanent operations with no corresponding restore function. Exercise caution.
- **Transfer fee trust** — When initiating a transfer, the transfer fee is self-reported by the current owner. The incoming owner should verify the agreed terms before calling `accept-transfer`.
- **IPFS hash integrity** — The contract stores IPFS CIDs as plain strings and does not validate their format or reachability. Callers are responsible for verifying that the linked documents exist and are accurate before filing or updating.
- **Royalty computation precision** — All arithmetic uses integer division. Small revenue amounts with low royalty rates may produce a zero royalty, which is rejected by `ERR-ZERO-ROYALTY`. Licensees should batch small payments or use revenue amounts large enough to produce a non-zero result.
- **Block height expiry** — Expiry is measured in Stacks block heights, not wall-clock time. The `BLOCKS-PER-YEAR` constant assumes a 10-minute average block time; actual block production rates may vary.
- **No upgrade mechanism** — This contract is not upgradeable. Deploy carefully and test thoroughly before going to mainnet.

---

## License

This project is released under the MIT License. See `LICENSE` for details.