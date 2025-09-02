;; STACKS COLLATERALIZED LENDING PROTOCOL (SCLP)
;; Protocol Name: Stacks Collateralized Lending Protocol
;;
;; Description:
;; A decentralized over-collateralized lending protocol built on Stacks that enables users 
;; to deposit STX tokens as collateral and mint USD-denominated loans. The protocol maintains 
;; system stability through automated liquidation mechanisms and real-time health monitoring.
;; Features include dynamic oracle-based pricing, governance controls, and transparent 
;; risk management with minimum 150% collateralization requirements.
;;
;; Core Capabilities:
;; - Over-collateralized STX lending with 150% minimum ratio
;; - Automated liquidation system activated at 130% health ratio
;; - Oracle-integrated dynamic asset pricing
;; - Governance-managed fee structures and protocol parameters
;; - Comprehensive position health tracking and analytics

;; ERROR CODE DEFINITIONS

(define-constant ERR-UNAUTHORIZED-ACCESS u1)
(define-constant ERR-INSUFFICIENT-COLLATERAL u2)
(define-constant ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY u3)
(define-constant ERR-COLLATERAL-RATIO-TOO-LOW u4)
(define-constant ERR-POSITION-NOT-FOUND u5)
(define-constant ERR-POSITION-ALREADY-EXISTS u6)
(define-constant ERR-INVALID-AMOUNT u7)
(define-constant ERR-LIQUIDATION-CONDITIONS-NOT-MET u8)
(define-constant ERR-FEE-EXCEEDS-MAXIMUM u9)
(define-constant ERR-ZERO-AMOUNT-NOT-ALLOWED u10)
(define-constant ERR-INVALID-PRINCIPAL u11)

;; PROTOCOL CONFIGURATION

(define-constant minimum-collateral-ratio u150)
(define-constant liquidation-threshold-ratio u130)
(define-constant maximum-fee-percentage u10)
(define-constant default-borrowing-fee-rate u1)
(define-constant max-uint-value u340282366920938463463374607431768211455)

;; PROTOCOL STATE MANAGEMENT

(define-data-var contract-owner principal tx-sender)
(define-data-var total-collateral-locked uint u0)
(define-data-var total-debt-outstanding uint u0)
(define-data-var active-lending-positions uint u0)
(define-data-var current-fee-rate uint default-borrowing-fee-rate)

;; DATA STRUCTURE DEFINITIONS

;; Individual user lending position data
(define-map lending-position-registry
  { borrower-address: principal }
  {
    deposited-collateral-amount: uint,
    outstanding-loan-amount: uint,
    position-last-updated-block: uint
  }
)

;; Price feed oracle for asset valuation
(define-map price-feed-oracle
  { asset-ticker-symbol: (string-ascii 32) }
  { current-price-usd-cents: uint }
)

;; VALIDATION HELPER FUNCTIONS

