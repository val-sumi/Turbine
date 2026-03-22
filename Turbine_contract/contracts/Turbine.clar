;; ============================================================
;; Turbine - Clean Energy Technology IP Registry
;; Clean energy technology IP -- renewable innovations,
;; efficiency breakthroughs, and sustainability patents
;; from lab to grid.
;; ============================================================

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED          (err u1000))
(define-constant ERR-NOT-FOUND               (err u1001))
(define-constant ERR-ALREADY-EXISTS          (err u1002))
(define-constant ERR-INVALID-PARAMS          (err u1003))
(define-constant ERR-ALREADY-LICENSED        (err u1004))
(define-constant ERR-LICENSE-EXPIRED         (err u1005))
(define-constant ERR-INSUFFICIENT-PAYMENT    (err u1006))
(define-constant ERR-PATENT-REVOKED          (err u1007))
(define-constant ERR-TRANSFER-PENDING        (err u1008))
(define-constant ERR-NO-PENDING-TRANSFER     (err u1009))
(define-constant ERR-SELF-OPERATION          (err u1010))
(define-constant ERR-ZERO-ROYALTY            (err u1011))
(define-constant ERR-STAGE-INVALID           (err u1012))

;; Technology categories
(define-constant CATEGORY-SOLAR       u1)
(define-constant CATEGORY-WIND        u2)
(define-constant CATEGORY-HYDRO       u3)
(define-constant CATEGORY-GEOTHERMAL  u4)
(define-constant CATEGORY-STORAGE     u5)
(define-constant CATEGORY-EFFICIENCY  u6)
(define-constant CATEGORY-GRID        u7)
(define-constant CATEGORY-OTHER       u8)

;; Development stages
(define-constant STAGE-LAB         u1)  ;; Lab / research phase
(define-constant STAGE-PILOT       u2)  ;; Pilot / prototype
(define-constant STAGE-DEMO        u3)  ;; Demonstration project
(define-constant STAGE-COMMERCIAL  u4)  ;; Commercial deployment
(define-constant STAGE-GRID        u5)  ;; Full grid integration

;; Patent status
(define-constant STATUS-ACTIVE   u1)
(define-constant STATUS-EXPIRED  u2)
(define-constant STATUS-REVOKED  u3)
(define-constant STATUS-PENDING  u4)

;; Basis points denominator (100.00%)
(define-constant BASIS-POINTS u10000)

;; Maximum royalty rate: 30%
(define-constant MAX-ROYALTY-BPS u3000)

;; Approximate blocks per year (~10-min block time)
(define-constant BLOCKS-PER-YEAR u52560)

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var next-patent-id       uint u1)
(define-data-var next-license-id      uint u1)
(define-data-var next-payment-id      uint u1)
(define-data-var next-report-id       uint u1)
(define-data-var total-royalties-paid uint u0)
(define-data-var platform-fee-bps     uint u100)   ;; 1% platform fee
(define-data-var platform-treasury    principal CONTRACT-OWNER)

;; ============================================================
;; Data Maps
;; ============================================================

;; Core patent / IP record
(define-map patents
  { patent-id: uint }
  {
    owner:            principal,
    title:            (string-ascii 128),
    abstract:         (string-ascii 512),
    ipfs-doc-hash:    (string-ascii 64),   ;; IPFS CID for full documentation
    category:         uint,
    stage:            uint,
    efficiency-gain:  uint,   ;; basis points improvement over baseline (e.g. 1500 = 15%)
    co2-reduction:    uint,   ;; estimated tonnes CO2 per year at scale
    royalty-bps:      uint,   ;; default royalty rate in basis points
    status:           uint,
    filed-at:         uint,   ;; stacks-block-height at filing
    expires-at:       uint,   ;; stacks-block-height at expiry
    license-count:    uint,
    total-earned:     uint
  }
)

;; Index: owner -> list of patent IDs
(define-map owner-patents
  { owner: principal }
  { ids: (list 50 uint) }
)

