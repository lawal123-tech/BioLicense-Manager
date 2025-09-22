;; Automated Synthetic Biology Licensing Smart Contract
;; This contract manages licensing of bioengineered organisms with regulatory compliance

;; Error constants for various validation and access control scenarios
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ORGANISM-NOT-FOUND (err u101))
(define-constant ERR-LICENSE-NOT-FOUND (err u102))
(define-constant ERR-LICENSE-EXPIRED (err u103))
(define-constant ERR-INVALID-PARAMETERS (err u104))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u105))
(define-constant ERR-ORGANISM-ALREADY-EXISTS (err u106))
(define-constant ERR-LICENSE-ALREADY-EXISTS (err u107))
(define-constant ERR-REGULATORY-NOT-APPROVED (err u108))
(define-constant ERR-INVALID-SAFETY-LEVEL (err u109))
(define-constant ERR-TRANSFER-FAILED (err u110))
(define-constant ERR-INVALID-ROYALTY-RATE (err u111))
(define-constant ERR-COMPLIANCE-CHECK-FAILED (err u112))
(define-constant ERR-INVALID-PRINCIPAL (err u113))

;; Contract owner for administrative functions
(define-constant CONTRACT-OWNER tx-sender)

;; Safety level constants for organism classification
(define-constant SAFETY-LEVEL-LOW u1)
(define-constant SAFETY-LEVEL-MEDIUM u2)
(define-constant SAFETY-LEVEL-HIGH u3)
(define-constant SAFETY-LEVEL-CRITICAL u4)

;; License status constants
(define-constant LICENSE-STATUS-ACTIVE u1)
(define-constant LICENSE-STATUS-SUSPENDED u2)
(define-constant LICENSE-STATUS-REVOKED u3)
(define-constant LICENSE-STATUS-EXPIRED u4)

;; Regulatory approval status constants
(define-constant REGULATORY-PENDING u0)
(define-constant REGULATORY-APPROVED u1)
(define-constant REGULATORY-REJECTED u2)

;; Input validation constants
(define-constant MAX-NAME-LENGTH u100)
(define-constant MAX-DESCRIPTION-LENGTH u500)
(define-constant MAX-CONDITIONS-LENGTH u300)
(define-constant MAX-RESTRICTIONS-LENGTH u200)
(define-constant MAX-AUTHORITY-NAME-LENGTH u100)
(define-constant MAX-ROYALTY-RATE u10000) ;; 100% in basis points
(define-constant MIN-DURATION-BLOCKS u1)
(define-constant MAX-DURATION-BLOCKS u525600) ;; ~1 year in blocks
(define-constant MAX-VALIDITY-PERIOD u1051200) ;; ~2 years in blocks

