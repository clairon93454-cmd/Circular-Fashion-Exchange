;; Sustainability Certification Contract
;; Third-party verification of eco-friendly materials and ethical manufacturing practices

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-CERTIFICATE-NOT-FOUND (err u201))
(define-constant ERR-CERTIFICATE-EXISTS (err u202))
(define-constant ERR-INVALID-CERTIFIER (err u203))
(define-constant ERR-CERTIFICATE-EXPIRED (err u204))
(define-constant ERR-INVALID-SCORE (err u205))
(define-constant ERR-CERTIFICATION-PENDING (err u206))

;; Contract owner and certification authority
(define-data-var contract-owner principal tx-sender)
(define-data-var certification-authority principal tx-sender)

;; Certification status constants
(define-constant CERT-STATUS-PENDING u1)
(define-constant CERT-STATUS-APPROVED u2)
(define-constant CERT-STATUS-REJECTED u3)
(define-constant CERT-STATUS-EXPIRED u4)
(define-constant CERT-STATUS-REVOKED u5)

;; Certification types
(define-constant CERT-TYPE-ORGANIC u1)
(define-constant CERT-TYPE-RECYCLED u2)
(define-constant CERT-TYPE-FAIR-TRADE u3)
(define-constant CERT-TYPE-CARBON-NEUTRAL u4)
(define-constant CERT-TYPE-WATER-EFFICIENT u5)
(define-constant CERT-TYPE-BIODEGRADABLE u6)

;; Approved certifiers registry
(define-map approved-certifiers
  principal
  {
    name: (string-ascii 50),
    accreditation-date: uint,
    certification-types: (list 10 uint),
    active: bool
  }
)

;; Sustainability certificates
(define-map sustainability-certificates
  uint ;; certificate-id
  {
    brand: principal,
    certifier: principal,
    certificate-type: uint,
    issue-date: uint,
    expiry-date: uint,
    status: uint,
    sustainability-score: uint, ;; 0-100 scale
    carbon-reduction: uint, ;; percentage * 100
    water-efficiency: uint, ;; percentage * 100
    material-traceability: bool,
    ethical-labor: bool
  }
)

;; Brand certifications mapping
(define-map brand-certifications
  principal ;; brand
  (list 20 uint) ;; list of certificate-ids
)

;; Certification audit trails
(define-map certification-audits
  {certificate-id: uint, audit-id: uint}
  {
    auditor: principal,
    audit-date: uint,
    audit-result: (string-ascii 20), ;; "pass", "fail", "conditional"
    notes: (string-ascii 500),
    next-audit-due: uint
  }
)

;; Material certifications
(define-map material-certifications
  {material-id: (string-ascii 30), certificate-id: uint}
  {
    material-name: (string-ascii 50),
    origin: (string-ascii 100),
    sustainability-rating: uint,
    organic-percentage: uint,
    recycled-content: uint,
    biodegradable: bool
  }
)

;; Manufacturing process certifications
(define-map process-certifications
  uint ;; process-cert-id
  {
    facility: principal,
    process-type: (string-ascii 40),
    energy-source: (string-ascii 30), ;; "renewable", "mixed", "fossil"
    water-recycling: bool,
    waste-reduction: uint, ;; percentage * 100
    worker-safety-score: uint, ;; 0-100
    fair-wage-compliance: bool
  }
)

;; Counters for ID generation
(define-data-var next-certificate-id uint u1)
(define-data-var next-process-cert-id uint u1)
(define-map audit-counters uint uint)

;; Register approved certifier
(define-public (register-certifier 
    (certifier principal)
    (name (string-ascii 50))
    (certification-types (list 10 uint)))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    
    (map-set approved-certifiers certifier {
      name: name,
      accreditation-date: stacks-block-height,
      certification-types: certification-types,
      active: true
    })
    (ok true)
  )
)

