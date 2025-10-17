;; Mining Equipment Insurance Smart Contract
;; A decentralized insurance system for mining operations that automates coverage management,
;; premium collection, risk-based pricing, claims submission, independent assessment workflows,
;; and instant payout distribution for approved claims related to equipment damage or loss.

;; Initialize contract administrator and define error response codes
(define-constant contract-administrator tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-POLICY-NOT-FOUND (err u101))
(define-constant ERR-POLICY-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-CONTRACT-FUNDS (err u103))
(define-constant ERR-POLICY-EXPIRED (err u104))
(define-constant ERR-POLICY-NOT-ACTIVE (err u105))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u106))
(define-constant ERR-INVALID-CLAIM-DATA (err u107))
(define-constant ERR-PREMIUM-PAYMENT-OVERDUE (err u108))
(define-constant ERR-INVALID-AMOUNT-PROVIDED (err u109))
(define-constant ERR-UNAUTHORIZED-ACCESS (err u110))
(define-constant ERR-INVALID-INPUT-DATA (err u111))

;; Track sequential policy and claim identifiers plus total reserves
(define-data-var policy-sequence-counter uint u1)
(define-data-var claim-sequence-counter uint u1)
(define-data-var insurance-fund-reserves uint u0)
(define-data-var minimum-premium-threshold uint u1000000)

;; Define policy lifecycle states
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-EXPIRED u2)
(define-constant STATUS-CANCELLED u3)

;; Define claim processing states
(define-constant CLAIM-PENDING u1)
(define-constant CLAIM-APPROVED u2)
(define-constant CLAIM-REJECTED u3)
(define-constant CLAIM-PAID u4)

;; Define operational risk categories for premium calculation
(define-constant RISK-LOW u1)
(define-constant RISK-MEDIUM u2)
(define-constant RISK-HIGH u3)

;; Store comprehensive policy data for each issued insurance contract
(define-map coverage-policies
    { policy-id: uint }
    {
        insured-party: principal,
        maximum-coverage: uint,
        recurring-premium: uint,
        risk-category: uint,
        activation-height: uint,
        expiration-height: uint,
        policy-state: uint,
        operation-location: (string-ascii 100),
        equipment-valuation: uint,
        recent-payment-height: uint
    }
)

;; Store detailed claim information for damage incidents
(define-map damage-claims
    { claim-id: uint }
    {
        associated-policy: uint,
        claimant-address: principal,
        compensation-requested: uint,
        damage-description: (string-ascii 500),
        incident-height: uint,
        filing-height: uint,
        claim-state: uint,
        reviewing-assessor: (optional principal),
        authorized-compensation: uint
    }
)

;; Track payment history for audit and verification purposes
(define-map payment-ledger
    { policy-ref: uint, payment-number: uint }
    {
        payment-value: uint,
        transaction-height: uint,
        period-start: uint,
        period-end: uint
    }
)

;; Maintain authorized assessors who can approve or deny claims
(define-map assessor-registry
    { assessor-address: principal }
    { authorization-active: bool }
)

;; Link policyholders to their active coverage contracts
(define-map policyholder-index
    { account-address: principal }
    { active-policy-ids: (list 100 uint) }
)

;; Validate text input contains meaningful content
(define-private (is-valid-text (text-input (string-ascii 500)))
    (> (len text-input) u0)
)

;; Validate location string meets length requirements
(define-private (is-valid-location (location-text (string-ascii 100)))
    (and (> (len location-text) u0) (<= (len location-text) u100))
)

;; Confirm policy identifier exists in system records
(define-private (policy-exists (identifier uint))
    (and (> identifier u0) (< identifier (var-get policy-sequence-counter)))
)

;; Confirm claim identifier exists in system records
(define-private (claim-exists (identifier uint))
    (and (> identifier u0) (< identifier (var-get claim-sequence-counter)))
)

;; Ensure address is valid external account not contract itself
(define-private (is-valid-account (account principal))
    (not (is-eq account (as-contract tx-sender)))
)

;; Calculate monthly premium based on coverage amount, risk level, and duration
(define-private (compute-premium (coverage uint) (risk uint) (duration uint))
    (let
        (
            (base-rate (/ coverage u100))
            (risk-multiplier 
                (if (is-eq risk RISK-LOW) u1
                (if (is-eq risk RISK-MEDIUM) u2 u3)))
            (time-factor duration)
        )
        (* base-rate (* risk-multiplier (/ time-factor u2100)))
    )
)

