;; Garment Lifecycle Tracking Contract
;; Complete garment journey from production to recycling with sustainability metrics

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-GARMENT-NOT-FOUND (err u101))
(define-constant ERR-GARMENT-EXISTS (err u102))
(define-constant ERR-INVALID-STATUS (err u103))
(define-constant ERR-INVALID-OWNER (err u104))
(define-constant ERR-INVALID-METRICS (err u105))
(define-constant ERR-RECYCLING-NOT-ALLOWED (err u106))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Garment status constants
(define-constant STATUS-PRODUCED u1)
(define-constant STATUS-IN-USE u2)
(define-constant STATUS-RENTAL u3)
(define-constant STATUS-MAINTENANCE u4)
(define-constant STATUS-RECYCLING u5)
(define-constant STATUS-RECYCLED u6)

;; Material type constants
(define-constant MATERIAL-ORGANIC-COTTON u1)
(define-constant MATERIAL-RECYCLED-POLYESTER u2)
(define-constant MATERIAL-HEMP u3)
(define-constant MATERIAL-BAMBOO u4)
(define-constant MATERIAL-CONVENTIONAL u5)

;; Garment registry
(define-map garments
  uint ;; garment-id
  {
    manufacturer: principal,
    current-owner: principal,
    material-type: uint,
    production-date: uint,
    carbon-footprint: uint, ;; in kg CO2e * 100 for precision
    water-usage: uint, ;; in liters
    status: uint,
    use-count: uint,
    recycling-score: uint, ;; 0-100 scale
    sustainability-rating: uint ;; 0-100 scale
  }
)

;; Ownership history tracking
(define-map ownership-history
  {garment-id: uint, sequence: uint}
  {
    previous-owner: principal,
    new-owner: principal,
    transfer-date: uint,
    transfer-type: (string-ascii 20) ;; "sale", "rental", "return", etc.
  }
)

;; Sustainability metrics tracking
(define-map sustainability-metrics
  uint ;; garment-id
  {
    total-co2-saved: uint, ;; compared to new production
    water-saved: uint, ;; liters saved through reuse
    lifecycle-extension: uint, ;; days extended beyond typical lifecycle
    circular-score: uint ;; 0-100 sustainability score
  }
)

;; Usage tracking
(define-map usage-logs
  {garment-id: uint, usage-id: uint}
  {
    user: principal,
    start-date: uint,
    end-date: uint,
    usage-type: (string-ascii 15), ;; "personal", "rental", "display"
    condition-score: uint ;; 0-100 condition after use
  }
)

;; Recycling records
(define-map recycling-records
  uint ;; garment-id
  {
    recycling-facility: principal,
    recycling-date: uint,
    recycling-method: (string-ascii 30),
    material-recovery-rate: uint, ;; percentage * 100
    new-products-created: uint
  }
)

;; Counter for tracking sequences
(define-data-var next-garment-id uint u1)
(define-map ownership-counters uint uint)
(define-map usage-counters uint uint)

;; Register new garment with comprehensive tracking
(define-public (register-garment 
    (manufacturer principal)
    (material-type uint)
    (carbon-footprint uint)
    (water-usage uint)
    (sustainability-rating uint))
  (let (
    (garment-id (var-get next-garment-id))
  )
    (asserts! (or (is-eq tx-sender (var-get contract-owner)) (is-eq tx-sender manufacturer)) ERR-NOT-AUTHORIZED)
    (asserts! (<= material-type MATERIAL-CONVENTIONAL) ERR-INVALID-METRICS)
    (asserts! (<= sustainability-rating u100) ERR-INVALID-METRICS)
    
    (map-set garments garment-id {
      manufacturer: manufacturer,
      current-owner: manufacturer,
      material-type: material-type,
      production-date: stacks-block-height,
      carbon-footprint: carbon-footprint,
      water-usage: water-usage,
      status: STATUS-PRODUCED,
      use-count: u0,
      recycling-score: u0,
      sustainability-rating: sustainability-rating
    })
    
    (map-set ownership-counters garment-id u0)
    (map-set usage-counters garment-id u0)
    
    ;; Initialize sustainability metrics
    (map-set sustainability-metrics garment-id {
      total-co2-saved: u0,
      water-saved: u0,
      lifecycle-extension: u0,
      circular-score: sustainability-rating
    })
    
    (var-set next-garment-id (+ garment-id u1))
    (ok garment-id)
  )
)

;; Transfer ownership with history tracking
(define-public (transfer-ownership 
    (garment-id uint)
    (new-owner principal)
    (transfer-type (string-ascii 20)))
  (let (
    (garment (unwrap! (map-get? garments garment-id) ERR-GARMENT-NOT-FOUND))
    (ownership-seq (default-to u0 (map-get? ownership-counters garment-id)))
  )
    (asserts! (is-eq tx-sender (get current-owner garment)) ERR-NOT-AUTHORIZED)
    
    ;; Record ownership history
    (map-set ownership-history 
      {garment-id: garment-id, sequence: ownership-seq}
      {
        previous-owner: (get current-owner garment),
        new-owner: new-owner,
        transfer-date: stacks-block-height,
        transfer-type: transfer-type
      }
    )
    
    ;; Update garment ownership
    (map-set garments garment-id
      (merge garment {current-owner: new-owner})
    )
    
    (map-set ownership-counters garment-id (+ ownership-seq u1))
    (ok true)
  )
)

