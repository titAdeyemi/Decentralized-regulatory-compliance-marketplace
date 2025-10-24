;; Compliance Service Coordinator Contract
;; Manages compliance service listings, provider matching, engagement coordination, and payment settlement

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-invalid-params (err u106))
(define-constant err-milestone-not-complete (err u107))

;; Status constants
(define-constant status-active u1)
(define-constant status-in-progress u2)
(define-constant status-completed u3)
(define-constant status-disputed u4)
(define-constant status-cancelled u5)

;; Data Variables
(define-data-var provider-nonce uint u0)
(define-data-var service-nonce uint u0)
(define-data-var engagement-nonce uint u0)
(define-data-var requirement-nonce uint u0)
(define-data-var platform-fee-percentage uint u250) ;; 2.5% in basis points

;; Data Maps

;; Provider Registry
(define-map providers
  principal
  {
    name: (string-ascii 100),
    registered-at: uint,
    total-engagements: uint,
    completed-engagements: uint,
    total-earned: uint,
    reputation-score: uint,
    is-active: bool
  }
)

;; Provider Jurisdictions (separate map for list storage)
(define-map provider-jurisdictions
  { provider: principal, index: uint }
  (string-ascii 50)
)

;; Provider Specializations
(define-map provider-specializations
  { provider: principal, index: uint }
  (string-ascii 100)
)

;; Service Listings
(define-map services
  uint
  {
    provider: principal,
    service-type: (string-ascii 100),
    jurisdiction: (string-ascii 50),
    price: uint,
    estimated-duration: uint,
    status: uint,
    created-at: uint
  }
)

;; Client Requirements
(define-map requirements
  uint
  {
    client: principal,
    jurisdiction: (string-ascii 50),
    regulation-type: (string-ascii 100),
    budget: uint,
    deadline: uint,
    status: uint,
    created-at: uint
  }
)

;; Engagements
(define-map engagements
  uint
  {
    client: principal,
    provider: principal,
    service-id: uint,
    requirement-id: uint,
    total-amount: uint,
    amount-paid: uint,
    status: uint,
    started-at: uint,
    completed-at: (optional uint)
  }
)

;; Milestones for engagements
(define-map milestones
  { engagement-id: uint, milestone-id: uint }
  {
    description: (string-ascii 200),
    amount: uint,
    is-completed: bool,
    completed-at: (optional uint)
  }
)

;; Escrow holdings
(define-map escrow
  uint
  uint
)

;; Reviews
(define-map reviews
  { engagement-id: uint }
  {
    rating: uint,
    feedback: (string-ascii 500),
    created-at: uint
  }
)

;; Read-only functions

(define-read-only (get-provider (provider principal))
  (map-get? providers provider)
)

(define-read-only (get-service (service-id uint))
  (map-get? services service-id)
)

(define-read-only (get-requirement (requirement-id uint))
  (map-get? requirements requirement-id)
)

(define-read-only (get-engagement (engagement-id uint))
  (map-get? engagements engagement-id)
)

(define-read-only (get-milestone (engagement-id uint) (milestone-id uint))
  (map-get? milestones { engagement-id: engagement-id, milestone-id: milestone-id })
)

(define-read-only (get-escrow-balance (engagement-id uint))
  (default-to u0 (map-get? escrow engagement-id))
)

(define-read-only (get-review (engagement-id uint))
  (map-get? reviews { engagement-id: engagement-id })
)

(define-read-only (get-provider-jurisdiction (provider principal) (index uint))
  (map-get? provider-jurisdictions { provider: provider, index: index })
)

(define-read-only (get-provider-specialization (provider principal) (index uint))
  (map-get? provider-specializations { provider: provider, index: index })
)

(define-read-only (get-platform-fee-percentage)
  (var-get platform-fee-percentage)
)

(define-read-only (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u10000)
)

;; Public functions

;; Register as a compliance provider
(define-public (register-provider (name (string-ascii 100)))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? providers caller)) err-already-exists)
    (ok (map-set providers caller {
      name: name,
      registered-at: block-height,
      total-engagements: u0,
      completed-engagements: u0,
      total-earned: u0,
      reputation-score: u100,
      is-active: true
    }))
  )
)