;; License record
(define-map licenses
  { license-id: uint }
  {
    patent-id:     uint,
    licensee:      principal,
    licensor:      principal,
    license-type:  (string-ascii 32),   ;; e.g. "exclusive", "non-exclusive", "field-of-use"
    field-notes:   (string-ascii 256),
    royalty-bps:   uint,
    upfront-fee:   uint,                ;; STX paid upfront
    granted-at:    uint,
    expires-at:    uint,
    is-active:     bool,
    usage-reports: uint                 ;; number of usage reports filed
  }
)

;; Index: licensee -> license IDs
(define-map licensee-licenses
  { licensee: principal }
  { ids: (list 50 uint) }
)

;; Pending ownership transfers
(define-map pending-transfers
  { patent-id: uint }
  {
    new-owner:    principal,
    initiated-at: uint,
    transfer-fee: uint
  }
)

;; Royalty payment records
(define-map royalty-payments
  { payment-id: uint }
  {
    license-id:     uint,
    patent-id:      uint,
    payer:          principal,
    recipient:      principal,
    gross-amount:   uint,
    royalty-amount: uint,
    platform-fee:   uint,
    paid-at:        uint
  }
)

;; Usage / deployment reports filed by licensees
(define-map usage-reports
  { report-id: uint }
  {
    license-id:    uint,
    patent-id:     uint,
    reporter:      principal,
    deployment-mw: uint,   ;; megawatts deployed
    kwh-generated: uint,   ;; kWh generated in reporting period
    co2-avoided:   uint,   ;; tonnes CO2 avoided
    reported-at:   uint,
    notes:         (string-ascii 256)
  }
)

;; Peer endorsements / technical validations
(define-map endorsements
  { patent-id: uint, endorser: principal }
  {
    comment:     (string-ascii 256),
    endorsed-at: uint
  }
)

(define-map endorsement-counts
  { patent-id: uint }
  { count: uint }
)

;; ============================================================
;; Private Helpers
;; ============================================================

(define-private (is-valid-category (cat uint))
  (and (>= cat u1) (<= cat u8))
)

(define-private (is-valid-stage (stage uint))
  (and (>= stage u1) (<= stage u5))
)

(define-private (patent-is-active (patent-id uint))
  (match (map-get? patents { patent-id: patent-id })
    pat (and
          (is-eq (get status pat) STATUS-ACTIVE)
          (>= (get expires-at pat) stacks-block-height)
        )
    false
  )
)

(define-private (append-to-list-50 (existing (list 50 uint)) (new-id uint))
  (unwrap-panic (as-max-len? (append existing new-id) u50))
)

(define-private (compute-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-bps)) BASIS-POINTS)
)

(define-private (compute-royalty-amount (amount uint) (bps uint))
  (/ (* amount bps) BASIS-POINTS)
)

;; ============================================================
;; Patent Filing
;; ============================================================

;; File a new clean energy IP patent
(define-public (file-patent
    (title           (string-ascii 128))
    (abstract        (string-ascii 512))
    (ipfs-doc-hash   (string-ascii 64))
    (category        uint)
    (stage           uint)
    (efficiency-gain uint)
    (co2-reduction   uint)
    (royalty-bps     uint)
    (duration-years  uint)
  )
  (let (
    (patent-id  (var-get next-patent-id))
    (filed-at   stacks-block-height)
    (expires-at (+ stacks-block-height (* duration-years BLOCKS-PER-YEAR)))
    (existing   (default-to { ids: (list) } (map-get? owner-patents { owner: tx-sender })))
  )
    (asserts! (is-valid-category category)     ERR-INVALID-PARAMS)
    (asserts! (is-valid-stage stage)           ERR-INVALID-PARAMS)
    (asserts! (<= royalty-bps MAX-ROYALTY-BPS) ERR-INVALID-PARAMS)
    (asserts! (> duration-years u0)            ERR-INVALID-PARAMS)
    (asserts! (> (len title) u0)               ERR-INVALID-PARAMS)
    (asserts! (> (len abstract) u0)            ERR-INVALID-PARAMS)

    (map-set patents { patent-id: patent-id }
      {
        owner:           tx-sender,
        title:           title,
        abstract:        abstract,
        ipfs-doc-hash:   ipfs-doc-hash,
        category:        category,
        stage:           stage,
        efficiency-gain: efficiency-gain,
        co2-reduction:   co2-reduction,
        royalty-bps:     royalty-bps,
        status:          STATUS-ACTIVE,
        filed-at:        filed-at,
        expires-at:      expires-at,
        license-count:   u0,
        total-earned:    u0
      }
    )

    (map-set owner-patents { owner: tx-sender }
      { ids: (append-to-list-50 (get ids existing) patent-id) }
    )

    (var-set next-patent-id (+ patent-id u1))
    (ok patent-id)
  )
)

