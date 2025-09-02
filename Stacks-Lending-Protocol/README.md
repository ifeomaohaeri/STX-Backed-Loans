# Stacks Collateralized Lending Protocol (SCLP)

## Overview

The Stacks Collateralized Lending Protocol is a decentralized over-collateralized lending system built on the Stacks blockchain. Users can deposit STX tokens as collateral and mint USD-denominated loans while maintaining system stability through automated liquidation mechanisms and real-time health monitoring.

## Key Features

- **Over-collateralized lending** with 150% minimum collateral ratio
- **Automated liquidation system** triggered at 130% health ratio
- **Oracle-integrated pricing** for dynamic asset valuation
- **Governance controls** for fee structures and protocol parameters
- **Comprehensive position tracking** and analytics
- **Risk management** with transparent liquidation mechanisms

## Protocol Parameters

- **Minimum Collateral Ratio**: 150%
- **Liquidation Threshold**: 130%
- **Maximum Fee Percentage**: 10%
- **Default Borrowing Fee**: 1%

## Core Functions

### Position Management

#### `initialize-lending-position()`
Creates a new lending position for the caller with zero balances. Each user can only have one active position.

**Returns**: `(ok true)` on success

**Errors**:
- `ERR-POSITION-ALREADY-EXISTS` if user already has a position

#### `add-collateral-deposit(deposit-amount-stx)`
Adds STX collateral to an existing position.

**Parameters**:
- `deposit-amount-stx` (uint): Amount of STX to deposit

**Returns**: `(ok true)` on success

**Errors**:
- `ERR-POSITION-NOT-FOUND` if no position exists
- `ERR-ZERO-AMOUNT-NOT-ALLOWED` if amount is zero
- `ERR-INVALID-AMOUNT` if overflow would occur

#### `withdraw-excess-collateral(withdrawal-amount-stx)`
Removes excess collateral while maintaining minimum collateral requirements.

**Parameters**:
- `withdrawal-amount-stx` (uint): Amount of STX to withdraw

**Returns**: `(ok true)` on success

**Errors**:
- `ERR-POSITION-NOT-FOUND` if no position exists
- `ERR-INSUFFICIENT-COLLATERAL` if withdrawal exceeds balance
- `ERR-COLLATERAL-RATIO-TOO-LOW` if withdrawal would violate minimum ratio

### Lending Operations

#### `issue-collateralized-loan(requested-loan-amount)`
Issues a loan against deposited collateral, ensuring minimum collateralization requirements.

**Parameters**:
- `requested-loan-amount` (uint): USD loan amount requested

**Returns**: `(ok true)` on success

**Errors**:
- `ERR-POSITION-NOT-FOUND` if no position exists
- `ERR-COLLATERAL-RATIO-TOO-LOW` if insufficient collateral
- `ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY` if protocol lacks funds

#### `process-loan-repayment(repayment-amount)`
Processes loan repayment with automatic fee calculation.

**Parameters**:
- `repayment-amount` (uint): Amount to repay

**Returns**: `(ok true)` on success

**Errors**:
- `ERR-POSITION-NOT-FOUND` if no position exists
- `ERR-ZERO-AMOUNT-NOT-ALLOWED` if amount is zero

### Liquidation

#### `execute-position-liquidation(target-borrower-address)`
Liquidates undercollateralized positions. Liquidators cover the debt and receive the collateral.

**Parameters**:
- `target-borrower-address` (principal): Address of position to liquidate

**Returns**: `(ok true)` on success

**Errors**:
- `ERR-POSITION-NOT-FOUND` if position doesn't exist
- `ERR-LIQUIDATION-CONDITIONS-NOT-MET` if position is still healthy

## Read-Only Functions

### Position Analytics

#### `get-lending-position-details(borrower-address)`
Returns complete position information for a borrower.

#### `compute-position-collateral-ratio(borrower-address)`
Calculates current collateral ratio as a percentage.

#### `get-maximum-borrowing-capacity(borrower-address)`
Determines maximum USD amount that can be borrowed.

