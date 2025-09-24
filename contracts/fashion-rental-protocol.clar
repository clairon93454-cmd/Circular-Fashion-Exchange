;; Fashion Rental Protocol Contract
;; Automated fashion rental system with damage assessment and cleaning coordination

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-RENTAL-NOT-FOUND (err u301))
(define-constant ERR-ITEM-NOT-AVAILABLE (err u302))
(define-constant ERR-RENTAL-ACTIVE (err u303))
(define-constant ERR-INVALID-DURATION (err u304))
(define-constant ERR-INSUFFICIENT-DEPOSIT (err u305))
(define-constant ERR-DAMAGE-DISPUTED (err u306))
(define-constant ERR-CLEANING-REQUIRED (err u307))
(define-constant ERR-INVALID-CONDITION (err u308))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Rental status constants
(define-constant RENTAL-STATUS-REQUESTED u1)
(define-constant RENTAL-STATUS-ACTIVE u2)
(define-constant RENTAL-STATUS-RETURNED u3)
(define-constant RENTAL-STATUS-OVERDUE u4)
(define-constant RENTAL-STATUS-COMPLETED u5)
(define-constant RENTAL-STATUS-DISPUTED u6)

;; Item condition constants
(define-constant CONDITION-EXCELLENT u1)
(define-constant CONDITION-GOOD u2)
(define-constant CONDITION-FAIR u3)
(define-constant CONDITION-POOR u4)
(define-constant CONDITION-DAMAGED u5)

;; Damage severity levels
(define-constant DAMAGE-NONE u0)
(define-constant DAMAGE-MINOR u1)
(define-constant DAMAGE-MODERATE u2)
(define-constant DAMAGE-MAJOR u3)
(define-constant DAMAGE-SEVERE u4)

;; Rental items registry
(define-map rental-items
  uint ;; item-id
  {
    owner: principal,
    brand: (string-ascii 50),
    category: (string-ascii 30),
    size: (string-ascii 10),
    color: (string-ascii 20),
    daily-rate: uint,
    deposit-amount: uint,
    current-condition: uint,
    availability: bool,
    total-rentals: uint,
    revenue-earned: uint
  }
)

;; Active rental agreements
(define-map rental-agreements
  uint ;; rental-id
  {
    item-id: uint,
    renter: principal,
    owner: principal,
    start-date: uint,
    end-date: uint,
    daily-rate: uint,
    deposit-paid: uint,
    status: uint,
    pre-rental-condition: uint,
    post-rental-condition: uint
  }
)

;; Damage assessments
(define-map damage-assessments
  {rental-id: uint, assessment-id: uint}
  {
    assessor: principal,
    assessment-date: uint,
    damage-type: (string-ascii 50),
    severity: uint,
    repair-cost: uint,
    photos-hash: (string-ascii 64), ;; IPFS hash for damage photos
    notes: (string-ascii 300)
  }
)

;; Cleaning records
(define-map cleaning-records
  uint ;; rental-id
  {
    cleaning-service: principal,
    cleaning-date: uint,
    cleaning-type: (string-ascii 30), ;; "standard", "deep", "specialized"
    cleaning-cost: uint,
    completion-status: bool
  }
)

;; Dispute records
(define-map dispute-records
  uint ;; rental-id
  {
    disputer: principal,
    dispute-date: uint,
    dispute-reason: (string-ascii 200),
    evidence-hash: (string-ascii 64), ;; IPFS hash for evidence
    mediator: (optional principal),
    resolution: (optional (string-ascii 300)),
    resolved: bool
  }
)

;; Rental history for analytics
(define-map rental-history
  {item-id: uint, rental-sequence: uint}
  {
    renter: principal,
    rental-duration: uint,
    condition-before: uint,
    condition-after: uint,
    total-cost: uint,
    satisfaction-rating: (optional uint) ;; 1-5 stars
  }
)