;; Advance a patent to the next development stage (owner only)
(define-public (advance-stage (patent-id uint) (new-stage uint))
  (let (
    (pat (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner pat) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-stage new-stage)         ERR-STAGE-INVALID)
    (asserts! (> new-stage (get stage pat))      ERR-STAGE-INVALID)
    (asserts! (patent-is-active patent-id)       ERR-PATENT-REVOKED)

    (map-set patents { patent-id: patent-id }
      (merge pat { stage: new-stage })
    )
    (ok new-stage)
  )
)

;; Update the IPFS documentation hash (owner only)
(define-public (update-doc-hash (patent-id uint) (new-hash (string-ascii 64)))
  (let (
    (pat (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner pat) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (patent-is-active patent-id)       ERR-PATENT-REVOKED)

    (map-set patents { patent-id: patent-id }
      (merge pat { ipfs-doc-hash: new-hash })
    )
    (ok true)
  )
)

;; Revoke a patent permanently (owner only)
(define-public (revoke-patent (patent-id uint))
  (let (
    (pat (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner pat) tx-sender) ERR-NOT-AUTHORIZED)

    (map-set patents { patent-id: patent-id }
      (merge pat { status: STATUS-REVOKED })
    )
    (ok true)
  )
)

;; ============================================================
;; Ownership Transfer
;; ============================================================

;; Initiate a two-step transfer of patent ownership
(define-public (initiate-transfer
    (patent-id    uint)
    (new-owner    principal)
    (transfer-fee uint)
  )
  (let (
    (pat (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner pat) tx-sender)                                       ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq tx-sender new-owner))                                       ERR-SELF-OPERATION)
    (asserts! (patent-is-active patent-id)                                            ERR-PATENT-REVOKED)
    (asserts! (is-none (map-get? pending-transfers { patent-id: patent-id }))         ERR-TRANSFER-PENDING)

    (map-set pending-transfers { patent-id: patent-id }
      {
        new-owner:    new-owner,
        initiated-at: stacks-block-height,
        transfer-fee: transfer-fee
      }
    )
    (ok true)
  )
)

;; Accept a pending transfer; new owner pays the agreed fee to the current owner
(define-public (accept-transfer (patent-id uint))
  (let (
    (pending        (unwrap! (map-get? pending-transfers { patent-id: patent-id }) ERR-NO-PENDING-TRANSFER))
    (pat            (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
    (fee            (get transfer-fee pending))
    (new-owner-list (default-to { ids: (list) } (map-get? owner-patents { owner: (get new-owner pending) })))
  )
    (asserts! (is-eq tx-sender (get new-owner pending)) ERR-NOT-AUTHORIZED)
    (asserts! (patent-is-active patent-id)              ERR-PATENT-REVOKED)

    ;; Transfer fee to current owner if specified
    (if (> fee u0)
      (try! (stx-transfer? fee tx-sender (get owner pat)))
      true
    )

    ;; Update patent record to new owner
    (map-set patents { patent-id: patent-id }
      (merge pat { owner: tx-sender })
    )

    ;; Add patent to new owner's index
    (map-set owner-patents { owner: tx-sender }
      { ids: (append-to-list-50 (get ids new-owner-list) patent-id) }
    )

    (map-delete pending-transfers { patent-id: patent-id })
    (ok true)
  )
)

;; Cancel a pending transfer (current owner only)
(define-public (cancel-transfer (patent-id uint))
  (let (
    (pat (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner pat) tx-sender)                                        ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? pending-transfers { patent-id: patent-id }))          ERR-NO-PENDING-TRANSFER)

    (map-delete pending-transfers { patent-id: patent-id })
    (ok true)
  )
)