;; Zero principal constant for validation
(define-constant ZERO-PRINCIPAL 'SP000000000000000000002Q6VF78)

;; Data structure for bioengineered organisms
(define-map organisms
  { organism-id: uint }
  {
    creator: principal,
    name: (string-ascii 100),
    description: (string-ascii 500),
    genetic-sequence-hash: (buff 32),
    safety-level: uint,
    regulatory-status: uint,
    creation-block: uint,
    base-license-fee: uint,
    royalty-rate: uint,
    is-active: bool,
    total-licenses-issued: uint
  }
)

;; Data structure for licenses with detailed terms and conditions
(define-map licenses
  { license-id: uint }
  {
    organism-id: uint,
    licensee: principal,
    licensor: principal,
    issue-date: uint,
    expiry-date: uint,
    license-fee: uint,
    royalty-rate: uint,
    usage-restrictions: (string-ascii 200),
    status: uint,
    compliance-verified: bool,
    last-compliance-check: uint
  }
)

;; Mapping to track regulatory approvals for organisms
(define-map regulatory-approvals
  { organism-id: uint, authority: principal }
  {
    approval-date: uint,
    approval-status: uint,
    conditions: (string-ascii 300),
    expiry-date: uint
  }
)

;; Mapping to track license payments and royalties
(define-map license-payments
  { license-id: uint, payment-id: uint }
  {
    amount: uint,
    payment-date: uint,
    payment-type: (string-ascii 20),
    verified: bool
  }
)

;; Mapping for authorized regulatory authorities
(define-map authorized-authorities
  { authority: principal }
  { authorized: bool, authority-name: (string-ascii 100) }
)

;; Data variables for contract state management
(define-data-var next-organism-id uint u1)
(define-data-var next-license-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var contract-paused bool false)
(define-data-var min-safety-compliance-period uint u144) ;; blocks (~24 hours)

;; Input validation helper functions
(define-private (is-valid-string (str (string-ascii 500)) (max-len uint))
  (and (> (len str) u0) (<= (len str) max-len))
)

(define-private (is-valid-principal (principal-to-check principal))
  (not (is-eq principal-to-check ZERO-PRINCIPAL))
)

(define-private (is-valid-authority-name (name (string-ascii 100)))
  (is-valid-string name MAX-AUTHORITY-NAME-LENGTH)
)

(define-private (is-valid-organism-name (name (string-ascii 100)))
  (is-valid-string name MAX-NAME-LENGTH)
)

(define-private (is-valid-description (desc (string-ascii 500)))
  (is-valid-string desc MAX-DESCRIPTION-LENGTH)
)

(define-private (is-valid-conditions (cond (string-ascii 300)))
  (is-valid-string cond MAX-CONDITIONS-LENGTH)
)

(define-private (is-valid-usage-restrictions (restrictions (string-ascii 200)))
  (is-valid-string restrictions MAX-RESTRICTIONS-LENGTH)
)

(define-private (is-valid-safety-level (level uint))
  (and (>= level SAFETY-LEVEL-LOW) (<= level SAFETY-LEVEL-CRITICAL))
)

(define-private (is-valid-royalty-rate (rate uint))
  (<= rate MAX-ROYALTY-RATE)
)

(define-private (is-valid-duration (duration uint))
  (and (>= duration MIN-DURATION-BLOCKS) (<= duration MAX-DURATION-BLOCKS))
)

(define-private (is-valid-validity-period (period uint))
  (and (> period u0) (<= period MAX-VALIDITY-PERIOD))
)

(define-private (is-valid-organism-id (id uint))
  (and (> id u0) (< id (var-get next-organism-id)))
)

(define-private (is-valid-license-id (id uint))
  (and (> id u0) (< id (var-get next-license-id)))
)

(define-private (is-valid-license-status (status uint))
  (or 
    (is-eq status LICENSE-STATUS-ACTIVE)
    (is-eq status LICENSE-STATUS-SUSPENDED)
    (is-eq status LICENSE-STATUS-REVOKED)
  )
)

;; Administrative function to pause/unpause contract operations
(define-public (set-contract-pause (paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-paused paused)
    (ok true)
  )
)

;; Function to authorize regulatory authorities
(define-public (authorize-regulatory-authority (authority principal) (name (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-principal authority) ERR-INVALID-PRINCIPAL)
    (asserts! (is-valid-authority-name name) ERR-INVALID-PARAMETERS)
    (map-set authorized-authorities
      { authority: authority }
      { authorized: true, authority-name: name }
    )
    (ok true)
  )
)

;; Function to register a new bioengineered organism
(define-public (register-organism 
  (name (string-ascii 100))
  (description (string-ascii 500))
  (genetic-sequence-hash (buff 32))
  (safety-level uint)
  (base-license-fee uint)
  (royalty-rate uint))
  (let
    (
      (organism-id (var-get next-organism-id))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-organism-name name) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-description description) ERR-INVALID-PARAMETERS)
    (asserts! (> (len genetic-sequence-hash) u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-safety-level safety-level) ERR-INVALID-SAFETY-LEVEL)
    (asserts! (is-valid-royalty-rate royalty-rate) ERR-INVALID-ROYALTY-RATE)
    (asserts! (> base-license-fee u0) ERR-INVALID-PARAMETERS)
    
    (map-set organisms
      { organism-id: organism-id }
      {
        creator: tx-sender,
        name: name,
        description: description,
        genetic-sequence-hash: genetic-sequence-hash,
        safety-level: safety-level,
        regulatory-status: REGULATORY-PENDING,
        creation-block: block-height,
        base-license-fee: base-license-fee,
        royalty-rate: royalty-rate,
        is-active: true,
        total-licenses-issued: u0
      }
    )
    
    (var-set next-organism-id (+ organism-id u1))
    (ok organism-id)
  )
)

