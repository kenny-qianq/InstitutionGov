# InstitutionGov

An on-chain institutional rule-making protocol built on the Stacks blockchain. InstitutionGov enables educational institutions to propose, debate, and enact policies through a transparent, multi-phase approval pipeline that formally involves both faculty and student stakeholders.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Policy Lifecycle](#policy-lifecycle)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
  - [Admin Functions](#admin-functions)
  - [Governance Functions](#governance-functions)
  - [Read-Only Functions](#read-only-functions)
- [Error Codes](#error-codes)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Overview

InstitutionGov is a Clarity smart contract that formalises institutional rule-making directly on-chain. Rather than relying on off-chain voting tools or opaque administrative decisions, InstitutionGov records every policy proposal, vote, phase transition, and enactment permanently on the Stacks blockchain.

The protocol is structured around two stakeholder groups — **faculty** and **students** — whose participation is required at distinct phases before a policy can be enacted. An administrator (the contract deployer) manages membership and orchestrates phase transitions while the quorum logic is enforced autonomously by the contract.

---

## Features

- **Role-based membership** — Participants are registered as either faculty (role `1`) or students (role `2`) by the contract administrator. Each principal holds exactly one role.
- **Multi-phase policy pipeline** — Policies move through six well-defined states: Draft, Faculty Review, Student Review, Final Approval, Enacted, and Rejected.
- **Binding faculty voting** — Faculty cast binding yes/no votes during the Faculty Review phase. A policy cannot be enacted unless a minimum number of faculty votes have been cast and at least 51% of those votes are in favour.
- **Advisory student voting** — Students submit advisory votes during the Student Review phase. Their aggregate sentiment is recorded on-chain and is visible to the administrator before final enactment.
- **Double-vote prevention** — Separate vote maps for faculty and student ballots ensure each member casts at most one vote per policy.
- **Admin-controlled phase advancement** — The administrator advances policies through the pipeline, giving institutional leadership control over the pace of deliberation.
- **On-chain audit trail** — Every policy stores block heights for creation, last update, and enactment, providing a tamper-proof historical record.
- **Graceful deactivation and reactivation** — Members can be deactivated (revoking voting rights) and later reactivated without losing their registration history.
- **Human-readable phase labels** — A read-only helper translates numeric phase constants into descriptive strings for front-end integrations.

---

## Technical Specifications

| Property             | Value                                      |
|----------------------|--------------------------------------------|
| Blockchain           | Stacks                                     |
| Language             | Clarity 3                                  |
| Epoch                | Latest                                     |
| Contract name        | `InstitutionGov`                           |
| Contract file        | `contracts/InstitutionGov.clar`            |
| Toolchain            | Clarinet                                   |
| Faculty approval threshold | 51% of votes cast (majority)         |
| Minimum faculty votes for enactment | 1 (configurable at source) |
| Policy title max length | 100 ASCII characters                    |
| Policy description max length | 500 UTF-8 characters             |

### Roles

| Constant       | Value | Description                    |
|----------------|-------|--------------------------------|
| `ROLE-FACULTY` | `u1`  | Faculty member                 |
| `ROLE-STUDENT` | `u2`  | Student member                 |

### Policy Phases

| Constant               | Value | Description                                         |
|------------------------|-------|-----------------------------------------------------|
| `PHASE-DRAFT`          | `u0`  | Newly proposed; awaiting admin review               |
| `PHASE-FACULTY-REVIEW` | `u1`  | Open for binding faculty votes                      |
| `PHASE-STUDENT-REVIEW` | `u2`  | Open for advisory student votes                     |
| `PHASE-FINAL-APPROVAL` | `u3`  | Quorum check; admin may enact if conditions are met |
| `PHASE-ENACTED`        | `u4`  | Policy is live and active                           |
| `PHASE-REJECTED`       | `u5`  | Policy was rejected; terminal state                 |

---

## Policy Lifecycle

```
[Propose] --> DRAFT (0)
                |
           [advance-phase]
                |
                v
        FACULTY-REVIEW (1)  <-- faculty-vote (binding)
                |
           [advance-phase]
                |
                v
        STUDENT-REVIEW (2)  <-- student-vote (advisory)
                |
           [advance-phase]
                |
                v
        FINAL-APPROVAL (3)
                |
           [enact-policy]  (requires quorum)
                |
                v
          ENACTED (4)  [terminal]

At any non-terminal phase:
           [reject-policy] --> REJECTED (5)  [terminal]
```

Faculty quorum is calculated as:

```
total_votes  = faculty_votes_for + faculty_votes_against
quorum_met   = (total_votes >= MIN_FACULTY_VOTES)
             AND (faculty_votes_for * 100 >= total_votes * 51)
```

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later

Install Clarinet via Homebrew (macOS/Linux):

```bash
brew install clarinet
```

Or download the binary directly from the [Hiro releases page](https://github.com/hirosystems/clarinet/releases).

### Setup

1. Clone the repository:

```bash
git clone <repository-url>
cd InstitutionGov
```

2. Enter the contract project directory:

```bash
cd InstitutionGov_contract
```

3. Install Node.js dependencies (required for the test suite):

```bash
npm install
```

4. Verify the Clarinet configuration:

```bash
clarinet check
```

A successful check produces no errors, confirming the contract compiles under Clarity 3.

---

## Usage Examples

All examples use the Clarinet console. Start it with:

```bash
clarinet console
```

### Registering a faculty member

```clarity
(contract-call? .InstitutionGov register-member 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u1)
```

### Registering a student

```clarity
(contract-call? .InstitutionGov register-member 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG u2)
```

### Proposing a policy

```clarity
(contract-call? .InstitutionGov propose-policy
  "Revised Attendance Policy"
  u"Students must attend at least 75% of scheduled sessions to remain in good standing.")
```

Returns `(ok u1)` where `u1` is the new policy ID.

### Advancing a policy from Draft to Faculty Review

```clarity
(contract-call? .InstitutionGov advance-phase u1)
```

### Casting a faculty vote in favour

```clarity
(contract-call? .InstitutionGov faculty-vote u1 true)
```

### Casting a student advisory vote against

```clarity
(contract-call? .InstitutionGov student-vote u1 false)
```

### Advancing to Student Review, then Final Approval

```clarity
;; Admin advances from Faculty Review -> Student Review
(contract-call? .InstitutionGov advance-phase u1)

;; Admin advances from Student Review -> Final Approval
(contract-call? .InstitutionGov advance-phase u1)
```

### Enacting a policy

```clarity
(contract-call? .InstitutionGov enact-policy u1)
```

This call succeeds only when the faculty quorum conditions are satisfied.

### Rejecting a policy

```clarity
(contract-call? .InstitutionGov reject-policy u1)
```

### Querying a policy record

```clarity
(contract-call? .InstitutionGov get-policy u1)
```

### Checking vote tallies

```clarity
(contract-call? .InstitutionGov get-vote-summary u1)
```

Returns:

```clarity
(ok {
  phase: u1,
  faculty-votes-for: u3,
  faculty-votes-against: u1,
  student-votes-for: u10,
  student-votes-against: u2
})
```

### Checking whether faculty quorum is met

```clarity
(contract-call? .InstitutionGov check-faculty-quorum u1)
```

---

## Contract Functions

### Admin Functions

These functions are restricted to the contract deployer (`CONTRACT-ADMIN`).

---

#### `register-member`

Registers a principal as a faculty member or student. Each principal can hold only one role and cannot be re-registered once active.

```clarity
(define-public (register-member (member-principal principal) (role uint))
```

| Parameter          | Type        | Description                                  |
|--------------------|-------------|----------------------------------------------|
| `member-principal` | `principal` | The Stacks address to register               |
| `role`             | `uint`      | `u1` for faculty, `u2` for student           |

Returns `(ok true)` on success.

---

#### `deactivate-member`

Deactivates an active member, revoking their voting rights without erasing their registration record. The active member count is decremented accordingly.

```clarity
(define-public (deactivate-member (member-principal principal))
```

| Parameter          | Type        | Description                       |
|--------------------|-------------|-----------------------------------|
| `member-principal` | `principal` | The Stacks address to deactivate  |

Returns `(ok true)` on success.

---

#### `reactivate-member`

Restores a previously deactivated member's participation rights. The active member count is incremented accordingly.

```clarity
(define-public (reactivate-member (member-principal principal))
```

| Parameter          | Type        | Description                       |
|--------------------|-------------|-----------------------------------|
| `member-principal` | `principal` | The Stacks address to reactivate  |

Returns `(ok true)` on success.

---

#### `advance-phase`

Moves a policy forward by one phase in the pipeline. Can only advance policies that are in a non-terminal phase (i.e., not yet at Final Approval, Enacted, or Rejected).

```clarity
(define-public (advance-phase (policy-id uint))
```

| Parameter   | Type   | Description                        |
|-------------|--------|------------------------------------|
| `policy-id` | `uint` | The ID of the policy to advance    |

Returns `(ok new-phase)` on success.

---

#### `reject-policy`

Immediately moves a policy to the Rejected terminal state. Can be called at any phase prior to Enacted.

```clarity
(define-public (reject-policy (policy-id uint))
```

| Parameter   | Type   | Description                       |
|-------------|--------|-----------------------------------|
| `policy-id` | `uint` | The ID of the policy to reject    |

Returns `(ok true)` on success.

---

#### `enact-policy`

Finalises a policy that has reached the Final Approval phase, provided the faculty quorum conditions are met. Records the enactment block height in the policy record.

```clarity
(define-public (enact-policy (policy-id uint))
```

| Parameter   | Type   | Description                      |
|-------------|--------|----------------------------------|
| `policy-id` | `uint` | The ID of the policy to enact    |

Returns `(ok true)` on success. Fails with `ERR-QUORUM-NOT-MET` if faculty voting thresholds have not been reached.

---

### Governance Functions

These functions are callable by registered, active members. `propose-policy` is also callable by the admin.

---

#### `propose-policy`

Submits a new policy proposal. Available to the admin and any active faculty member. Creates the policy in the Draft phase with an auto-incremented ID.

```clarity
(define-public (propose-policy
    (title       (string-ascii 100))
    (description (string-utf8 500)))
```

| Parameter     | Type                | Description                              |
|---------------|---------------------|------------------------------------------|
| `title`       | `(string-ascii 100)` | Short title for the policy (required)   |
| `description` | `(string-utf8 500)`  | Full policy description (required)      |

Returns `(ok policy-id)` where `policy-id` is the newly assigned uint identifier.

---

#### `faculty-vote`

Allows an active faculty member to cast a binding vote on a policy that is in the Faculty Review phase. Each faculty member may vote at most once per policy.

```clarity
(define-public (faculty-vote (policy-id uint) (vote-for bool))
```

| Parameter   | Type   | Description                                     |
|-------------|--------|-------------------------------------------------|
| `policy-id` | `uint` | The ID of the policy to vote on                 |
| `vote-for`  | `bool` | `true` to vote in favour, `false` to vote against |

Returns `(ok true)` on success.

---

#### `student-vote`

Allows an active student to cast an advisory vote on a policy that is in the Student Review phase. Each student may vote at most once per policy.

```clarity
(define-public (student-vote (policy-id uint) (vote-for bool))
```

| Parameter   | Type   | Description                                       |
|-------------|--------|---------------------------------------------------|
| `policy-id` | `uint` | The ID of the policy to vote on                   |
| `vote-for`  | `bool` | `true` to vote in favour, `false` to vote against |

Returns `(ok true)` on success.

---

### Read-Only Functions

These functions do not modify state and can be called by any principal at no cost.

---

#### `get-policy`

Returns the full policy record for the given ID, or `none` if not found.

```clarity
(define-read-only (get-policy (policy-id uint))
```

Return fields: `title`, `description`, `proposer`, `phase`, `faculty-votes-for`, `faculty-votes-against`, `student-votes-for`, `student-votes-against`, `created-at`, `updated-at`, `enacted-at`.

---

#### `get-member`

Returns the membership record for a given principal, or `none` if not registered.

```clarity
(define-read-only (get-member (member-principal principal))
```

Return fields: `role`, `active`, `registered-at`.

---

#### `has-faculty-voted`

Returns `true` if the specified faculty member has already cast a vote on the given policy.

```clarity
(define-read-only (has-faculty-voted (policy-id uint) (voter principal))
```

---

#### `has-student-voted`

Returns `true` if the specified student has already cast a vote on the given policy.

```clarity
(define-read-only (has-student-voted (policy-id uint) (voter principal))
```

---

#### `get-faculty-vote`

Returns the faculty member's vote record `{ vote: bool }` for a given policy, or `none` if they have not voted.

```clarity
(define-read-only (get-faculty-vote (policy-id uint) (voter principal))
```

---

#### `get-student-vote`

Returns the student's vote record `{ vote: bool }` for a given policy, or `none` if they have not voted.

```clarity
(define-read-only (get-student-vote (policy-id uint) (voter principal))
```

---

#### `get-vote-summary`

Returns aggregated vote tallies and the current phase for a policy.

```clarity
(define-read-only (get-vote-summary (policy-id uint))
```

Returns `(ok { phase, faculty-votes-for, faculty-votes-against, student-votes-for, student-votes-against })`.

---

#### `get-policy-count`

Returns the total number of policies ever proposed (equal to the current auto-increment counter).

```clarity
(define-read-only (get-policy-count)
```

---

#### `get-active-faculty-count`

Returns the number of currently active faculty members.

```clarity
(define-read-only (get-active-faculty-count)
```

---

#### `get-active-student-count`

Returns the number of currently active students.

```clarity
(define-read-only (get-active-student-count)
```

---

#### `get-contract-admin`

Returns the principal address of the contract administrator.

```clarity
(define-read-only (get-contract-admin)
```

---

#### `get-phase-label`

Converts a numeric phase constant to a human-readable string.

```clarity
(define-read-only (get-phase-label (phase uint))
```

| Input | Output            |
|-------|-------------------|
| `u0`  | `"Draft"`         |
| `u1`  | `"Faculty Review"`|
| `u2`  | `"Student Review"`|
| `u3`  | `"Final Approval"`|
| `u4`  | `"Enacted"`       |
| `u5`  | `"Rejected"`      |
| other | `"Unknown"`       |

---

#### `check-faculty-quorum`

Returns `(ok true)` if the current faculty vote tallies for a policy satisfy the quorum threshold, `(ok false)` otherwise.

```clarity
(define-read-only (check-faculty-quorum (policy-id uint))
```

---

## Error Codes

| Constant               | Code   | Trigger Condition                                                  |
|------------------------|--------|--------------------------------------------------------------------|
| `ERR-NOT-AUTHORIZED`   | `u100` | Caller is not the admin or an active faculty member (for propose) |
| `ERR-NOT-ADMIN`        | `u101` | Caller is not the contract administrator                          |
| `ERR-NOT-FACULTY`      | `u102` | Caller is not an active faculty member                            |
| `ERR-NOT-STUDENT`      | `u103` | Caller is not an active student                                   |
| `ERR-ALREADY-MEMBER`   | `u104` | Principal is already registered (or already active on reactivate) |
| `ERR-NOT-MEMBER`       | `u105` | Principal is not registered                                       |
| `ERR-MEMBER-INACTIVE`  | `u106` | Member is already inactive (deactivate called twice)              |
| `ERR-POLICY-NOT-FOUND` | `u107` | No policy exists with the given ID                                |
| `ERR-INVALID-PHASE`    | `u108` | Operation is not permitted in the current policy phase            |
| `ERR-ALREADY-VOTED`    | `u109` | The caller has already voted on this policy                       |
| `ERR-INVALID-ROLE`     | `u110` | Role provided is not `u1` or `u2`                                 |
| `ERR-QUORUM-NOT-MET`   | `u111` | Faculty vote count or approval percentage is below the threshold  |
| `ERR-INVALID-INPUT`    | `u112` | Title or description is an empty string                           |

---

## Deployment Guide

### Local Development with Clarinet

Run the full check and open an interactive console:

```bash
cd InstitutionGov_contract
clarinet check
clarinet console
```

Run the test suite:

```bash
npm test
```

### Testnet Deployment

1. Generate or import a Stacks testnet account using the [Hiro Wallet](https://wallet.hiro.so/) or the Stacks CLI.

2. Fund your testnet account with STX from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Deploy using Clarinet:

```bash
clarinet deployments apply --testnet
```

4. Confirm deployment by looking up the contract on the [Stacks Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Open `InstitutionGov_contract/settings/Mainnet.toml`.

2. Replace the placeholder mnemonic with your deployer wallet's private mainnet mnemonic:

```toml
[accounts.deployer]
mnemonic = "<YOUR PRIVATE MAINNET MNEMONIC HERE>"
```

> **Warning:** Never commit a real mnemonic to version control. Use environment variable injection or a secrets manager in CI/CD pipelines.

3. Ensure the deployer account holds sufficient STX to cover deployment fees (see `deployment_fee_rate = 10` in `Mainnet.toml`).

4. Deploy:

```bash
clarinet deployments apply --mainnet
```

5. After deployment, the deployer address is permanently set as `CONTRACT-ADMIN`. All admin-only functions will require transactions signed by this address.

---

## Security Notes

**Immutable admin authority.** The contract administrator is set at deploy time to `tx-sender` (the deployer's address) and is stored as a compile-time constant (`CONTRACT-ADMIN`). There is no mechanism to transfer or revoke admin authority after deployment. Select the deploying wallet with care and ensure it is secured by a hardware wallet or multi-sig arrangement.

**No quorum on student votes.** Student votes are advisory only. The contract enforces a quorum solely on faculty votes before enactment. Institutional operators should establish off-chain policies regarding how student sentiment informs the administrator's decision to enact or reject a policy.

**Minimum faculty vote threshold.** The `MIN-FACULTY-VOTES` constant is set to `u1`, meaning a single faculty vote in favour satisfies the minimum participation requirement. Institutions deploying this contract for production use should evaluate whether a higher threshold is appropriate and adjust the constant before deployment.

**No time-based constraints.** The contract does not enforce deadlines on voting phases. Phase transitions are exclusively admin-triggered. Governance participants should establish clear off-chain timelines to prevent indefinite stalling of proposals.

**Vote records are public.** All vote records stored in `faculty-votes` and `student-votes` maps are publicly readable on-chain. There is no ballot secrecy. Participants should be aware that their individual votes are visible to anyone querying the chain.

**No upgrade mechanism.** The contract contains no proxy pattern or upgrade path. A bug or policy change in governance thresholds requires deploying a new contract and migrating membership and policy history off-chain. Thorough testing on testnet before mainnet deployment is strongly advised.

**Reentrancy.** Clarity's execution model does not permit reentrancy by design. All state mutations in this contract are safe from reentrancy attacks.

**Integer overflow.** Clarity uses checked arithmetic and will abort the transaction on overflow rather than wrapping silently. Vote tallies and member counts are safe from overflow-based manipulation.
