# BountyVault Smart Contract

A decentralized bounty system built on the Stacks blockchain for managing task rewards and completion incentives. This smart contract enables users to create bounties, receive pledges from backers, and distribute rewards to winners with automated service charges.

## Overview

BountyVault provides a trustless platform for:
- Creating task-based bounties with reward pools
- Crowdfunding bounties through community pledges
- Releasing rewards to winners upon completion
- Refunding pledges when bounties expire or fail to meet targets

## Features

### Core Functionality
- **Bounty Creation**: Post bounties with task descriptions, reward pools, and expiry blocks
- **Pledge System**: Allow multiple backers to contribute to bounty reward pools
- **Automated Payouts**: Release rewards to winners with automatic service charge deduction
- **Refund Mechanism**: Return pledges when bounties are revoked or expired
- **Expiry Management**: Time-based bounty expiration using block heights

### Security Features
- Owner-only administrative functions
- Bounty state validation (open/closed/claimed)
- Expiry checks to prevent stale bounty interactions
- Balance verification before transfers
- Prevention of duplicate operations

## Contract Architecture

### Data Structures

#### Bounties Map
Stores all bounty information indexed by bounty ID:
```clarity
{
  issuer: principal,           // Bounty creator
  task-title: string-ascii,    // Title (max 100 chars)
  task-details: string-ascii,  // Description (max 500 chars)
  reward-pool: uint,           // Minimum reward target
  pledged-total: uint,         // Total pledged amount
  expiry-block: uint,          // Expiration block height
  open-status: bool,           // Whether bounty accepts pledges
  claimed-status: bool,        // Whether reward was claimed
  winner: principal            // Designated winner address
}
```

#### Pledges Map
Tracks individual pledge details:
```clarity
{
  bounty-id: uint,
  backer: principal
} => {
  pledge-amount: uint,
  pledge-time: uint
}
```

#### Backer Pledges Map
Stores cumulative pledge amounts per backer per bounty:
```clarity
{bounty-id, backer} => total-pledged-amount
```

#### Bounty Backers Map
Lists all backers for each bounty (max 100):
```clarity
bounty-id => list<principal>
```

## Public Functions

### Creating Bounties

#### `post-bounty`
Creates a new bounty with specified parameters.

**Parameters:**
- `task-title` (string-ascii 100): Bounty title
- `task-details` (string-ascii 500): Task description
- `reward-pool` (uint): Minimum reward target
- `expiry-block` (uint): Block height when bounty expires
- `winner` (principal): Designated winner address

**Returns:** Bounty ID (uint)

**Requirements:**
- Reward pool must be greater than 0
- Expiry block must be in the future