;; Pricing factors for dynamic pricing
(define-map pricing-factors
  uint ;; item-id
  {
    demand-multiplier: uint, ;; * 100 for precision
    condition-factor: uint, ;; * 100 for precision
    seasonal-adjustment: uint, ;; * 100 for precision
    brand-premium: uint ;; * 100 for precision
  }
)

;; Approved cleaning services
(define-map approved-cleaners
  principal
  {
    name: (string-ascii 50),
    specialties: (list 10 (string-ascii 20)),
    rating: uint, ;; 0-100 scale
    active: bool
  }
)

;; Counters for ID generation
(define-data-var next-item-id uint u1)
(define-data-var next-rental-id uint u1)
(define-map assessment-counters uint uint)
(define-map rental-counters uint uint)

;; Register rental item
(define-public (register-item 
    (brand (string-ascii 50))
    (category (string-ascii 30))
    (size (string-ascii 10))
    (color (string-ascii 20))
    (daily-rate uint)
    (deposit-amount uint)
    (initial-condition uint))
  (let (
    (item-id (var-get next-item-id))
  )
    (asserts! (<= initial-condition CONDITION-DAMAGED) ERR-INVALID-CONDITION)
    (asserts! (> daily-rate u0) ERR-INVALID-DURATION)
    (asserts! (> deposit-amount u0) ERR-INSUFFICIENT-DEPOSIT)
    
    (map-set rental-items item-id {
      owner: tx-sender,
      brand: brand,
      category: category,
      size: size,
      color: color,
      daily-rate: daily-rate,
      deposit-amount: deposit-amount,
      current-condition: initial-condition,
      availability: true,
      total-rentals: u0,
      revenue-earned: u0
    })
    
    (map-set pricing-factors item-id {
      demand-multiplier: u100, ;; 1.00x
      condition-factor: u100,
      seasonal-adjustment: u100,
      brand-premium: u100
    })
    
    (map-set rental-counters item-id u0)
    (var-set next-item-id (+ item-id u1))
    (ok item-id)
  )
)

;; Create rental agreement
(define-public (create-rental 
    (item-id uint)
    (rental-duration uint)
    (deposit-payment uint))
  (let (
    (item (unwrap! (map-get? rental-items item-id) ERR-ITEM-NOT-AVAILABLE))
    (rental-id (var-get next-rental-id))
    (current-rate (calculate-dynamic-rate item-id))
  )
    (asserts! (get availability item) ERR-ITEM-NOT-AVAILABLE)
    (asserts! (> rental-duration u0) ERR-INVALID-DURATION)
    (asserts! (>= deposit-payment (get deposit-amount item)) ERR-INSUFFICIENT-DEPOSIT)
    
    (map-set rental-agreements rental-id {
      item-id: item-id,
      renter: tx-sender,
      owner: (get owner item),
      start-date: stacks-block-height,
      end-date: (+ stacks-block-height rental-duration),
      daily-rate: current-rate,
      deposit-paid: deposit-payment,
      status: RENTAL-STATUS-ACTIVE,
      pre-rental-condition: (get current-condition item),
      post-rental-condition: u0
    })
    
    ;; Mark item as unavailable
    (map-set rental-items item-id
      (merge item {availability: false})
    )
    
    (map-set assessment-counters rental-id u0)
    (var-set next-rental-id (+ rental-id u1))
    (ok rental-id)
  )
)

;; Return rental item with condition assessment
(define-public (return-item 
    (rental-id uint)
    (return-condition uint)
    (self-reported-issues (string-ascii 200)))
  (let (
    (rental (unwrap! (map-get? rental-agreements rental-id) ERR-RENTAL-NOT-FOUND))
    (item (unwrap! (map-get? rental-items (get item-id rental)) ERR-ITEM-NOT-AVAILABLE))
  )
    (asserts! (is-eq tx-sender (get renter rental)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status rental) RENTAL-STATUS-ACTIVE) ERR-RENTAL-ACTIVE)
    (asserts! (<= return-condition CONDITION-DAMAGED) ERR-INVALID-CONDITION)
    
    ;; Update rental agreement
    (map-set rental-agreements rental-id
      (merge rental {
        status: RENTAL-STATUS-RETURNED,
        post-rental-condition: return-condition
      })
    )
    
    ;; Determine if cleaning is required
    (let (
      (cleaning-required (or 
        (> return-condition CONDITION-GOOD)
        (> (len self-reported-issues) u0)
      ))
    )
      (if cleaning-required
        (begin
          (map-set rental-agreements rental-id
            (merge rental {status: RENTAL-STATUS-DISPUTED})
          )
          ERR-CLEANING-REQUIRED
        )
        (begin
          (complete-rental rental-id)
          (ok true)
        )
      )
    )
  )
)