#### `check-liquidation-eligibility(borrower-address)`
Returns true if position is eligible for liquidation.

#### `calculate-position-health-score(borrower-address)`
Returns position health as percentage of liquidation threshold.

#### `generate-position-analysis-report(borrower-address)`
Provides comprehensive position analytics including health metrics and borrowing capacity.

### Protocol Analytics

#### `get-comprehensive-protocol-metrics()`
Returns overall protocol statistics including total collateral, debt, and utilization rates.

#### `calculate-protocol-utilization-rate()`
Calculates protocol-wide utilization as percentage of total collateral value.

#### `get-current-stx-price()`
Retrieves current STX price from oracle (defaults to $1.00 if not set).

## Administrative Functions

### Oracle Management

#### `update-oracle-asset-price(asset-ticker-symbol, new-price-usd-cents)`
Updates asset price in the oracle system. Only callable by contract owner.

**Parameters**:
- `asset-ticker-symbol` (string-ascii 32): Asset symbol (e.g., "STX")
- `new-price-usd-cents` (uint): New price in USD cents

### Fee Management

#### `adjust-protocol-fee-rate(new-fee-percentage)`
Modifies the protocol borrowing fee rate. Only callable by contract owner.

**Parameters**:
- `new-fee-percentage` (uint): New fee rate (0-10%)

### Ownership

#### `transfer-contract-ownership(new-contract-owner)`
Transfers contract ownership to a new administrator.

**Parameters**:
- `new-contract-owner` (principal): New owner address

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1 | ERR-UNAUTHORIZED-ACCESS | Caller lacks required permissions |
| u2 | ERR-INSUFFICIENT-COLLATERAL | Not enough collateral for operation |
| u3 | ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY | Protocol lacks funds for loan |
| u4 | ERR-COLLATERAL-RATIO-TOO-LOW | Would violate minimum ratio |
| u5 | ERR-POSITION-NOT-FOUND | Position doesn't exist |
| u6 | ERR-POSITION-ALREADY-EXISTS | User already has position |
| u7 | ERR-INVALID-AMOUNT | Invalid amount parameter |
| u8 | ERR-LIQUIDATION-CONDITIONS-NOT-MET | Position not eligible for liquidation |
| u9 | ERR-FEE-EXCEEDS-MAXIMUM | Fee rate above maximum allowed |
| u10 | ERR-ZERO-AMOUNT-NOT-ALLOWED | Zero amounts not permitted |

## Usage Workflow

### For Borrowers

1. **Initialize Position**: Call `initialize-lending-position()` to create your lending position
2. **Deposit Collateral**: Use `add-collateral-deposit()` to add STX collateral
3. **Borrow Funds**: Call `issue-collateralized-loan()` to mint loans against collateral
4. **Monitor Health**: Use read-only functions to track position health
5. **Repay Loans**: Use `process-loan-repayment()` to reduce debt
6. **Withdraw Collateral**: Call `withdraw-excess-collateral()` to remove excess collateral

### For Liquidators

1. **Monitor Positions**: Use `check-liquidation-eligibility()` to find liquidatable positions
2. **Execute Liquidation**: Call `execute-position-liquidation()` to liquidate unhealthy positions
3. **Receive Rewards**: Automatically receive collateral in exchange for covering debt

### For Administrators

1. **Update Prices**: Use `update-oracle-asset-price()` to maintain accurate pricing
2. **Adjust Fees**: Call `adjust-protocol-fee-rate()` to modify borrowing costs
3. **Monitor Protocol**: Use analytics functions to track protocol health

## Security Considerations

- All positions require minimum 150% collateralization
- Automated liquidation prevents protocol insolvency
- Oracle price feeds must be regularly updated
- Administrative functions are restricted to contract owner
- Integer overflow protection throughout
- Comprehensive input validation

## Risk Factors

- **Price volatility** of STX can trigger liquidations
- **Oracle dependency** for accurate asset pricing
- **Smart contract risk** inherent to DeFi protocols
- **Liquidation risk** when collateral ratio falls below threshold