;; Check if policy is currently active and within coverage period
(define-private (is-policy-valid (identifier uint))
    (match (map-get? coverage-policies { policy-id: identifier })
        policy-data 
        (and 
            (is-eq (get policy-state policy-data) STATUS-ACTIVE)
            (< block-height (get expiration-height policy-data))
        )
        false
    )
)

;; Verify premium payments are current within grace period
(define-private (payments-current (identifier uint))
    (match (map-get? coverage-policies { policy-id: identifier })
        policy-data
        (let
            (
                (blocks-per-month u4320)
                (last-payment (get recent-payment-height policy-data))
                (grace-period u1440)
            )
            (< (- block-height last-payment) (+ blocks-per-month grace-period))
        )
        false
    )
)

;; Add newly created policy to holder's portfolio
(define-private (link-policy-to-holder (holder principal) (identifier uint))
    (let
        (
            (current-policies 
                (default-to 
                    (list) 
                    (get active-policy-ids (map-get? policyholder-index { account-address: holder }))
                )
            )
            (updated-policies (unwrap! (as-max-len? (append current-policies identifier) u100) (err u999)))
        )
        (begin
            (map-set policyholder-index 
                { account-address: holder }
                { active-policy-ids: updated-policies }
            )
            (ok true)
        )
    )
)