;; Add jurisdiction to provider profile
(define-public (add-jurisdiction (jurisdiction (string-ascii 50)) (index uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-some (map-get? providers caller)) err-not-found)
    (ok (map-set provider-jurisdictions 
      { provider: caller, index: index }
      jurisdiction
    ))
  )
)

;; Add specialization to provider profile
(define-public (add-specialization (specialization (string-ascii 100)) (index uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-some (map-get? providers caller)) err-not-found)
    (ok (map-set provider-specializations
      { provider: caller, index: index }
      specialization
    ))
  )
)

;; List a compliance service
(define-public (list-service 
  (service-type (string-ascii 100))
  (jurisdiction (string-ascii 50))
  (price uint)
  (estimated-duration uint))
  (let
    (
      (caller tx-sender)
      (service-id (+ (var-get service-nonce) u1))
    )
    (asserts! (is-some (map-get? providers caller)) err-not-found)
    (asserts! (> price u0) err-invalid-params)
    (map-set services service-id {
      provider: caller,
      service-type: service-type,
      jurisdiction: jurisdiction,
      price: price,
      estimated-duration: estimated-duration,
      status: status-active,
      created-at: block-height
    })
    (var-set service-nonce service-id)
    (ok service-id)
  )
)

;; Post a compliance requirement
(define-public (post-requirement
  (jurisdiction (string-ascii 50))
  (regulation-type (string-ascii 100))
  (budget uint)
  (deadline uint))
  (let
    (
      (caller tx-sender)
      (requirement-id (+ (var-get requirement-nonce) u1))
    )
    (asserts! (> budget u0) err-invalid-params)
    (asserts! (> deadline block-height) err-invalid-params)
    (map-set requirements requirement-id {
      client: caller,
      jurisdiction: jurisdiction,
      regulation-type: regulation-type,
      budget: budget,
      deadline: deadline,
      status: status-active,
      created-at: block-height
    })
    (var-set requirement-nonce requirement-id)
    (ok requirement-id)
  )
)

;; Create engagement between client and provider
(define-public (create-engagement
  (provider principal)
  (service-id uint)
  (requirement-id uint)
  (total-amount uint))
  (let
    (
      (caller tx-sender)
      (engagement-id (+ (var-get engagement-nonce) u1))
      (service (unwrap! (map-get? services service-id) err-not-found))
      (requirement (unwrap! (map-get? requirements requirement-id) err-not-found))
    )
    (asserts! (is-eq (get client requirement) caller) err-unauthorized)
    (asserts! (is-eq (get provider service) provider) err-invalid-params)
    (asserts! (is-eq (get status service) status-active) err-invalid-status)
    (asserts! (is-eq (get status requirement) status-active) err-invalid-status)
    (asserts! (>= (get budget requirement) total-amount) err-invalid-params)
    
    ;; Transfer funds to escrow
    (try! (stx-transfer? total-amount caller (as-contract tx-sender)))
    
    ;; Create engagement
    (map-set engagements engagement-id {
      client: caller,
      provider: provider,
      service-id: service-id,
      requirement-id: requirement-id,
      total-amount: total-amount,
      amount-paid: u0,
      status: status-in-progress,
      started-at: block-height,
      completed-at: none
    })
    
    ;; Set escrow balance
    (map-set escrow engagement-id total-amount)
    
    ;; Update service and requirement status
    (map-set services service-id (merge service { status: status-in-progress }))
    (map-set requirements requirement-id (merge requirement { status: status-in-progress }))
    
    ;; Update provider stats
    (match (map-get? providers provider)
      provider-data
        (map-set providers provider (merge provider-data {
          total-engagements: (+ (get total-engagements provider-data) u1)
        }))
      false
    )
    
    (var-set engagement-nonce engagement-id)
    (ok engagement-id)
  )
)

;; Add milestone to engagement
(define-public (add-milestone
  (engagement-id uint)
  (milestone-id uint)
  (description (string-ascii 200))
  (amount uint))
  (let
    (
      (caller tx-sender)
      (engagement (unwrap! (map-get? engagements engagement-id) err-not-found))
    )
    (asserts! (or (is-eq caller (get client engagement)) (is-eq caller (get provider engagement))) err-unauthorized)
    (asserts! (is-eq (get status engagement) status-in-progress) err-invalid-status)
    (ok (map-set milestones
      { engagement-id: engagement-id, milestone-id: milestone-id }
      {
        description: description,
        amount: amount,
        is-completed: false,
        completed-at: none
      }
    ))
  )
)