;; Issue sustainability certificate
(define-public (issue-certificate 
    (brand principal)
    (certificate-type uint)
    (validity-period uint)
    (sustainability-score uint)
    (carbon-reduction uint)
    (water-efficiency uint)
    (material-traceability bool)
    (ethical-labor bool))
  (let (
    (certificate-id (var-get next-certificate-id))
    (certifier-info (unwrap! (map-get? approved-certifiers tx-sender) ERR-INVALID-CERTIFIER))
  )
    (asserts! (get active certifier-info) ERR-INVALID-CERTIFIER)
    (asserts! (<= certificate-type CERT-TYPE-BIODEGRADABLE) ERR-INVALID-SCORE)
    (asserts! (<= sustainability-score u100) ERR-INVALID-SCORE)
    (asserts! (<= carbon-reduction u10000) ERR-INVALID-SCORE)
    (asserts! (<= water-efficiency u10000) ERR-INVALID-SCORE)
    
    (map-set sustainability-certificates certificate-id {
      brand: brand,
      certifier: tx-sender,
      certificate-type: certificate-type,
      issue-date: stacks-block-height,
      expiry-date: (+ stacks-block-height validity-period),
      status: CERT-STATUS-APPROVED,
      sustainability-score: sustainability-score,
      carbon-reduction: carbon-reduction,
      water-efficiency: water-efficiency,
      material-traceability: material-traceability,
      ethical-labor: ethical-labor
    })
    
    ;; Add to brand's certificate list
    (let (
      (existing-certs (default-to (list) (map-get? brand-certifications brand)))
    )
      (map-set brand-certifications brand 
        (unwrap! (as-max-len? (append existing-certs certificate-id) u20) ERR-INVALID-SCORE))
    )
    
    (map-set audit-counters certificate-id u0)
    (var-set next-certificate-id (+ certificate-id u1))
    (ok certificate-id)
  )
)

;; Verify certificate validity
(define-public (verify-certificate (certificate-id uint))
  (let (
    (cert (unwrap! (map-get? sustainability-certificates certificate-id) ERR-CERTIFICATE-NOT-FOUND))
  )
    (if (and 
         (is-eq (get status cert) CERT-STATUS-APPROVED)
         (>= (get expiry-date cert) stacks-block-height))
      (ok true)
      (ok false)
    )
  )
)

;; Conduct certification audit
(define-public (conduct-audit 
    (certificate-id uint)
    (audit-result (string-ascii 20))
    (notes (string-ascii 500))
    (next-audit-period uint))
  (let (
    (cert (unwrap! (map-get? sustainability-certificates certificate-id) ERR-CERTIFICATE-NOT-FOUND))
    (audit-seq (default-to u0 (map-get? audit-counters certificate-id)))
    (certifier-info (unwrap! (map-get? approved-certifiers tx-sender) ERR-INVALID-CERTIFIER))
  )
    (asserts! (get active certifier-info) ERR-INVALID-CERTIFIER)
    
    (map-set certification-audits 
      {certificate-id: certificate-id, audit-id: audit-seq}
      {
        auditor: tx-sender,
        audit-date: stacks-block-height,
        audit-result: audit-result,
        notes: notes,
        next-audit-due: (+ stacks-block-height next-audit-period)
      }
    )
    
    ;; Update certificate status based on audit result
    (let (
      (audit-response (if (is-eq audit-result "fail")
        (begin
          (map-set sustainability-certificates certificate-id
            (merge cert {status: CERT-STATUS-REVOKED}))
          (ok true)
        )
        (ok true)
      ))
    )
      (map-set audit-counters certificate-id (+ audit-seq u1))
      (ok audit-seq)
    )
  )
)

;; Certify material sustainability
(define-public (certify-material 
    (material-id (string-ascii 30))
    (certificate-id uint)
    (material-name (string-ascii 50))
    (origin (string-ascii 100))
    (sustainability-rating uint)
    (organic-percentage uint)
    (recycled-content uint)
    (biodegradable bool))
  (let (
    (cert (unwrap! (map-get? sustainability-certificates certificate-id) ERR-CERTIFICATE-NOT-FOUND))
    (certifier-info (unwrap! (map-get? approved-certifiers tx-sender) ERR-INVALID-CERTIFIER))
  )
    (asserts! (get active certifier-info) ERR-INVALID-CERTIFIER)
    (asserts! (is-eq (get status cert) CERT-STATUS-APPROVED) ERR-CERTIFICATE-EXPIRED)
    (asserts! (<= sustainability-rating u100) ERR-INVALID-SCORE)
    (asserts! (<= organic-percentage u100) ERR-INVALID-SCORE)
    (asserts! (<= recycled-content u100) ERR-INVALID-SCORE)
    
    (map-set material-certifications 
      {material-id: material-id, certificate-id: certificate-id}
      {
        material-name: material-name,
        origin: origin,
        sustainability-rating: sustainability-rating,
        organic-percentage: organic-percentage,
        recycled-content: recycled-content,
        biodegradable: biodegradable
      }
    )
    (ok true)
  )
)