;; Validate that a principal is not a burn address or contract address
(define-private (is-valid-user-principal (address principal))
  (and 
    (not (is-eq address 'SP000000000000000000002Q6VF78))
    (not (is-eq address (as-contract tx-sender)))
    (not (is-eq address tx-sender))
  )
)

;; POSITION QUERY FUNCTIONS

;; Retrieve user's current lending position
(define-read-only (get-lending-position-details (borrower-address principal))
  (map-get? lending-position-registry { borrower-address: borrower-address })
)

;; Fetch current STX price from oracle
(define-read-only (get-current-stx-price)
  (default-to u100 
    (get current-price-usd-cents 
      (map-get? price-feed-oracle { asset-ticker-symbol: "STX" })))
)

;; Compute current collateral ratio for position
(define-read-only (compute-position-collateral-ratio (borrower-address principal))
  (let (
    (position-details (get-lending-position-details borrower-address))
  )
  (match position-details
    lending-position
    (let (
      (total-collateral-value-usd (* (get deposited-collateral-amount lending-position) (get-current-stx-price)))
      (total-debt-amount (get outstanding-loan-amount lending-position))
    )
    (if (is-eq total-debt-amount u0)
      u0
      (/ (* total-collateral-value-usd u100) total-debt-amount)))
    u0
  ))
)

;; Calculate maximum available borrowing capacity
(define-read-only (get-maximum-borrowing-capacity (borrower-address principal))
  (let (
    (position-details (get-lending-position-details borrower-address))
  )
  (match position-details
    lending-position
    (let (
      (total-collateral-value-usd (* (get deposited-collateral-amount lending-position) (get-current-stx-price)))
    )
    (/ (* total-collateral-value-usd u100) minimum-collateral-ratio))
    u0
  ))
)

;; Determine if position qualifies for liquidation
(define-read-only (check-liquidation-eligibility (borrower-address principal))
  (let (
    (current-collateral-ratio (compute-position-collateral-ratio borrower-address))
  )
  (and 
    (> current-collateral-ratio u0)
    (< current-collateral-ratio liquidation-threshold-ratio)
  ))
)

;; Calculate position health as percentage of liquidation threshold
(define-read-only (calculate-position-health-score (borrower-address principal))
  (let (
    (current-collateral-ratio (compute-position-collateral-ratio borrower-address))
  )
  (if (is-eq current-collateral-ratio u0)
    u0
    (/ (* current-collateral-ratio u100) liquidation-threshold-ratio)
  ))
)

;; POSITION LIFECYCLE MANAGEMENT

;; Initialize new lending position for user
(define-public (initialize-lending-position)
  (let (
    (position-creator tx-sender)
  )
  ;; Verify user doesn't already have active position
  (asserts! (is-none (get-lending-position-details position-creator)) 
            (err ERR-POSITION-ALREADY-EXISTS))
  
  ;; Create new position with zero balances
  (map-set lending-position-registry
    { borrower-address: position-creator }
    {
      deposited-collateral-amount: u0,
      outstanding-loan-amount: u0,
      position-last-updated-block: stacks-block-height
    }
  )
  
  ;; Increment active position counter
  (var-set active-lending-positions 
           (+ (var-get active-lending-positions) u1))
  (ok true))
)

;; Add STX collateral to existing position
(define-public (add-collateral-deposit (deposit-amount-stx uint))
  (let (
    (depositor-address tx-sender)
    (existing-position (unwrap! (get-lending-position-details depositor-address) 
                               (err ERR-POSITION-NOT-FOUND)))
    (current-collateral-balance (get deposited-collateral-amount existing-position))
  )
  ;; Validate deposit amount is positive
  (asserts! (> deposit-amount-stx u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  ;; Prevent integer overflow conditions
  (asserts! (<= (+ current-collateral-balance deposit-amount-stx) max-uint-value) 
            (err ERR-INVALID-AMOUNT))
  (asserts! (<= (+ (var-get total-collateral-locked) deposit-amount-stx) max-uint-value) 
            (err ERR-INVALID-AMOUNT))
  
  ;; Execute STX transfer to protocol vault
  (try! (stx-transfer? deposit-amount-stx depositor-address (as-contract tx-sender)))
  
  ;; Update position state
  (map-set lending-position-registry
    { borrower-address: depositor-address }
    {
      deposited-collateral-amount: (+ current-collateral-balance deposit-amount-stx),
      outstanding-loan-amount: (get outstanding-loan-amount existing-position),
      position-last-updated-block: stacks-block-height
    }
  )
  
  ;; Update global collateral tracking
  (var-set total-collateral-locked 
           (+ (var-get total-collateral-locked) deposit-amount-stx))
  (ok true))
)

;; Remove excess collateral from position
(define-public (withdraw-excess-collateral (withdrawal-amount-stx uint))
  (let (
    (withdrawer-address tx-sender)
    (existing-position (unwrap! (get-lending-position-details withdrawer-address) 
                               (err ERR-POSITION-NOT-FOUND)))
    (current-collateral-balance (get deposited-collateral-amount existing-position))
    (current-outstanding-debt (get outstanding-loan-amount existing-position))
  )
    ;; Validate withdrawal parameters
    (asserts! (> withdrawal-amount-stx u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
    (asserts! (<= withdrawal-amount-stx current-collateral-balance) 
              (err ERR-INSUFFICIENT-COLLATERAL))
    
    ;; Verify post-withdrawal position safety
    (let (
      (remaining-collateral-after-withdrawal (- current-collateral-balance withdrawal-amount-stx))
      (remaining-collateral-value-usd (* remaining-collateral-after-withdrawal (get-current-stx-price)))
      (post-withdrawal-collateral-ratio (if (is-eq current-outstanding-debt u0)
                                           u0
                                           (/ (* remaining-collateral-value-usd u100) current-outstanding-debt)))
    )
      ;; Ensure position maintains minimum collateral requirements
      (asserts! (or (is-eq current-outstanding-debt u0) 
                    (>= post-withdrawal-collateral-ratio minimum-collateral-ratio)) 
                (err ERR-COLLATERAL-RATIO-TOO-LOW))
      
      ;; Execute STX withdrawal to user
      (try! (as-contract (stx-transfer? withdrawal-amount-stx 
                                       (as-contract tx-sender) 
                                       withdrawer-address)))
      
      ;; Update position state
      (map-set lending-position-registry
        { borrower-address: withdrawer-address }
        {
          deposited-collateral-amount: remaining-collateral-after-withdrawal,
          outstanding-loan-amount: current-outstanding-debt,
          position-last-updated-block: stacks-block-height
        }
      )
      
      ;; Update global collateral tracking
      (var-set total-collateral-locked 
               (- (var-get total-collateral-locked) withdrawal-amount-stx))
      (ok true)
    ))
)

;; LENDING AND REPAYMENT OPERATIONS

;; Issue loan against deposited collateral
(define-public (issue-collateralized-loan (requested-loan-amount uint))
  (let (
    (borrower-address tx-sender)
    (existing-position (unwrap! (get-lending-position-details borrower-address) 
                               (err ERR-POSITION-NOT-FOUND)))
    (current-collateral-balance (get deposited-collateral-amount existing-position))
    (current-debt-balance (get outstanding-loan-amount existing-position))
  )
  ;; Validate loan request parameters
  (asserts! (> requested-loan-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  ;; Prevent integer overflow
  (asserts! (<= (+ current-debt-balance requested-loan-amount) max-uint-value) 
            (err ERR-INVALID-AMOUNT))
  
  ;; Verify collateral sufficiency and protocol capacity
  (let (
    (total-collateral-value-usd (* current-collateral-balance (get-current-stx-price)))
    (maximum-allowable-borrowing (/ (* total-collateral-value-usd u100) minimum-collateral-ratio))
    (total-debt-after-new-loan (+ current-debt-balance requested-loan-amount))
  )
    ;; Ensure loan doesn't exceed collateral capacity
    (asserts! (<= total-debt-after-new-loan maximum-allowable-borrowing) 
              (err ERR-COLLATERAL-RATIO-TOO-LOW))
    
    ;; Verify protocol has sufficient liquidity reserves
    (asserts! (<= requested-loan-amount (stx-get-balance (as-contract tx-sender))) 
              (err ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY))
    
    ;; Disburse loan funds to borrower
    (try! (as-contract (stx-transfer? requested-loan-amount 
                                     (as-contract tx-sender) 
                                     borrower-address)))
    
    ;; Update position state
    (map-set lending-position-registry
      { borrower-address: borrower-address }
      {
        deposited-collateral-amount: current-collateral-balance,
        outstanding-loan-amount: total-debt-after-new-loan,
        position-last-updated-block: stacks-block-height
      }
    )
    
    ;; Update global debt metrics
    (var-set total-debt-outstanding 
             (+ (var-get total-debt-outstanding) requested-loan-amount))
    (ok true)
  ))
)

;; Process loan repayment with fee calculation
(define-public (process-loan-repayment (repayment-amount uint))
  (let (
    (borrower-address tx-sender)
    (existing-position (unwrap! (get-lending-position-details borrower-address) 
                               (err ERR-POSITION-NOT-FOUND)))
    (current-debt-balance (get outstanding-loan-amount existing-position))
  )
  ;; Validate repayment amount
  (asserts! (> repayment-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  ;; Calculate repayment allocation
  (let (
    (effective-repayment-amount (if (> repayment-amount current-debt-balance) 
                                   current-debt-balance 
                                   repayment-amount))
    (calculated-protocol-fee (/ (* effective-repayment-amount (var-get current-fee-rate)) u100))
    (principal-repayment-amount (- effective-repayment-amount calculated-protocol-fee))
  )
    ;; Execute repayment transfer
    (try! (stx-transfer? effective-repayment-amount borrower-address (as-contract tx-sender)))
    
    ;; Update position state
    (map-set lending-position-registry
      { borrower-address: borrower-address }
      {
        deposited-collateral-amount: (get deposited-collateral-amount existing-position),
        outstanding-loan-amount: (- current-debt-balance principal-repayment-amount),
        position-last-updated-block: stacks-block-height
      }
    )
    
    ;; Update global debt tracking
    (var-set total-debt-outstanding 
             (- (var-get total-debt-outstanding) principal-repayment-amount))
    (ok true)
  ))
)

;; LIQUIDATION MECHANISM

;; Execute liquidation of undercollateralized position
(define-public (execute-position-liquidation (target-borrower-address principal))
  (let (
    (liquidator-address tx-sender)
  )
  ;; SECURITY FIX: Validate the target borrower address
  (asserts! (is-valid-user-principal target-borrower-address) (err ERR-INVALID-PRINCIPAL))
  
  (let (
    (target-lending-position (unwrap! (get-lending-position-details target-borrower-address) 
                                     (err ERR-POSITION-NOT-FOUND)))
    (collateral-amount-to-seize (get deposited-collateral-amount target-lending-position))
    (debt-amount-to-cover (get outstanding-loan-amount target-lending-position))
  )
  ;; Validate position has liquidatable assets
  (asserts! (> collateral-amount-to-seize u0) (err ERR-INVALID-AMOUNT))
  (asserts! (> debt-amount-to-cover u0) (err ERR-INVALID-AMOUNT))
  
  ;; Verify liquidation conditions are met
  (let (
    (total-collateral-value-usd (* collateral-amount-to-seize (get-current-stx-price)))
    (current-collateral-ratio (/ (* total-collateral-value-usd u100) debt-amount-to-cover))
  )
    ;; Position must be below liquidation threshold
    (asserts! (< current-collateral-ratio liquidation-threshold-ratio) 
              (err ERR-LIQUIDATION-CONDITIONS-NOT-MET))
    
    ;; Liquidator covers outstanding debt
    (try! (stx-transfer? debt-amount-to-cover liquidator-address (as-contract tx-sender)))
    
    ;; Liquidator receives collateral (includes liquidation incentive)
    (try! (as-contract (stx-transfer? collateral-amount-to-seize 
                                     (as-contract tx-sender) 
                                     liquidator-address)))
    
    ;; Reset liquidated position
    (map-set lending-position-registry
      { borrower-address: target-borrower-address }
      {
        deposited-collateral-amount: u0,
        outstanding-loan-amount: u0,
        position-last-updated-block: stacks-block-height
      }
    )
    
    ;; Update global protocol metrics
    (var-set total-collateral-locked 
             (- (var-get total-collateral-locked) collateral-amount-to-seize))
    (var-set total-debt-outstanding 
             (- (var-get total-debt-outstanding) debt-amount-to-cover))
    (ok true)
  ))
  ))

;; GOVERNANCE AND ADMINISTRATION

;; Update oracle price for specified asset
(define-public (update-oracle-asset-price (asset-ticker-symbol (string-ascii 32)) (new-price-usd-cents uint))
  (begin
    ;; Verify caller has administrative privileges
    (asserts! (is-eq tx-sender (var-get contract-owner)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    ;; Validate price and symbol parameters
    (asserts! (> new-price-usd-cents u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
    (asserts! (> (len asset-ticker-symbol) u0) (err ERR-INVALID-AMOUNT))
    
    ;; Update oracle price feed
    (map-set price-feed-oracle 
      { asset-ticker-symbol: asset-ticker-symbol } 
      { current-price-usd-cents: new-price-usd-cents }
    )
    (ok true)
  )
)

;; Modify protocol fee structure
(define-public (adjust-protocol-fee-rate (new-fee-percentage uint))
  (begin
    ;; Verify caller has administrative privileges
    (asserts! (is-eq tx-sender (var-get contract-owner)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    ;; Enforce maximum fee constraints
    (asserts! (<= new-fee-percentage maximum-fee-percentage) 
              (err ERR-FEE-EXCEEDS-MAXIMUM))
    
    ;; Apply new fee rate
    (var-set current-fee-rate new-fee-percentage)
    (ok true))
)

;; Transfer contract ownership to new administrator
(define-public (transfer-contract-ownership (new-contract-owner principal))
  (begin
    ;; Verify caller is current owner
    (asserts! (is-eq tx-sender (var-get contract-owner)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    ;; Validate new owner is a valid principal
    (asserts! (is-valid-user-principal new-contract-owner) 
              (err ERR-INVALID-PRINCIPAL))
    
    ;; Execute ownership transfer
    (var-set contract-owner new-contract-owner)
    (ok true))
)

;; ANALYTICS AND REPORTING

;; Retrieve comprehensive protocol statistics
(define-read-only (get-comprehensive-protocol-metrics)
  {
    total-collateral-value-locked: (var-get total-collateral-locked),
    total-outstanding-debt-amount: (var-get total-debt-outstanding),
    number-of-active-positions: (var-get active-lending-positions),
    current-protocol-fee-rate: (var-get current-fee-rate),
    contract-administrator: (var-get contract-owner),
    protocol-utilization-percentage: (calculate-protocol-utilization-rate),
    current-stx-price-usd-cents: (get-current-stx-price)
  }
)

;; Calculate overall protocol utilization rate
(define-read-only (calculate-protocol-utilization-rate)
  (let (
    (total-collateral-value-usd (* (var-get total-collateral-locked) (get-current-stx-price)))
    (total-outstanding-debt (var-get total-debt-outstanding))
  )
  (if (is-eq total-collateral-value-usd u0)
    u0
    (/ (* total-outstanding-debt u100) total-collateral-value-usd)
  ))
)

;; Generate detailed position analysis report
(define-read-only (generate-position-analysis-report (borrower-address principal))
  (let (
    (position-details (get-lending-position-details borrower-address))
  )
  (match position-details
    lending-position
    {
      current-collateral-stx-balance: (get deposited-collateral-amount lending-position),
      current-outstanding-debt-amount: (get outstanding-loan-amount lending-position),
      position-last-updated-at-block: (get position-last-updated-block lending-position),
      position-health-score-percentage: (calculate-position-health-score borrower-address),
      current-collateral-ratio-percentage: (compute-position-collateral-ratio borrower-address),
      remaining-borrowing-capacity: (get-maximum-borrowing-capacity borrower-address),
      position-liquidation-eligible: (check-liquidation-eligibility borrower-address)
    }
    {
      current-collateral-stx-balance: u0,
      current-outstanding-debt-amount: u0,
      position-last-updated-at-block: u0,
      position-health-score-percentage: u0,
      current-collateral-ratio-percentage: u0,
      remaining-borrowing-capacity: u0,
      position-liquidation-eligible: false
    }
  ))
)