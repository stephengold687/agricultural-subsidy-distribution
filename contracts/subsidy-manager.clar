;; Agricultural Subsidy Distribution Smart Contract
;; Transparent and corruption-free subsidy distribution system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-already-registered (err u102))
(define-constant err-not-registered (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-insufficient-budget (err u105))
(define-constant err-program-not-found (err u106))
(define-constant err-program-inactive (err u107))
(define-constant err-already-claimed (err u108))
(define-constant err-not-eligible (err u109))
(define-constant err-invalid-program (err u110))
(define-constant err-program-expired (err u111))
(define-constant err-invalid-data (err u112))
(define-constant err-update-failed (err u113))

;; Data Variables
(define-data-var program-counter uint u0)
(define-data-var total-distributed uint u0)
(define-data-var total-farmers uint u0)
(define-data-var total-programs uint u0)

;; Data Maps

;; Administrators map - stores government officials authorized to manage programs
(define-map administrators
  principal
  {
    authorized: bool,
    registered-at: uint,
    programs-created: uint
  }
)

;; Farmers registry - stores farmer profile data
(define-map farmers
  principal
  {
    name: (string-ascii 100),
    farm-size: uint,
    location: (string-ascii 100),
    crop-type: (string-ascii 50),
    registered-at: uint,
    active: bool,
    total-received: uint,
    subsidy-count: uint
  }
)

;; Subsidy programs - stores details of each subsidy program
(define-map subsidy-programs
  uint
  {
    program-name: (string-ascii 100),
    creator: principal,
    total-budget: uint,
    remaining-budget: uint,
    amount-per-farmer: uint,
    min-farm-size: uint,
    crop-type-required: (string-ascii 50),
    start-block: uint,
    end-block: uint,
    active: bool,
    beneficiaries: uint
  }
)

;; Subsidy claims - tracks which farmer claimed from which program
(define-map subsidy-claims
  { farmer: principal, program-id: uint }
  {
    claimed: bool,
    amount: uint,
    claim-block: uint,
    verified-by: principal
  }
)

;; Farmer eligibility - tracks eligibility verification status
(define-map farmer-eligibility
  { farmer: principal, program-id: uint }
  {
    eligible: bool,
    verified-by: principal,
    verified-at: uint
  }
)

;; Payment history - complete audit trail
(define-map payment-history
  { farmer: principal, transaction-id: uint }
  {
    program-id: uint,
    amount: uint,
    timestamp: uint,
    status: (string-ascii 20)
  }
)

;; Private Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

;; Check if caller is authorized administrator
(define-private (is-administrator (caller principal))
  (match (map-get? administrators caller)
    admin (get authorized admin)
    false
  )
)

;; Check if farmer is registered
(define-private (is-farmer-registered (farmer principal))
  (is-some (map-get? farmers farmer))
)

;; Check if program exists and is active
(define-private (is-program-active (program-id uint) (current-height uint))
  (match (map-get? subsidy-programs program-id)
    program (and (get active program) (<= current-height (get end-block program)))
    false
  )
)

;; Public Functions

;; Register a new administrator
(define-public (register-administrator (admin principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-none (map-get? administrators admin)) err-already-registered)
    (ok (map-set administrators admin {
      authorized: true,
      registered-at: stacks-block-height,
      programs-created: u0
    }))
  )
)

;; Revoke administrator access
(define-public (revoke-administrator (admin principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (match (map-get? administrators admin)
      existing-admin
        (ok (map-set administrators admin (merge existing-admin { authorized: false })))
      err-not-registered
    )
  )
)

;; Register a new farmer
(define-public (register-farmer 
  (name (string-ascii 100))
  (farm-size uint)
  (location (string-ascii 100))
  (crop-type (string-ascii 50))
)
  (begin
    (asserts! (> farm-size u0) err-invalid-data)
    (asserts! (> (len name) u0) err-invalid-data)
    (asserts! (is-none (map-get? farmers tx-sender)) err-already-registered)
    (map-set farmers tx-sender {
      name: name,
      farm-size: farm-size,
      location: location,
      crop-type: crop-type,
      registered-at: stacks-block-height,
      active: true,
      total-received: u0,
      subsidy-count: u0
    })
    (var-set total-farmers (+ (var-get total-farmers) u1))
    (ok true)
  )
)

;; Update farmer profile
(define-public (update-farmer-profile
  (farm-size uint)
  (location (string-ascii 100))
  (crop-type (string-ascii 50))
)
  (begin
    (asserts! (is-farmer-registered tx-sender) err-not-registered)
    (asserts! (> farm-size u0) err-invalid-data)
    (match (map-get? farmers tx-sender)
      farmer
        (ok (map-set farmers tx-sender (merge farmer {
          farm-size: farm-size,
          location: location,
          crop-type: crop-type
        })))
      err-not-registered
    )
  )
)

;; Create a new subsidy program
(define-public (create-subsidy-program
  (program-name (string-ascii 100))
  (total-budget uint)
  (amount-per-farmer uint)
  (min-farm-size uint)
  (crop-type-required (string-ascii 50))
  (duration-blocks uint)
)
  (let
    (
      (program-id (+ (var-get program-counter) u1))
      (end-block (+ stacks-block-height duration-blocks))
    )
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (> total-budget u0) err-invalid-amount)
    (asserts! (> amount-per-farmer u0) err-invalid-amount)
    (asserts! (> duration-blocks u0) err-invalid-data)
    (asserts! (<= amount-per-farmer total-budget) err-invalid-amount)
    (map-set subsidy-programs program-id {
      program-name: program-name,
      creator: tx-sender,
      total-budget: total-budget,
      remaining-budget: total-budget,
      amount-per-farmer: amount-per-farmer,
      min-farm-size: min-farm-size,
      crop-type-required: crop-type-required,
      start-block: stacks-block-height,
      end-block: end-block,
      active: true,
      beneficiaries: u0
    })
    (var-set program-counter program-id)
    (var-set total-programs (+ (var-get total-programs) u1))
    (match (map-get? administrators tx-sender)
      admin (map-set administrators tx-sender 
        (merge admin { programs-created: (+ (get programs-created admin) u1) }))
      false
    )
    (ok program-id)
  )
)