;; Function for regulatory authorities to approve organisms
(define-public (approve-organism 
  (organism-id uint)
  (conditions (string-ascii 300))
  (validity-period uint))
  (let
    (
      (organism (unwrap! (map-get? organisms { organism-id: organism-id }) ERR-ORGANISM-NOT-FOUND))
      (authority-data (unwrap! (map-get? authorized-authorities { authority: tx-sender }) ERR-NOT-AUTHORIZED))
    )
    (asserts! (get authorized authority-data) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-organism-id organism-id) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-conditions conditions) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-validity-period validity-period) ERR-INVALID-PARAMETERS)
    
    (map-set regulatory-approvals
      { organism-id: organism-id, authority: tx-sender }
      {
        approval-date: block-height,
        approval-status: REGULATORY-APPROVED,
        conditions: conditions,
        expiry-date: (+ block-height validity-period)
      }
    )
    
    (map-set organisms
      { organism-id: organism-id }
      (merge organism { regulatory-status: REGULATORY-APPROVED })
    )
    
    (ok true)
  )
)

;; Function to request a license for an organism
(define-public (request-license 
  (organism-id uint)
  (duration-blocks uint)
  (usage-restrictions (string-ascii 200))
  (payment-amount uint))
  (let
    (
      (organism (unwrap! (map-get? organisms { organism-id: organism-id }) ERR-ORGANISM-NOT-FOUND))
      (license-id (var-get next-license-id))
      (required-fee (get base-license-fee organism))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-organism-id organism-id) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-duration duration-blocks) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-usage-restrictions usage-restrictions) ERR-INVALID-PARAMETERS)
    (asserts! (> payment-amount u0) ERR-INVALID-PARAMETERS)
    (asserts! (get is-active organism) ERR-ORGANISM-NOT-FOUND)
    (asserts! (is-eq (get regulatory-status organism) REGULATORY-APPROVED) ERR-REGULATORY-NOT-APPROVED)
    (asserts! (>= payment-amount required-fee) ERR-INSUFFICIENT-PAYMENT)
    
    ;; Transfer payment from licensee to organism creator
    (try! (stx-transfer? payment-amount tx-sender (get creator organism)))
    
    (map-set licenses
      { license-id: license-id }
      {
        organism-id: organism-id,
        licensee: tx-sender,
        licensor: (get creator organism),
        issue-date: block-height,
        expiry-date: (+ block-height duration-blocks),
        license-fee: payment-amount,
        royalty-rate: (get royalty-rate organism),
        usage-restrictions: usage-restrictions,
        status: LICENSE-STATUS-ACTIVE,
        compliance-verified: false,
        last-compliance-check: block-height
      }
    )
    
    ;; Record payment
    (map-set license-payments
      { license-id: license-id, payment-id: (var-get next-payment-id) }
      {
        amount: payment-amount,
        payment-date: block-height,
        payment-type: "LICENSE-FEE",
        verified: true
      }
    )
    
    ;; Update organism statistics
    (map-set organisms
      { organism-id: organism-id }
      (merge organism { total-licenses-issued: (+ (get total-licenses-issued organism) u1) })
    )
    
    (var-set next-license-id (+ license-id u1))
    (var-set next-payment-id (+ (var-get next-payment-id) u1))
    
    (ok license-id)
  )
)

;; Function to pay royalties for ongoing organism usage
(define-public (pay-royalty (license-id uint) (usage-amount uint))
  (let
    (
      (license (unwrap! (map-get? licenses { license-id: license-id }) ERR-LICENSE-NOT-FOUND))
      (royalty-amount (/ (* usage-amount (get royalty-rate license)) u10000))
      (payment-id (var-get next-payment-id))
    )
    (asserts! (is-valid-license-id license-id) ERR-INVALID-PARAMETERS)
    (asserts! (> usage-amount u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-eq tx-sender (get licensee license)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status license) LICENSE-STATUS-ACTIVE) ERR-LICENSE-EXPIRED)
    (asserts! (< block-height (get expiry-date license)) ERR-LICENSE-EXPIRED)
    (asserts! (> royalty-amount u0) ERR-INVALID-PARAMETERS)
    
    ;; Transfer royalty to licensor
    (try! (stx-transfer? royalty-amount tx-sender (get licensor license)))
    
    ;; Record royalty payment
    (map-set license-payments
      { license-id: license-id, payment-id: payment-id }
      {
        amount: royalty-amount,
        payment-date: block-height,
        payment-type: "ROYALTY",
        verified: true
      }
    )
    
    (var-set next-payment-id (+ payment-id u1))
    (ok royalty-amount)
  )
)