;; ============================================================
;; Licensing
;; ============================================================

;; Grant a license for a patent to a licensee
(define-public (grant-license
    (patent-id      uint)
    (licensee       principal)
    (license-type   (string-ascii 32))
    (field-notes    (string-ascii 256))
    (royalty-bps    uint)
    (upfront-fee    uint)
    (duration-years uint)
  )
  (let (
    (pat        (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
    (license-id (var-get next-license-id))
    (granted-at stacks-block-height)
    (expires-at (+ stacks-block-height (* duration-years BLOCKS-PER-YEAR)))
    (plat-fee   (compute-platform-fee upfront-fee))
    (owner-cut  (- upfront-fee plat-fee))
    (existing   (default-to { ids: (list) } (map-get? licensee-licenses { licensee: licensee })))
  )
    (asserts! (is-eq (get owner pat) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq tx-sender licensee))  ERR-SELF-OPERATION)
    (asserts! (patent-is-active patent-id)       ERR-PATENT-REVOKED)
    (asserts! (<= royalty-bps MAX-ROYALTY-BPS)   ERR-INVALID-PARAMS)
    (asserts! (> duration-years u0)              ERR-INVALID-PARAMS)

    ;; Collect upfront fee from licensee if specified
    (if (> upfront-fee u0)
      (begin
        (try! (stx-transfer? owner-cut licensee tx-sender))
        (if (> plat-fee u0)
          (try! (stx-transfer? plat-fee licensee (var-get platform-treasury)))
          true
        )
      )
      true
    )

    (map-set licenses { license-id: license-id }
      {
        patent-id:     patent-id,
        licensee:      licensee,
        licensor:      tx-sender,
        license-type:  license-type,
        field-notes:   field-notes,
        royalty-bps:   royalty-bps,
        upfront-fee:   upfront-fee,
        granted-at:    granted-at,
        expires-at:    expires-at,
        is-active:     true,
        usage-reports: u0
      }
    )

    (map-set licensee-licenses { licensee: licensee }
      { ids: (append-to-list-50 (get ids existing) license-id) }
    )

    ;; Update patent's license count and total earnings
    (map-set patents { patent-id: patent-id }
      (merge pat {
        license-count: (+ (get license-count pat) u1),
        total-earned:  (+ (get total-earned pat) owner-cut)
      })
    )

    (var-set next-license-id (+ license-id u1))
    (ok license-id)
  )
)

;; Revoke a license (licensor only)
(define-public (revoke-license (license-id uint))
  (let (
    (lic (unwrap! (map-get? licenses { license-id: license-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get licensor lic) tx-sender) ERR-NOT-AUTHORIZED)

    (map-set licenses { license-id: license-id }
      (merge lic { is-active: false })
    )
    (ok true)
  )
)

;; Pay royalties for a given revenue amount under a license
(define-public (pay-royalties (license-id uint) (revenue-amount uint))
  (let (
    (lic         (unwrap! (map-get? licenses { license-id: license-id }) ERR-NOT-FOUND))
    (pat         (unwrap! (map-get? patents { patent-id: (get patent-id lic) }) ERR-NOT-FOUND))
    (payment-id  (var-get next-payment-id))
    (royalty     (compute-royalty-amount revenue-amount (get royalty-bps lic)))
    (plat-fee    (compute-platform-fee royalty))
    (net-royalty (- royalty plat-fee))
  )
    (asserts! (is-eq tx-sender (get licensee lic))              ERR-NOT-AUTHORIZED)
    (asserts! (get is-active lic)                               ERR-LICENSE-EXPIRED)
    (asserts! (>= (get expires-at lic) stacks-block-height)     ERR-LICENSE-EXPIRED)
    (asserts! (> royalty u0)                                    ERR-ZERO-ROYALTY)

    (try! (stx-transfer? net-royalty tx-sender (get licensor lic)))
    (if (> plat-fee u0)
      (try! (stx-transfer? plat-fee tx-sender (var-get platform-treasury)))
      true
    )

    (map-set royalty-payments { payment-id: payment-id }
      {
        license-id:     license-id,
        patent-id:      (get patent-id lic),
        payer:          tx-sender,
        recipient:      (get licensor lic),
        gross-amount:   revenue-amount,
        royalty-amount: net-royalty,
        platform-fee:   plat-fee,
        paid-at:        stacks-block-height
      }
    )

    ;; Accumulate earnings on the patent
    (map-set patents { patent-id: (get patent-id lic) }
      (merge pat { total-earned: (+ (get total-earned pat) net-royalty) })
    )

    (var-set total-royalties-paid (+ (var-get total-royalties-paid) royalty))
    (var-set next-payment-id (+ payment-id u1))
    (ok payment-id)
  )
)

;; ============================================================
;; Usage Reporting
;; ============================================================

;; File a deployment / usage report for an active license
(define-public (file-usage-report
    (license-id    uint)
    (deployment-mw uint)
    (kwh-generated uint)
    (co2-avoided   uint)
    (notes         (string-ascii 256))
  )
  (let (
    (lic       (unwrap! (map-get? licenses { license-id: license-id }) ERR-NOT-FOUND))
    (report-id (var-get next-report-id))
  )
    (asserts! (is-eq tx-sender (get licensee lic))          ERR-NOT-AUTHORIZED)
    (asserts! (get is-active lic)                           ERR-LICENSE-EXPIRED)
    (asserts! (>= (get expires-at lic) stacks-block-height) ERR-LICENSE-EXPIRED)

    (map-set usage-reports { report-id: report-id }
      {
        license-id:    license-id,
        patent-id:     (get patent-id lic),
        reporter:      tx-sender,
        deployment-mw: deployment-mw,
        kwh-generated: kwh-generated,
        co2-avoided:   co2-avoided,
        reported-at:   stacks-block-height,
        notes:         notes
      }
    )

    (map-set licenses { license-id: license-id }
      (merge lic { usage-reports: (+ (get usage-reports lic) u1) })
    )

    (var-set next-report-id (+ report-id u1))
    (ok report-id)
  )
)

;; ============================================================
;; Endorsements
;; ============================================================

;; Endorse a patent as a peer reviewer (one endorsement per principal per patent)
(define-public (endorse-patent
    (patent-id uint)
    (comment   (string-ascii 256))
  )
  (let (
    (pat    (unwrap! (map-get? patents { patent-id: patent-id }) ERR-NOT-FOUND))
    (counts (default-to { count: u0 } (map-get? endorsement-counts { patent-id: patent-id })))
  )
    (asserts! (patent-is-active patent-id)                                                                ERR-PATENT-REVOKED)
    (asserts! (not (is-eq tx-sender (get owner pat)))                                                     ERR-SELF-OPERATION)
    (asserts! (is-none (map-get? endorsements { patent-id: patent-id, endorser: tx-sender }))             ERR-ALREADY-EXISTS)

    (map-set endorsements { patent-id: patent-id, endorser: tx-sender }
      { comment: comment, endorsed-at: stacks-block-height }
    )
    (map-set endorsement-counts { patent-id: patent-id }
      { count: (+ (get count counts) u1) }
    )
    (ok true)
  )
)

;; ============================================================
;; Admin Functions
;; ============================================================

;; Update the platform fee in basis points (owner only, max 5%)
(define-public (set-platform-fee (new-bps uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-bps u500)                ERR-INVALID-PARAMS)
    (var-set platform-fee-bps new-bps)
    (ok new-bps)
  )
)

;; Update the platform treasury address (owner only)
(define-public (set-treasury (new-treasury principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set platform-treasury new-treasury)
    (ok true)
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

(define-read-only (get-patent (patent-id uint))
  (map-get? patents { patent-id: patent-id })
)

(define-read-only (get-license (license-id uint))
  (map-get? licenses { license-id: license-id })
)

(define-read-only (get-royalty-payment (payment-id uint))
  (map-get? royalty-payments { payment-id: payment-id })
)

(define-read-only (get-usage-report (report-id uint))
  (map-get? usage-reports { report-id: report-id })
)

(define-read-only (get-owner-patents (owner principal))
  (default-to { ids: (list) } (map-get? owner-patents { owner: owner }))
)

(define-read-only (get-licensee-licenses (licensee principal))
  (default-to { ids: (list) } (map-get? licensee-licenses { licensee: licensee }))
)

(define-read-only (get-pending-transfer (patent-id uint))
  (map-get? pending-transfers { patent-id: patent-id })
)

(define-read-only (get-endorsement (patent-id uint) (endorser principal))
  (map-get? endorsements { patent-id: patent-id, endorser: endorser })
)

(define-read-only (get-endorsement-count (patent-id uint))
  (default-to { count: u0 } (map-get? endorsement-counts { patent-id: patent-id }))
)

;; Return global platform statistics
(define-read-only (get-platform-info)
  {
    fee-bps:         (var-get platform-fee-bps),
    treasury:        (var-get platform-treasury),
    total-royalties: (var-get total-royalties-paid),
    next-patent-id:  (var-get next-patent-id),
    next-license-id: (var-get next-license-id),
    next-payment-id: (var-get next-payment-id),
    next-report-id:  (var-get next-report-id)
  }
)

;; Check whether a specific license is currently valid
(define-read-only (is-license-valid (license-id uint))
  (match (map-get? licenses { license-id: license-id })
    lic (and
          (get is-active lic)
          (>= (get expires-at lic) stacks-block-height)
        )
    false
  )
)

;; Check whether a specific patent is currently active
(define-read-only (is-patent-active (patent-id uint))
  (patent-is-active patent-id)
)

;; Compute the royalty breakdown for a given revenue amount on a license
(define-read-only (compute-royalty-due (license-id uint) (revenue uint))
  (match (map-get? licenses { license-id: license-id })
    lic
      (let (
        (royalty  (compute-royalty-amount revenue (get royalty-bps lic)))
        (plat-fee (compute-platform-fee royalty))
      )
        (ok {
          gross-royalty: royalty,
          platform-fee:  plat-fee,
          net-to-owner:  (- royalty plat-fee)
        })
      )
    ERR-NOT-FOUND
  )
)

;; Get enriched summary statistics for a patent
(define-read-only (get-patent-stats (patent-id uint))
  (match (map-get? patents { patent-id: patent-id })
    pat
      (ok {
        owner:           (get owner pat),
        title:           (get title pat),
        category:        (get category pat),
        stage:           (get stage pat),
        efficiency-gain: (get efficiency-gain pat),
        co2-reduction:   (get co2-reduction pat),
        royalty-bps:     (get royalty-bps pat),
        license-count:   (get license-count pat),
        total-earned:    (get total-earned pat),
        endorsements:    (get count (default-to { count: u0 } (map-get? endorsement-counts { patent-id: patent-id }))),
        filed-at:        (get filed-at pat),
        expires-at:      (get expires-at pat),
        is-active:       (patent-is-active patent-id)
      })
    ERR-NOT-FOUND
  )
)