**Example:**
```clarity
(post-bounty 
  "Build DeFi Dashboard" 
  "Create a responsive dashboard showing token prices and TVL data"
  u1000000 
  u150000 
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Contributing to Bounties

#### `pledge-to-bounty`
Add funds to an existing bounty's reward pool.

**Parameters:**
- `bounty-id` (uint): Target bounty ID
- `amount` (uint): STX amount to pledge

**Returns:** Success boolean

**Requirements:**
- Bounty must exist and be open
- Bounty must not be expired
- Amount must be greater than 0
- Caller must have sufficient STX balance

**Example:**
```clarity
(pledge-to-bounty u1 u500000)
```

### Completing Bounties

#### `release-bounty`
Release the bounty reward to the winner.

**Parameters:**
- `bounty-id` (uint): Bounty to release

**Returns:** Success boolean

**Requirements:**
- Caller must be bounty issuer or system owner
- Bounty must be open
- Pledged total must meet or exceed reward pool
- Automatically deducts 2.5% service charge

**Payout Distribution:**
- Winner receives: `pledged-total - service-charge`
- System owner receives: `service-charge`

**Example:**
```clarity
(release-bounty u1)
```

### Canceling Bounties

#### `revoke-bounty`
Close a bounty without releasing rewards.

**Parameters:**
- `bounty-id` (uint): Bounty to revoke

**Returns:** Success boolean

**Requirements:**
- Caller must be bounty issuer or system owner
- Bounty must be open and unclaimed

**Example:**
```clarity
(revoke-bounty u1)
```

#### `return-all-pledges`
Refund all backers for a revoked or expired bounty.

**Parameters:**
- `bounty-id` (uint): Bounty ID

**Returns:** Success boolean

**Requirements:**
- Caller must be bounty issuer or system owner
- Bounty must be closed but unclaimed
- Bounty must be expired OR pledged total below reward pool

**Example:**
```clarity
(return-all-pledges u1)
```

#### `reclaim-pledge`
Individual backer reclaims their pledge.

**Parameters:**
- `bounty-id` (uint): Bounty ID

**Returns:** Success boolean

**Requirements:**
- Caller must have a pledge amount greater than 0
- Bounty must be closed but unclaimed

**Example:**
```clarity
(reclaim-pledge u1)
```

## Read-Only Functions

### `get-bounty`
Retrieves complete bounty details.
```clarity
(get-bounty u1)
```

### `get-pledge`
Gets specific pledge information.
```clarity
(get-pledge u1 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### `get-backer-pledge`
Returns total pledged amount by a backer for a bounty.
```clarity
(get-backer-pledge u1 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### `get-bounty-backers`
Lists all backers for a bounty.
```clarity
(get-bounty-backers u1)
```

### `get-bounty-index`
Returns the next bounty ID to be created.
```clarity
(get-bounty-index)
```

### `get-service-charge`
Returns current service charge in basis points.
```clarity
(get-service-charge) ;; Returns u250 (2.5%)
```

### `check-bounty-expired`
Checks if a bounty has expired.
```clarity
(check-bounty-expired u1)
```

### `calculate-service-charge`
Calculates service charge for a given amount.
```clarity
(calculate-service-charge u1000000) ;; Returns u25000
```

## Administrative Functions

### `adjust-service-charge`
Modify the platform service charge (owner only).

**Parameters:**
- `new-charge` (uint): New charge in basis points (max 1000 = 10%)

**Example:**
```clarity
(adjust-service-charge u300) ;; Set to 3%
```

### `force-close-bounty`
Forcibly close any bounty (owner only).

**Parameters:**
- `bounty-id` (uint): Bounty to close

**Example:**
```clarity
(force-close-bounty u1)
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `err-owner-access-only` | Operation requires system owner |
| u101 | `err-bounty-not-exists` | Bounty ID not found |
| u102 | `err-permission-denied` | Caller lacks required permissions |
| u103 | `err-amount-error` | Invalid amount (zero or excessive) |
| u104 | `err-bounty-locked` | Bounty is closed |
| u105 | `err-insufficient-rewards` | Pledged amount below reward pool |
| u106 | `err-already-pledged` | Duplicate pledge detected |
| u107 | `err-balance-too-low` | Insufficient STX balance |
| u108 | `err-expired-bounty` | Bounty has expired |
| u109 | `err-still-valid` | Bounty still active/funded |
| u110 | `err-invalid-expiry` | Expiry block is in the past |

## Usage Examples

### Complete Workflow Example

```clarity
;; 1. Create a bounty
(post-bounty 
  "Logo Design" 
  "Design a modern logo for a DeFi protocol with dark theme"
  u2000000
  u145000
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
;; Returns: (ok u1)

;; 2. Multiple users pledge to the bounty
(pledge-to-bounty u1 u1000000) ;; First backer
(pledge-to-bounty u1 u500000)  ;; Second backer
(pledge-to-bounty u1 u600000)  ;; Third backer

;; 3. Check if funding goal met
(get-bounty u1)
;; pledged-total should be u2100000

;; 4. Release the bounty to winner
(release-bounty u1)
;; Winner receives: u2100000 - u52500 = u2047500
;; Owner receives: u52500 (2.5% service charge)
```

### Refund Scenario

```clarity
;; 1. Create bounty
(post-bounty "Task" "Details" u1000000 u145000 'SPWINNER)

;; 2. Pledge insufficient amount
(pledge-to-bounty u1 u500000)

;; 3. Bounty expires (block height > 145000)

;; 4. Issuer revokes the bounty
(revoke-bounty u1)

;; 5. Return all pledges
(return-all-pledges u1)

;; OR backers individually reclaim
(reclaim-pledge u1)
```

## Security Considerations

### Access Control
- Administrative functions restricted to system owner
- Bounty release/revocation limited to issuer or owner
- Individual pledge reclamation restricted to actual pledgers

### State Management
- Bounties have distinct states (open, closed, claimed)
- State transitions are unidirectional and validated
- No double-spending through status checks

### Time-Based Security
- Expiry blocks prevent indefinite bounty hanging
- Block height validation prevents backdating
- Expired bounties cannot receive new pledges

### Financial Safety
- STX transfers use `try!` for automatic rollback on failure
- Service charges calculated before transfers
- Balance checks implicit in STX transfer operations

## Limitations

- Maximum 100 backers per bounty
- Task title limited to 100 ASCII characters
- Task details limited to 500 ASCII characters
- Service charge capped at 10% (1000 basis points)
- Winner address must be specified at creation

## Gas Optimization

- Minimal storage with efficient data structures
- Batch refunds through `fold` operation
- Direct principal comparisons for authorization
- Default values to reduce map lookups

## Future Improvements

Potential enhancements for future versions:
- Multi-winner support with percentage splits
- Milestone-based partial releases
- Dispute resolution mechanism
- Dynamic expiry extension voting
- Reputation system for issuers and winners
- Category tagging and filtering
- Bounty templates for common tasks