;; Assess damage to rental item
(define-public (assess-damage 
    (rental-id uint)
    (damage-type (string-ascii 50))
    (severity uint)
    (repair-cost uint)
    (photos-hash (string-ascii 64))
    (notes (string-ascii 300)))
  (let (
    (rental (unwrap! (map-get? rental-agreements rental-id) ERR-RENTAL-NOT-FOUND))
    (assessment-seq (default-to u0 (map-get? assessment-counters rental-id)))
  )
    (asserts! (or (is-eq tx-sender (get owner rental))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (asserts! (<= severity DAMAGE-SEVERE) ERR-INVALID-CONDITION)
    
    (map-set damage-assessments 
      {rental-id: rental-id, assessment-id: assessment-seq}
      {
        assessor: tx-sender,
        assessment-date: stacks-block-height,
        damage-type: damage-type,
        severity: severity,
        repair-cost: repair-cost,
        photos-hash: photos-hash,
        notes: notes
      }
    )
    
    (map-set assessment-counters rental-id (+ assessment-seq u1))
    (ok assessment-seq)
  )
)

;; Schedule cleaning service
(define-public (schedule-cleaning 
    (rental-id uint)
    (cleaning-service principal)
    (cleaning-type (string-ascii 30))
    (estimated-cost uint))
  (let (
    (rental (unwrap! (map-get? rental-agreements rental-id) ERR-RENTAL-NOT-FOUND))
    (cleaner (unwrap! (map-get? approved-cleaners cleaning-service) ERR-NOT-AUTHORIZED))
  )
    (asserts! (or (is-eq tx-sender (get owner rental))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (asserts! (get active cleaner) ERR-NOT-AUTHORIZED)
    
    (map-set cleaning-records rental-id {
      cleaning-service: cleaning-service,
      cleaning-date: stacks-block-height,
      cleaning-type: cleaning-type,
      cleaning-cost: estimated-cost,
      completion-status: false
    })
    (ok true)
  )
)

;; Complete cleaning and update item status
(define-public (complete-cleaning (rental-id uint) (final-cost uint))
  (let (
    (rental (unwrap! (map-get? rental-agreements rental-id) ERR-RENTAL-NOT-FOUND))
    (cleaning (unwrap! (map-get? cleaning-records rental-id) ERR-CLEANING-REQUIRED))
  )
    (asserts! (is-eq tx-sender (get cleaning-service cleaning)) ERR-NOT-AUTHORIZED)
    
    (map-set cleaning-records rental-id
      (merge cleaning {
        cleaning-cost: final-cost,
        completion-status: true
      })
    )
    
    (complete-rental rental-id)
    (ok true)
  )
)

;; File dispute for rental
(define-public (file-dispute 
    (rental-id uint)
    (dispute-reason (string-ascii 200))
    (evidence-hash (string-ascii 64)))
  (let (
    (rental (unwrap! (map-get? rental-agreements rental-id) ERR-RENTAL-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get renter rental))
                  (is-eq tx-sender (get owner rental))) ERR-NOT-AUTHORIZED)
    
    (map-set dispute-records rental-id {
      disputer: tx-sender,
      dispute-date: stacks-block-height,
      dispute-reason: dispute-reason,
      evidence-hash: evidence-hash,
      mediator: none,
      resolution: none,
      resolved: false
    })
    
    (map-set rental-agreements rental-id
      (merge rental {status: RENTAL-STATUS-DISPUTED})
    )
    (ok true)
  )
)

;; Calculate dynamic rental rate
(define-private (calculate-dynamic-rate (item-id uint))
  (let (
    (item (unwrap! (map-get? rental-items item-id) u0))
    (factors (default-to 
      {demand-multiplier: u100, condition-factor: u100, seasonal-adjustment: u100, brand-premium: u100}
      (map-get? pricing-factors item-id)))
    (base-rate (get daily-rate item))
  )
    ;; Apply dynamic pricing factors
    (let (
      (demand-adjusted (/ (* base-rate (get demand-multiplier factors)) u100))
      (condition-adjusted (/ (* demand-adjusted (get condition-factor factors)) u100))
      (seasonal-adjusted (/ (* condition-adjusted (get seasonal-adjustment factors)) u100))
      (final-rate (/ (* seasonal-adjusted (get brand-premium factors)) u100))
    )
      final-rate
    )
  )
)

;; Complete rental and update statistics
(define-private (complete-rental (rental-id uint))
  (let (
    (rental (unwrap! (map-get? rental-agreements rental-id) false))
    (item (unwrap! (map-get? rental-items (get item-id rental)) false))
    (rental-seq (default-to u0 (map-get? rental-counters (get item-id rental))))
    (duration (- (get end-date rental) (get start-date rental)))
    (total-cost (* (get daily-rate rental) duration))
  )
    ;; Update rental agreement status
    (map-set rental-agreements rental-id
      (merge rental {status: RENTAL-STATUS-COMPLETED})
    )
    
    ;; Update item statistics
    (map-set rental-items (get item-id rental)
      (merge item {
        availability: true,
        total-rentals: (+ (get total-rentals item) u1),
        revenue-earned: (+ (get revenue-earned item) total-cost),
        current-condition: (get post-rental-condition rental)
      })
    )
    
    ;; Record rental history
    (map-set rental-history
      {item-id: (get item-id rental), rental-sequence: rental-seq}
      {
        renter: (get renter rental),
        rental-duration: duration,
        condition-before: (get pre-rental-condition rental),
        condition-after: (get post-rental-condition rental),
        total-cost: total-cost,
        satisfaction-rating: none
      }
    )
    
    (map-set rental-counters (get item-id rental) (+ rental-seq u1))
    true
  )
)

;; Register approved cleaning service
(define-public (register-cleaner 
    (cleaner principal)
    (name (string-ascii 50))
    (specialties (list 10 (string-ascii 20))))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    
    (map-set approved-cleaners cleaner {
      name: name,
      specialties: specialties,
      rating: u80, ;; default rating
      active: true
    })
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-rental-item (item-id uint))
  (map-get? rental-items item-id)
)

(define-read-only (get-rental-agreement (rental-id uint))
  (map-get? rental-agreements rental-id)
)

(define-read-only (get-damage-assessment (rental-id uint) (assessment-id uint))
  (map-get? damage-assessments {rental-id: rental-id, assessment-id: assessment-id})
)

(define-read-only (get-cleaning-record (rental-id uint))
  (map-get? cleaning-records rental-id)
)

(define-read-only (get-dispute-record (rental-id uint))
  (map-get? dispute-records rental-id)
)

(define-read-only (get-rental-history (item-id uint) (sequence uint))
  (map-get? rental-history {item-id: item-id, rental-sequence: sequence})
)

(define-read-only (get-current-rate (item-id uint))
  (calculate-dynamic-rate item-id)
)

(define-read-only (get-cleaner-info (cleaner principal))
  (map-get? approved-cleaners cleaner)
)

(define-read-only (get-item-availability (item-id uint))
  (match (map-get? rental-items item-id)
    item (get availability item)
    false
  )
)

(define-read-only (get-contract-stats)
  {
    total-items: (- (var-get next-item-id) u1),
    total-rentals: (- (var-get next-rental-id) u1),
    contract-owner: (var-get contract-owner)
  }
)