;; Function to verify license compliance
(define-public (verify-compliance (license-id uint) (compliance-verified bool))
  (let
    (
      (license (unwrap! (map-get? licenses { license-id: license-id }) ERR-LICENSE-NOT-FOUND))
      (authority-data (map-get? authorized-authorities { authority: tx-sender }))
    )
    (asserts! (is-valid-license-id license-id) ERR-INVALID-PARAMETERS)
    (asserts! 
      (or 
        (is-eq tx-sender (get licensor license))
        (and (is-some authority-data) (get authorized (unwrap-panic authority-data)))
      ) 
      ERR-NOT-AUTHORIZED
    )
    
    (map-set licenses
      { license-id: license-id }
      (merge license { 
        compliance-verified: compliance-verified,
        last-compliance-check: block-height
      })
    )
    
    (ok true)
  )
)

;; Function to suspend or revoke a license
(define-public (update-license-status (license-id uint) (new-status uint))
  (let
    (
      (license (unwrap! (map-get? licenses { license-id: license-id }) ERR-LICENSE-NOT-FOUND))
      (authority-data (map-get? authorized-authorities { authority: tx-sender }))
    )
    (asserts! (is-valid-license-id license-id) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-license-status new-status) ERR-INVALID-PARAMETERS)
    (asserts! 
      (or 
        (is-eq tx-sender (get licensor license))
        (and (is-some authority-data) (get authorized (unwrap-panic authority-data)))
      ) 
      ERR-NOT-AUTHORIZED
    )
    
    (map-set licenses
      { license-id: license-id }
      (merge license { status: new-status })
    )
    
    (ok true)
  )
)

;; Read-only function to get organism information
(define-read-only (get-organism (organism-id uint))
  (map-get? organisms { organism-id: organism-id })
)

;; Read-only function to get license information
(define-read-only (get-license (license-id uint))
  (map-get? licenses { license-id: license-id })
)

;; Read-only function to check if a license is valid and active
(define-read-only (is-license-valid (license-id uint))
  (match (map-get? licenses { license-id: license-id })
    license (and 
      (is-eq (get status license) LICENSE-STATUS-ACTIVE)
      (< block-height (get expiry-date license))
    )
    false
  )
)

;; Read-only function to get regulatory approval information
(define-read-only (get-regulatory-approval (organism-id uint) (authority principal))
  (map-get? regulatory-approvals { organism-id: organism-id, authority: authority })
)

;; Read-only function to check if compliance verification is current
(define-read-only (is-compliance-current (license-id uint))
  (match (map-get? licenses { license-id: license-id })
    license (< (- block-height (get last-compliance-check license)) (var-get min-safety-compliance-period))
    false
  )
)

;; Read-only function to calculate royalty amount for given usage
(define-read-only (calculate-royalty (license-id uint) (usage-amount uint))
  (match (map-get? licenses { license-id: license-id })
    license (ok (/ (* usage-amount (get royalty-rate license)) u10000))
    ERR-LICENSE-NOT-FOUND
  )
)

;; Read-only function to get payment history for a license
(define-read-only (get-payment-info (license-id uint) (payment-id uint))
  (map-get? license-payments { license-id: license-id, payment-id: payment-id })
)

;; Read-only function to check if an authority is authorized
(define-read-only (is-authorized-authority (authority principal))
  (match (map-get? authorized-authorities { authority: authority })
    auth-data (get authorized auth-data)
    false
  )
)

;; Read-only function to get contract status
(define-read-only (get-contract-status)
  {
    paused: (var-get contract-paused),
    next-organism-id: (var-get next-organism-id),
    next-license-id: (var-get next-license-id),
    owner: CONTRACT-OWNER
  }
)