;; Update program status (activate/deactivate)
(define-public (update-program-status (program-id uint) (active bool))
  (begin
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (match (map-get? subsidy-programs program-id)
      program
        (ok (map-set subsidy-programs program-id (merge program { active: active })))
      err-program-not-found
    )
  )
)

;; Verify farmer eligibility for a program
(define-public (verify-farmer-eligibility (farmer principal) (program-id uint))
  (let
    (
      (farmer-data (unwrap! (map-get? farmers farmer) err-not-registered))
      (program-data (unwrap! (map-get? subsidy-programs program-id) err-program-not-found))
    )
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (get active program-data) err-program-inactive)
    (asserts! (>= (get farm-size farmer-data) (get min-farm-size program-data)) err-not-eligible)
    (map-set farmer-eligibility { farmer: farmer, program-id: program-id } {
      eligible: true,
      verified-by: tx-sender,
      verified-at: stacks-block-height
    })
    (ok true)
  )
)

;; Claim subsidy from a program
(define-public (claim-subsidy (program-id uint))
  (let
    (
      (farmer-data (unwrap! (map-get? farmers tx-sender) err-not-registered))
      (program-data (unwrap! (map-get? subsidy-programs program-id) err-program-not-found))
      (eligibility (unwrap! (map-get? farmer-eligibility { farmer: tx-sender, program-id: program-id }) err-not-eligible))
      (amount (get amount-per-farmer program-data))
    )
    (asserts! (get active farmer-data) err-not-registered)
    (asserts! (get active program-data) err-program-inactive)
    (asserts! (<= stacks-block-height (get end-block program-data)) err-program-expired)
    (asserts! (get eligible eligibility) err-not-eligible)
    (asserts! (>= (get remaining-budget program-data) amount) err-insufficient-budget)
    (asserts! (is-none (map-get? subsidy-claims { farmer: tx-sender, program-id: program-id })) err-already-claimed)
    
    ;; Record the claim
    (map-set subsidy-claims { farmer: tx-sender, program-id: program-id } {
      claimed: true,
      amount: amount,
      claim-block: stacks-block-height,
      verified-by: (get verified-by eligibility)
    })
    
    ;; Update program budget and beneficiaries
    (map-set subsidy-programs program-id (merge program-data {
      remaining-budget: (- (get remaining-budget program-data) amount),
      beneficiaries: (+ (get beneficiaries program-data) u1)
    }))
    
    ;; Update farmer statistics
    (map-set farmers tx-sender (merge farmer-data {
      total-received: (+ (get total-received farmer-data) amount),
      subsidy-count: (+ (get subsidy-count farmer-data) u1)
    }))
    
    ;; Update global statistics
    (var-set total-distributed (+ (var-get total-distributed) amount))
    
    (ok amount)
  )
)

;; Read-only Functions

;; Get farmer details
(define-read-only (get-farmer-details (farmer principal))
  (ok (map-get? farmers farmer))
)

;; Get program information
(define-read-only (get-program-info (program-id uint))
  (ok (map-get? subsidy-programs program-id))
)

;; Get claim status
(define-read-only (get-claim-status (farmer principal) (program-id uint))
  (ok (map-get? subsidy-claims { farmer: farmer, program-id: program-id }))
)

;; Get eligibility status
(define-read-only (get-eligibility-status (farmer principal) (program-id uint))
  (ok (map-get? farmer-eligibility { farmer: farmer, program-id: program-id }))
)

;; Check if user is administrator
(define-read-only (check-administrator (admin principal))
  (ok (is-administrator admin))
)

;; Get administrator details
(define-read-only (get-administrator-details (admin principal))
  (ok (map-get? administrators admin))
)

;; Get global statistics
(define-read-only (get-global-statistics)
  (ok {
    total-distributed: (var-get total-distributed),
    total-farmers: (var-get total-farmers),
    total-programs: (var-get total-programs),
    program-counter: (var-get program-counter)
  })
)

;; Get program budget status
(define-read-only (get-program-budget (program-id uint))
  (match (map-get? subsidy-programs program-id)
    program
      (ok {
        total-budget: (get total-budget program),
        remaining-budget: (get remaining-budget program),
        beneficiaries: (get beneficiaries program),
        amount-per-farmer: (get amount-per-farmer program)
      })
    err-program-not-found
  )
)

;; Check program eligibility for a farmer
(define-read-only (check-program-eligibility (farmer principal) (program-id uint))
  (match (map-get? farmers farmer)
    farmer-data
      (match (map-get? subsidy-programs program-id)
        program-data
          (ok {
            meets-farm-size: (>= (get farm-size farmer-data) (get min-farm-size program-data)),
            is-active: (get active program-data),
            has-budget: (>= (get remaining-budget program-data) (get amount-per-farmer program-data)),
            not-expired: (<= stacks-block-height (get end-block program-data))
          })
        err-program-not-found
      )
    err-not-registered
  )
)

;; title: subsidy-manager
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