;; Certify manufacturing process
(define-public (certify-process 
    (facility principal)
    (process-type (string-ascii 40))
    (energy-source (string-ascii 30))
    (water-recycling bool)
    (waste-reduction uint)
    (worker-safety-score uint)
    (fair-wage-compliance bool))
  (let (
    (process-cert-id (var-get next-process-cert-id))
    (certifier-info (unwrap! (map-get? approved-certifiers tx-sender) ERR-INVALID-CERTIFIER))
  )
    (asserts! (get active certifier-info) ERR-INVALID-CERTIFIER)
    (asserts! (<= waste-reduction u10000) ERR-INVALID-SCORE)
    (asserts! (<= worker-safety-score u100) ERR-INVALID-SCORE)
    
    (map-set process-certifications process-cert-id {
      facility: facility,
      process-type: process-type,
      energy-source: energy-source,
      water-recycling: water-recycling,
      waste-reduction: waste-reduction,
      worker-safety-score: worker-safety-score,
      fair-wage-compliance: fair-wage-compliance
    })
    
    (var-set next-process-cert-id (+ process-cert-id u1))
    (ok process-cert-id)
  )
)

;; Revoke certificate
(define-public (revoke-certificate (certificate-id uint) (reason (string-ascii 200)))
  (let (
    (cert (unwrap! (map-get? sustainability-certificates certificate-id) ERR-CERTIFICATE-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get certifier cert))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    
    (map-set sustainability-certificates certificate-id
      (merge cert {status: CERT-STATUS-REVOKED})
    )
    (ok true)
  )
)

;; Calculate brand sustainability score
(define-private (calculate-brand-score (brand principal))
  (let (
    (certifications (default-to (list) (map-get? brand-certifications brand)))
  )
    ;; Simple average of all valid certificates
    (fold calculate-certificate-contribution certifications u0)
  )
)

;; Helper function for calculating certificate contribution to brand score
(define-private (calculate-certificate-contribution (certificate-id uint) (running-total uint))
  (match (map-get? sustainability-certificates certificate-id)
    cert (if (and (is-eq (get status cert) CERT-STATUS-APPROVED)
                  (>= (get expiry-date cert) stacks-block-height))
           (+ running-total (get sustainability-score cert))
           running-total)
    running-total
  )
)

;; Read-only functions
(define-read-only (get-certificate (certificate-id uint))
  (map-get? sustainability-certificates certificate-id)
)

(define-read-only (get-brand-certifications (brand principal))
  (map-get? brand-certifications brand)
)

(define-read-only (get-certifier-info (certifier principal))
  (map-get? approved-certifiers certifier)
)

(define-read-only (get-audit-record (certificate-id uint) (audit-id uint))
  (map-get? certification-audits {certificate-id: certificate-id, audit-id: audit-id})
)

(define-read-only (get-material-certification (material-id (string-ascii 30)) (certificate-id uint))
  (map-get? material-certifications {material-id: material-id, certificate-id: certificate-id})
)

(define-read-only (get-process-certification (process-cert-id uint))
  (map-get? process-certifications process-cert-id)
)

(define-read-only (get-brand-sustainability-score (brand principal))
  (let (
    (certifications (default-to (list) (map-get? brand-certifications brand)))
    (cert-count (len certifications))
  )
    (if (> cert-count u0)
      (some (/ (calculate-brand-score brand) cert-count))
      none
    )
  )
)

(define-read-only (is-certificate-valid (certificate-id uint))
  (match (map-get? sustainability-certificates certificate-id)
    cert (and 
           (is-eq (get status cert) CERT-STATUS-APPROVED)
           (>= (get expiry-date cert) stacks-block-height))
    false
  )
)

(define-read-only (get-contract-stats)
  {
    total-certificates: (- (var-get next-certificate-id) u1),
    total-process-certifications: (- (var-get next-process-cert-id) u1),
    certification-authority: (var-get certification-authority)
  }
)