;; Mark milestone as complete
(define-public (complete-milestone (engagement-id uint) (milestone-id uint))
  (let
    (
      (caller tx-sender)
      (engagement (unwrap! (map-get? engagements engagement-id) err-not-found))
      (milestone (unwrap! (map-get? milestones { engagement-id: engagement-id, milestone-id: milestone-id }) err-not-found))
    )
    (asserts! (is-eq caller (get provider engagement)) err-unauthorized)
    (asserts! (not (get is-completed milestone)) err-invalid-status)
    (ok (map-set milestones
      { engagement-id: engagement-id, milestone-id: milestone-id }
      (merge milestone {
        is-completed: true,
        completed-at: (some block-height)
      })
    ))
  )
)

;; Release payment for completed milestone
(define-public (release-milestone-payment (engagement-id uint) (milestone-id uint))
  (let
    (
      (caller tx-sender)
      (engagement (unwrap! (map-get? engagements engagement-id) err-not-found))
      (milestone (unwrap! (map-get? milestones { engagement-id: engagement-id, milestone-id: milestone-id }) err-not-found))
      (escrow-balance (unwrap! (map-get? escrow engagement-id) err-not-found))
      (payment-amount (get amount milestone))
      (platform-fee (calculate-platform-fee payment-amount))
      (provider-payment (- payment-amount platform-fee))
    )
    (asserts! (is-eq caller (get client engagement)) err-unauthorized)
    (asserts! (get is-completed milestone) err-milestone-not-complete)
    (asserts! (>= escrow-balance payment-amount) err-insufficient-funds)
    
    ;; Transfer payment to provider
    (try! (as-contract (stx-transfer? provider-payment tx-sender (get provider engagement))))
    
    ;; Transfer platform fee to contract owner
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    ;; Update escrow balance
    (map-set escrow engagement-id (- escrow-balance payment-amount))
    
    ;; Update engagement
    (map-set engagements engagement-id (merge engagement {
      amount-paid: (+ (get amount-paid engagement) payment-amount)
    }))
    
    ;; Update provider earnings
    (match (map-get? providers (get provider engagement))
      provider-data
        (map-set providers (get provider engagement) (merge provider-data {
          total-earned: (+ (get total-earned provider-data) provider-payment)
        }))
      false
    )
    
    (ok true)
  )
)

;; Complete engagement
(define-public (complete-engagement (engagement-id uint))
  (let
    (
      (caller tx-sender)
      (engagement (unwrap! (map-get? engagements engagement-id) err-not-found))
    )
    (asserts! (is-eq caller (get client engagement)) err-unauthorized)
    (asserts! (is-eq (get status engagement) status-in-progress) err-invalid-status)
    
    ;; Update engagement status
    (map-set engagements engagement-id (merge engagement {
      status: status-completed,
      completed-at: (some block-height)
    }))
    
    ;; Update provider stats
    (match (map-get? providers (get provider engagement))
      provider-data
        (map-set providers (get provider engagement) (merge provider-data {
          completed-engagements: (+ (get completed-engagements provider-data) u1)
        }))
      false
    )
    
    (ok true)
  )
)

;; Submit review for completed engagement
(define-public (submit-review
  (engagement-id uint)
  (rating uint)
  (feedback (string-ascii 500)))
  (let
    (
      (caller tx-sender)
      (engagement (unwrap! (map-get? engagements engagement-id) err-not-found))
    )
    (asserts! (is-eq caller (get client engagement)) err-unauthorized)
    (asserts! (is-eq (get status engagement) status-completed) err-invalid-status)
    (asserts! (<= rating u100) err-invalid-params)
    (ok (map-set reviews
      { engagement-id: engagement-id }
      {
        rating: rating,
        feedback: feedback,
        created-at: block-height
      }
    ))
  )
)

;; Update provider status
(define-public (update-provider-status (is-active bool))
  (let
    (
      (caller tx-sender)
      (provider-data (unwrap! (map-get? providers caller) err-not-found))
    )
    (ok (map-set providers caller (merge provider-data { is-active: is-active })))
  )
)

;; Admin function to update platform fee
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-params) ;; Max 10%
    (ok (var-set platform-fee-percentage new-fee))
  )
)


;; title: compliance-service-coordinator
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

