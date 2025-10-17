# Mining Equipment Insurance Smart Contract

## Overview

This smart contract implements a decentralized insurance system for mining operations on the Stacks blockchain. It provides automated coverage management, risk-based premium calculation, claims processing, and instant payout distribution for approved claims related to equipment damage or loss.

## Features

- **Automated Policy Management**: Create and manage insurance policies with customizable coverage amounts and durations
- **Risk-Based Pricing**: Dynamic premium calculation based on coverage amount, risk level, and policy duration
- **Claims Processing**: Structured workflow for filing, assessing, and processing damage claims
- **Independent Assessment**: Authorized assessors can review and approve/reject claims
- **Instant Payouts**: Automated distribution of approved claim payments
- **Premium Tracking**: Monitor payment history and policy status
- **Fund Management**: Track insurance reserves and manage contract funds

## Contract Constants

### Error Codes
- `ERR-OWNER-ONLY (u100)`: Operation restricted to contract administrator
- `ERR-POLICY-NOT-FOUND (u101)`: Policy ID does not exist
- `ERR-POLICY-ALREADY-EXISTS (u102)`: Policy already exists for this ID
- `ERR-INSUFFICIENT-CONTRACT-FUNDS (u103)`: Insufficient funds in insurance reserves
- `ERR-POLICY-EXPIRED (u104)`: Policy has expired
- `ERR-POLICY-NOT-ACTIVE (u105)`: Policy is not in active status
- `ERR-CLAIM-ALREADY-PROCESSED (u106)`: Claim has already been processed
- `ERR-INVALID-CLAIM-DATA (u107)`: Invalid claim information provided
- `ERR-PREMIUM-PAYMENT-OVERDUE (u108)`: Premium payment is overdue
- `ERR-INVALID-AMOUNT-PROVIDED (u109)`: Invalid monetary amount
- `ERR-UNAUTHORIZED-ACCESS (u110)`: User not authorized for this operation
- `ERR-INVALID-INPUT-DATA (u111)`: Invalid input parameters

### Policy States
- `STATUS-ACTIVE (u1)`: Policy is currently active
- `STATUS-EXPIRED (u2)`: Policy has expired
- `STATUS-CANCELLED (u3)`: Policy has been cancelled

### Claim States
- `CLAIM-PENDING (u1)`: Claim awaiting assessment
- `CLAIM-APPROVED (u2)`: Claim has been approved
- `CLAIM-REJECTED (u3)`: Claim has been rejected
- `CLAIM-PAID (u4)`: Claim payment has been disbursed

### Risk Categories
- `RISK-LOW (u1)`: Low-risk operations
- `RISK-MEDIUM (u2)`: Medium-risk operations
- `RISK-HIGH (u3)`: High-risk operations

## Core Functions

### Public Functions

#### `establish-coverage`
Creates a new insurance policy for mining equipment.

**Parameters:**
- `coverage-amount`: Maximum coverage limit in microSTX
- `operational-risk`: Risk category (1=Low, 2=Medium, 3=High)
- `coverage-period`: Duration in blocks
- `site-location`: Mining site location (max 100 characters)
- `equipment-value`: Total equipment valuation

**Returns:** Policy ID if successful

**Requirements:**
- Coverage amount must be greater than 0
- Premium must meet minimum threshold
- Valid risk category
- Valid location string
- Coverage period must be positive

#### `remit-premium`
Submits monthly premium payment to maintain active coverage.

**Parameters:**
- `identifier`: Policy ID

**Returns:** Boolean success indicator

**Requirements:**
- Must be called by policy holder
- Policy must be active
- Policy must not be expired

#### `file-damage-claim`
Files a claim for equipment damage or loss.

**Parameters:**
- `identifier`: Policy ID
- `compensation-amount`: Requested compensation in microSTX
- `incident-details`: Description of damage (max 500 characters)
- `incident-block`: Block height when incident occurred

**Returns:** Claim ID if successful

**Requirements:**
- Policy must exist and be valid
- Premium payments must be current
- Compensation must not exceed maximum coverage
- Incident must have occurred during policy period
- Must be filed by policy holder