;; Issue new mining equipment insurance policy with specified parameters
(define-public (establish-coverage 
    (coverage-amount uint) 
    (operational-risk uint) 
    (coverage-period uint) 
    (site-location (string-ascii 100))
    (equipment-value uint)
)
    (let
        (
            (validated-location site-location)
            (new-policy-id (var-get policy-sequence-counter))
            (premium-cost (compute-premium coverage-amount operational-risk coverage-period))
            (start-height block-height)
            (end-height (+ block-height coverage-period))
        )
        (asserts! (> coverage-amount u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (>= equipment-value u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (>= premium-cost (var-get minimum-premium-threshold)) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (or (is-eq operational-risk RISK-LOW) 
                     (or (is-eq operational-risk RISK-MEDIUM) (is-eq operational-risk RISK-HIGH))) 
                 ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (is-valid-location validated-location) ERR-INVALID-INPUT-DATA)
        (asserts! (> coverage-period u0) ERR-INVALID-AMOUNT-PROVIDED)
        
        (try! (stx-transfer? premium-cost tx-sender (as-contract tx-sender)))
        
        (map-set coverage-policies
            { policy-id: new-policy-id }
            {
                insured-party: tx-sender,
                maximum-coverage: coverage-amount,
                recurring-premium: premium-cost,
                risk-category: operational-risk,
                activation-height: start-height,
                expiration-height: end-height,
                policy-state: STATUS-ACTIVE,
                operation-location: validated-location,
                equipment-valuation: equipment-value,
                recent-payment-height: block-height
            }
        )
        
        (try! (link-policy-to-holder tx-sender new-policy-id))
        
        (var-set insurance-fund-reserves (+ (var-get insurance-fund-reserves) premium-cost))
        (var-set policy-sequence-counter (+ new-policy-id u1))
        
        (ok new-policy-id)
    )
)

;; Submit monthly premium payment to maintain active coverage
(define-public (remit-premium (identifier uint))
    (let
        (
            (validated-id identifier)
        )
        (asserts! (policy-exists validated-id) ERR-INVALID-INPUT-DATA)
        
        (match (map-get? coverage-policies { policy-id: validated-id })
            policy-data
            (let
                (
                    (amount (get recurring-premium policy-data))
                    (holder (get insured-party policy-data))
                )
                (asserts! (is-eq tx-sender holder) ERR-UNAUTHORIZED-ACCESS)
                (asserts! (is-eq (get policy-state policy-data) STATUS-ACTIVE) ERR-POLICY-NOT-ACTIVE)
                (asserts! (< block-height (get expiration-height policy-data)) ERR-POLICY-EXPIRED)
                
                (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
                
                (map-set coverage-policies
                    { policy-id: validated-id }
                    (merge policy-data { recent-payment-height: block-height })
                )
                
                (var-set insurance-fund-reserves (+ (var-get insurance-fund-reserves) amount))
                
                (ok true)
            )
            ERR-POLICY-NOT-FOUND
        )
    )
)

;; File claim for equipment damage or loss under active policy
(define-public (file-damage-claim 
    (identifier uint) 
    (compensation-amount uint) 
    (incident-details (string-ascii 500))
    (incident-block uint)
)
    (let
        (
            (validated-id identifier)
            (validated-details incident-details)
            (new-claim-id (var-get claim-sequence-counter))
        )
        (asserts! (policy-exists validated-id) ERR-INVALID-INPUT-DATA)
        (asserts! (is-valid-text validated-details) ERR-INVALID-INPUT-DATA)
        (asserts! (> compensation-amount u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (<= incident-block block-height) ERR-INVALID-CLAIM-DATA)
        
        (asserts! (is-some (map-get? coverage-policies { policy-id: validated-id })) ERR-POLICY-NOT-FOUND)
        (asserts! (is-policy-valid validated-id) ERR-POLICY-NOT-ACTIVE)
        (asserts! (payments-current validated-id) ERR-PREMIUM-PAYMENT-OVERDUE)
        
        (let
            (
                (policy-data (unwrap! (map-get? coverage-policies { policy-id: validated-id }) ERR-POLICY-NOT-FOUND))
            )
            (asserts! (is-eq tx-sender (get insured-party policy-data)) ERR-UNAUTHORIZED-ACCESS)
            (asserts! (<= compensation-amount (get maximum-coverage policy-data)) ERR-INVALID-AMOUNT-PROVIDED)
            (asserts! (>= incident-block (get activation-height policy-data)) ERR-INVALID-CLAIM-DATA)
            (asserts! (<= incident-block (get expiration-height policy-data)) ERR-INVALID-CLAIM-DATA)
            
            (map-set damage-claims
                { claim-id: new-claim-id }
                {
                    associated-policy: validated-id,
                    claimant-address: tx-sender,
                    compensation-requested: compensation-amount,
                    damage-description: validated-details,
                    incident-height: incident-block,
                    filing-height: block-height,
                    claim-state: CLAIM-PENDING,
                    reviewing-assessor: none,
                    authorized-compensation: u0
                }
            )
            
            (var-set claim-sequence-counter (+ new-claim-id u1))
            (ok new-claim-id)
        )
    )
)

;; Authorize account to assess and approve insurance claims
(define-public (authorize-assessor (assessor principal))
    (let
        (
            (validated-assessor assessor)
        )
        (asserts! (is-eq tx-sender contract-administrator) ERR-OWNER-ONLY)
        (asserts! (is-valid-account validated-assessor) ERR-INVALID-INPUT-DATA)
        
        (map-set assessor-registry { assessor-address: validated-assessor } { authorization-active: true })
        (ok true)
    )
)

;; Review claim and determine approval status with payout amount
(define-public (evaluate-claim (identifier uint) (approve bool) (payout uint))
    (let
        (
            (validated-id identifier)
        )
        (asserts! (claim-exists validated-id) ERR-INVALID-INPUT-DATA)
        (asserts! (>= payout u0) ERR-INVALID-AMOUNT-PROVIDED)
        
        (match (map-get? damage-claims { claim-id: validated-id })
            claim-data
            (begin
                (asserts! (default-to false (get authorization-active (map-get? assessor-registry { assessor-address: tx-sender }))) ERR-UNAUTHORIZED-ACCESS)
                (asserts! (is-eq (get claim-state claim-data) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
                
                (let
                    (
                        (new-state (if approve CLAIM-APPROVED CLAIM-REJECTED))
                        (final-payout (if approve payout u0))
                    )
                    (asserts! (<= payout (get compensation-requested claim-data)) ERR-INVALID-AMOUNT-PROVIDED)
                    
                    (map-set damage-claims
                        { claim-id: validated-id }
                        (merge claim-data {
                            claim-state: new-state,
                            reviewing-assessor: (some tx-sender),
                            authorized-compensation: final-payout
                        })
                    )
                    
                    (if (and approve (> final-payout u0))
                        (disburse-claim-payment validated-id)
                        (ok true)
                    )
                )
            )
            ERR-POLICY-NOT-FOUND
        )
    )
)

;; Transfer approved claim payment to policyholder
(define-private (disburse-claim-payment (identifier uint))
    (match (map-get? damage-claims { claim-id: identifier })
        claim-data
        (begin
            (asserts! (is-eq (get claim-state claim-data) CLAIM-APPROVED) ERR-INVALID-CLAIM-DATA)
            (asserts! (>= (var-get insurance-fund-reserves) (get authorized-compensation claim-data)) ERR-INSUFFICIENT-CONTRACT-FUNDS)
            
            (try! (as-contract (stx-transfer? (get authorized-compensation claim-data) tx-sender (get claimant-address claim-data))))
            
            (map-set damage-claims
                { claim-id: identifier }
                (merge claim-data { claim-state: CLAIM-PAID })
            )
            
            (var-set insurance-fund-reserves (- (var-get insurance-fund-reserves) (get authorized-compensation claim-data)))
            
            (ok true)
        )
        ERR-POLICY-NOT-FOUND
    )
)

;; Terminate active policy before expiration date
(define-public (terminate-coverage (identifier uint))
    (let
        (
            (validated-id identifier)
        )
        (asserts! (policy-exists validated-id) ERR-INVALID-INPUT-DATA)
        
        (match (map-get? coverage-policies { policy-id: validated-id })
            policy-data
            (begin
                (asserts! (is-eq tx-sender (get insured-party policy-data)) ERR-UNAUTHORIZED-ACCESS)
                (asserts! (is-eq (get policy-state policy-data) STATUS-ACTIVE) ERR-POLICY-NOT-ACTIVE)
                
                (map-set coverage-policies
                    { policy-id: validated-id }
                    (merge policy-data { policy-state: STATUS-CANCELLED })
                )
                
                (ok true)
            )
            ERR-POLICY-NOT-FOUND
        )
    )
)

;; Query complete policy information by identifier
(define-read-only (fetch-policy-data (identifier uint))
    (map-get? coverage-policies { policy-id: identifier })
)

;; Query complete claim information by identifier
(define-read-only (fetch-claim-data (identifier uint))
    (map-get? damage-claims { claim-id: identifier })
)

;; Retrieve all active policies for specific account
(define-read-only (fetch-holder-policies (holder principal))
    (get active-policy-ids (map-get? policyholder-index { account-address: holder }))
)

;; Check if account has assessor authorization
(define-read-only (check-assessor-status (assessor principal))
    (default-to false (get authorization-active (map-get? assessor-registry { assessor-address: assessor })))
)

;; Return current total insurance fund balance
(define-read-only (fetch-fund-balance)
    (var-get insurance-fund-reserves)
)

;; Return next policy identifier to be assigned
(define-read-only (fetch-next-policy-id)
    (var-get policy-sequence-counter)
)

;; Return next claim identifier to be assigned
(define-read-only (fetch-next-claim-id)
    (var-get claim-sequence-counter)
)

;; Verify policy is active with current premium payments
(define-read-only (validate-coverage-status (identifier uint))
    (let
        (
            (validated-id identifier)
        )
        (and (is-policy-valid validated-id) (payments-current validated-id))
    )
)

;; Calculate premium estimate for proposed coverage parameters
(define-read-only (estimate-premium (coverage uint) (risk uint) (duration uint))
    (compute-premium coverage risk duration)
)

;; Withdraw funds from insurance reserves (administrator only)
(define-public (extract-funds (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-administrator) ERR-OWNER-ONLY)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT-PROVIDED)
        (asserts! (<= amount (var-get insurance-fund-reserves)) ERR-INSUFFICIENT-CONTRACT-FUNDS)
        
        (try! (as-contract (stx-transfer? amount tx-sender contract-administrator)))
        (var-set insurance-fund-reserves (- (var-get insurance-fund-reserves) amount))
        
        (ok amount)
    )
)

;; Adjust minimum required premium threshold (administrator only)
(define-public (adjust-minimum-premium (new-threshold uint))
    (let
        (
            (validated-threshold new-threshold)
        )
        (asserts! (is-eq tx-sender contract-administrator) ERR-OWNER-ONLY)
        (asserts! (> validated-threshold u0) ERR-INVALID-AMOUNT-PROVIDED)
        
        (var-set minimum-premium-threshold validated-threshold)
        (ok true)
    )
)