;; Update garment status
(define-public (update-status (garment-id uint) (new-status uint))
  (let (
    (garment (unwrap! (map-get? garments garment-id) ERR-GARMENT-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get current-owner garment)) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-status STATUS-RECYCLED) ERR-INVALID-STATUS)
    
    (map-set garments garment-id
      (merge garment {status: new-status})
    )
    (ok true)
  )
)

;; Log garment usage
(define-public (log-usage 
    (garment-id uint)
    (usage-type (string-ascii 15))
    (condition-score uint))
  (let (
    (garment (unwrap! (map-get? garments garment-id) ERR-GARMENT-NOT-FOUND))
    (usage-seq (default-to u0 (map-get? usage-counters garment-id)))
  )
    (asserts! (is-eq tx-sender (get current-owner garment)) ERR-NOT-AUTHORIZED)
    (asserts! (<= condition-score u100) ERR-INVALID-METRICS)
    
    (map-set usage-logs
      {garment-id: garment-id, usage-id: usage-seq}
      {
        user: tx-sender,
        start-date: stacks-block-height,
        end-date: stacks-block-height,
        usage-type: usage-type,
        condition-score: condition-score
      }
    )
    
    ;; Update use count and sustainability metrics
    (map-set garments garment-id
      (merge garment {use-count: (+ (get use-count garment) u1)})
    )
    
    (map-set usage-counters garment-id (+ usage-seq u1))
    (ok usage-seq)
  )
)

;; Process garment for recycling
(define-public (process-recycling 
    (garment-id uint)
    (recycling-facility principal)
    (recycling-method (string-ascii 30))
    (material-recovery-rate uint)
    (new-products-created uint))
  (let (
    (garment (unwrap! (map-get? garments garment-id) ERR-GARMENT-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get current-owner garment)) 
                  (is-eq tx-sender recycling-facility)) ERR-NOT-AUTHORIZED)
    (asserts! (<= material-recovery-rate u10000) ERR-INVALID-METRICS) ;; max 100.00%
    
    ;; Record recycling details
    (map-set recycling-records garment-id {
      recycling-facility: recycling-facility,
      recycling-date: stacks-block-height,
      recycling-method: recycling-method,
      material-recovery-rate: material-recovery-rate,
      new-products-created: new-products-created
    })
    
    ;; Update garment status to recycled
    (map-set garments garment-id
      (merge garment {
        status: STATUS-RECYCLED,
        recycling-score: (/ (* material-recovery-rate u100) u10000)
      })
    )
    
    (ok true)
  )
)

;; Calculate and update sustainability metrics
(define-public (update-sustainability-metrics 
    (garment-id uint)
    (co2-saved uint)
    (water-saved uint)
    (lifecycle-days-extended uint))
  (let (
    (garment (unwrap! (map-get? garments garment-id) ERR-GARMENT-NOT-FOUND))
    (current-metrics (default-to 
      {total-co2-saved: u0, water-saved: u0, lifecycle-extension: u0, circular-score: u0}
      (map-get? sustainability-metrics garment-id)))
  )
    (asserts! (or (is-eq tx-sender (get current-owner garment))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    
    (let (
      (new-co2-total (+ (get total-co2-saved current-metrics) co2-saved))
      (new-water-total (+ (get water-saved current-metrics) water-saved))
      (new-lifecycle-total (+ (get lifecycle-extension current-metrics) lifecycle-days-extended))
      (circular-score (calculate-circular-score garment-id new-co2-total new-water-total))
    )
      (map-set sustainability-metrics garment-id {
        total-co2-saved: new-co2-total,
        water-saved: new-water-total,
        lifecycle-extension: new-lifecycle-total,
        circular-score: circular-score
      })
      (ok circular-score)
    )
  )
)

;; Private function to calculate circular economy score
(define-private (calculate-circular-score (garment-id uint) (co2-saved uint) (water-saved uint))
  (let (
    (garment (unwrap! (map-get? garments garment-id) u0))
    (use-count (get use-count garment))
    (base-score (get sustainability-rating garment))
  )
    ;; Complex scoring algorithm considering multiple factors
    (let (
      (usage-bonus (if (<= (* use-count u3) u30) (* use-count u3) u30)) ;; bonus for multiple uses
      (co2-bonus (if (<= (/ co2-saved u100) u25) (/ co2-saved u100) u25)) ;; bonus for CO2 savings
      (water-bonus (if (<= (/ water-saved u1000) u20) (/ water-saved u1000) u20)) ;; bonus for water savings
      (total-score (+ base-score usage-bonus co2-bonus water-bonus))
    )
      (if (<= total-score u100) total-score u100)
    )
  )
)

;; Read-only functions
(define-read-only (get-garment (garment-id uint))
  (map-get? garments garment-id)
)

(define-read-only (get-ownership-history (garment-id uint) (sequence uint))
  (map-get? ownership-history {garment-id: garment-id, sequence: sequence})
)

(define-read-only (get-sustainability-metrics (garment-id uint))
  (map-get? sustainability-metrics garment-id)
)

(define-read-only (get-usage-log (garment-id uint) (usage-id uint))
  (map-get? usage-logs {garment-id: garment-id, usage-id: usage-id})
)

(define-read-only (get-recycling-record (garment-id uint))
  (map-get? recycling-records garment-id)
)

(define-read-only (get-garment-status (garment-id uint))
  (match (map-get? garments garment-id)
    garment (ok (get status garment))
    ERR-GARMENT-NOT-FOUND
  )
)

(define-read-only (get-contract-stats)
  {
    total-garments: (- (var-get next-garment-id) u1),
    contract-owner: (var-get contract-owner)
  }
)

