# SafeGuard Network

A decentralized mutual aid protocol built on Stacks blockchain, enabling community-driven emergency fund management through transparent, trustless coordination.

## Overview

SafeGuard Network allows communities to create and manage mutual aid funds where members contribute pledges, stewards coordinate support, and members can file claims during emergencies. All operations are recorded on-chain for complete transparency and accountability.

## Key Features

- **Decentralized Fund Creation**: Anyone can create mutual aid funds with customizable parameters
- **Steward Management**: Designated stewards approve supporters and adjudicate claims
- **Time-Bound Claims**: Configurable claim windows ensure timely response to emergencies
- **Operation Logging**: All actions are recorded on-chain for transparency
- **Cap-Based Disbursements**: Maximum disbursement limits protect fund sustainability

## Contract Architecture

### Core Components

1. **Mutual Funds**: Community-managed emergency fund pools
2. **Aid Claims**: Member requests for financial assistance
3. **Operation Entries**: Immutable audit trail of all system activities

### Data Structures

```clarity
mutual-funds {
  label: string-ascii 50
  reserves: uint
  pledge: uint
  disbursement-cap: uint
  supporters: list of principals
  steward: principal
  claim-window: uint
  initialized-at: uint
}

aid-claims {
  fund-ref: uint
  claimant: principal
  requested: uint
  verdict: "reviewing" | "granted" | "denied"
  filed-at: uint
}
```

## Public Functions

### System Management

#### `enable-system`
Activates the protocol (creator only).

```clarity
(enable-system)
```

### Fund Operations

#### `create-fund`
Initialize a new mutual aid fund.

```clarity
(create-fund 
  (label "Emergency Medical Fund")
  (pledge u1000000)           ;; 1 STX per supporter
  (disbursement-cap u5000000) ;; 5 STX maximum per claim
  (steward 'SP2...')
  (claim-window u5184000))    ;; ~60 days in seconds
```

**Parameters:**
- `label`: Fund name/description
- `pledge`: Required contribution per supporter
- `disbursement-cap`: Maximum amount per claim (must exceed pledge)
- `steward`: Principal managing the fund (cannot be fund creator)
- `claim-window`: Time period for filing claims (seconds)

#### `pledge-support`
Contribute to a fund by transferring the pledge amount.

```clarity
(pledge-support u1)
```

#### `accept-supporter`
Steward approves a pledged supporter (steward only).

```clarity
(accept-supporter u1 'SP2...)
```

#### `delegate-stewardship`
Transfer steward responsibilities to another principal (steward only).

```clarity
(delegate-stewardship u1 'SP3...)
```

### Claim Operations

#### `file-claim`
Submit a request for aid from a fund (supporters only).

```clarity
(file-claim u1 u2000000) ;; Request 2 STX from fund #1
```

**Requirements:**
- Caller must be an accepted supporter
- Request must not exceed disbursement cap
- Must be within claim window from fund creation

#### `resolve-claim`
Approve or deny a claim (steward only).

```clarity
(resolve-claim u1 true)  ;; Grant claim #1
(resolve-claim u2 false) ;; Deny claim #2
```

**Requirements:**
- Must be within claim window from claim filing
- If granting, fund must have sufficient reserves

## Read-Only Functions

### `lookup-fund`
Retrieve fund details.

```clarity
(lookup-fund u1)
```

### `lookup-claim`
Retrieve claim details.

```clarity
(lookup-claim u1)
```

### `lookup-entry`
Retrieve operation log entry.

```clarity
(lookup-entry u1)
```

### `count-entries`
Get total number of logged operations.

```clarity
(count-entries)
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `err-creator-access` | Only contract creator can perform this action |
| u101 | `err-system-running` | System is already enabled |
| u102 | `err-system-down` | System is not yet enabled |
| u103 | `err-fund-unknown` | Fund reference does not exist |
| u104 | `err-funds-depleted` | Insufficient funds for operation |
| u105 | `err-not-supporter` | Caller is not an accepted supporter |
| u106 | `err-claim-unknown` | Claim reference does not exist |
| u107 | `err-label-required` | Fund label cannot be empty |
| u108 | `err-pledge-required` | Pledge amount must be greater than zero |
| u109 | `err-cap-required` | Disbursement cap must exceed pledge |
| u110 | `err-ref-invalid` | Reference ID must be greater than zero |
| u111 | `err-value-invalid` | Requested amount must be greater than zero |
| u112 | `err-not-steward` | Only fund steward can perform this action |
| u113 | `err-steward-conflict` | Steward cannot be fund creator or themselves |
| u114 | `err-entry-missing` | Operation entry does not exist |
| u115 | `err-window-closed` | Claim window has expired |
| u116 | `err-window-invalid` | Claim window must be greater than zero |

## Usage Example

```clarity
;; 1. Deploy and enable the system
(contract-call? .safeguard-network enable-system)

;; 2. Create a community emergency fund
(contract-call? .safeguard-network create-fund
  "Local Relief Fund"
  u500000      ;; 0.5 STX pledge
  u3000000     ;; 3 STX max disbursement
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  u2592000)    ;; 30-day claim window

;; 3. Supporters pledge funds
(contract-call? .safeguard-network pledge-support u1)

;; 4. Steward accepts supporters
(contract-call? .safeguard-network accept-supporter u1 'SP3FGQ8...)

;; 5. Supporter files claim during emergency
(contract-call? .safeguard-network file-claim u1 u1500000)

;; 6. Steward reviews and grants claim
(contract-call? .safeguard-network resolve-claim u1 true)
```

## Security Considerations

1. **Steward Trust**: Stewards have significant power to accept supporters and approve claims. Choose trusted community members.
2. **Time Windows**: Both fund creation and claim filing have time restrictions. Plan accordingly.
3. **Immutability**: Fund parameters (pledge, cap, window) cannot be modified after creation.
4. **Sequencing Bug**: Claims and funds share the same sequence variable (`fund-sequence`), which may cause reference conflicts.

## Known Issues

- **Shared Sequence Counter**: The `file-claim` function increments `fund-sequence` instead of a separate `claim-sequence`, potentially causing claim IDs to conflict with fund IDs in lookup operations.

## Development

Built with Clarity smart contract language for the Stacks blockchain.

### Testing

Test all functions thoroughly before mainnet deployment:
- System enable/disable states
- Fund creation with various parameters
- Supporter pledge and acceptance flow
- Claim filing and resolution
- Time window enforcement
- Edge cases (zero values, expired windows, insufficient funds)