#### `authorize-assessor`
Grants assessment authorization to an account (administrator only).

**Parameters:**
- `assessor`: Principal address to authorize

**Returns:** Boolean success indicator

**Requirements:**
- Must be called by contract administrator
- Valid account address

#### `evaluate-claim`
Reviews and processes a claim (assessor only).

**Parameters:**
- `identifier`: Claim ID
- `approve`: Boolean approval decision
- `payout`: Approved payout amount

**Returns:** Boolean success indicator

**Requirements:**
- Must be called by authorized assessor
- Claim must be in pending status
- Payout cannot exceed requested amount

#### `terminate-coverage`
Cancels an active policy before expiration.

**Parameters:**
- `identifier`: Policy ID

**Returns:** Boolean success indicator

**Requirements:**
- Must be called by policy holder
- Policy must be active

#### `extract-funds`
Withdraws funds from insurance reserves (administrator only).

**Parameters:**
- `amount`: Amount to withdraw in microSTX

**Returns:** Amount withdrawn

**Requirements:**
- Must be called by contract administrator
- Amount must not exceed available reserves

#### `adjust-minimum-premium`
Updates the minimum premium threshold (administrator only).

**Parameters:**
- `new-threshold`: New minimum premium in microSTX

**Returns:** Boolean success indicator

**Requirements:**
- Must be called by contract administrator
- Threshold must be greater than 0

### Read-Only Functions

#### `fetch-policy-data`
Retrieves complete policy information.

**Parameters:**
- `identifier`: Policy ID

**Returns:** Policy data map or none

#### `fetch-claim-data`
Retrieves complete claim information.

**Parameters:**
- `identifier`: Claim ID

**Returns:** Claim data map or none

#### `fetch-holder-policies`
Returns all active policies for an account.

**Parameters:**
- `holder`: Principal address

**Returns:** List of policy IDs

#### `check-assessor-status`
Verifies if an account is an authorized assessor.

**Parameters:**
- `assessor`: Principal address

**Returns:** Boolean authorization status

#### `fetch-fund-balance`
Returns current insurance fund reserves.

**Returns:** Total reserves in microSTX

#### `fetch-next-policy-id`
Returns the next policy ID to be assigned.

**Returns:** Next policy ID

#### `fetch-next-claim-id`
Returns the next claim ID to be assigned.

**Returns:** Next claim ID

#### `validate-coverage-status`
Checks if a policy is active with current payments.

**Parameters:**
- `identifier`: Policy ID

**Returns:** Boolean validity status

#### `estimate-premium`
Calculates premium for proposed coverage parameters.

**Parameters:**
- `coverage`: Coverage amount
- `risk`: Risk category
- `duration`: Coverage period in blocks

**Returns:** Estimated premium amount

## Premium Calculation

Premium is calculated using the formula:

```
base-rate = coverage-amount / 100
risk-multiplier = 1 (Low), 2 (Medium), or 3 (High)
time-factor = duration-in-blocks
premium = base-rate × risk-multiplier × (time-factor / 2100)
```

## Payment Grace Period

Policies have a grace period of 1,440 blocks (approximately 10 days) after each payment period of 4,320 blocks (approximately 30 days).

## Usage Examples

### Creating a Policy

```clarity
(contract-call? .mining-insurance establish-coverage 
  u100000000  ;; 100 STX coverage
  u2          ;; Medium risk
  u43200      ;; ~300 days coverage
  "North Site Alpha"
  u150000000) ;; 150 STX equipment value
```

### Filing a Claim

```clarity
(contract-call? .mining-insurance file-damage-claim
  u1          ;; Policy ID
  u50000000   ;; 50 STX compensation
  "Excavator hydraulic system failure - major damage"
  u12345)     ;; Incident block height
```

### Paying Premium

```clarity
(contract-call? .mining-insurance remit-premium u1)
```

## Security Considerations

- Only the contract administrator can authorize assessors and withdraw funds
- Policy holders can only file claims for their own policies
- Assessors cannot modify approved or rejected claims
- Claims can only be paid if sufficient reserves exist
- All monetary amounts are validated before processing