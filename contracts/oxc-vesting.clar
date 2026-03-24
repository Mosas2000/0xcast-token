;; OXC Vesting Contract
;; Token vesting schedules for team, advisors, and partners

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u4001))
(define-constant ERR-SCHEDULE-NOT-FOUND (err u4002))
(define-constant ERR-NO-TOKENS-AVAILABLE (err u4003))
(define-constant ERR-INVALID-SCHEDULE (err u4004))
(define-constant ERR-ALREADY-REVOKED (err u4005))

;; Data vars
(define-data-var schedule-count uint u0)

;; Data maps
(define-map vesting-schedules
  uint
  {
    beneficiary: principal,
    total-amount: uint,
    claimed-amount: uint,
    start-block: uint,
    cliff-blocks: uint,
    duration-blocks: uint,
    revocable: bool,
    revoked: bool
  }
)

(define-map beneficiary-schedules principal (list 10 uint))

;; --- Read-only functions ---

;; Get vesting schedule
(define-read-only (get-schedule (schedule-id uint))
  (map-get? vesting-schedules schedule-id)
)

;; Get schedules for beneficiary
(define-read-only (get-beneficiary-schedules (beneficiary principal))
  (default-to (list) (map-get? beneficiary-schedules beneficiary))
)

;; Calculate vested amount
(define-read-only (get-vested-amount (schedule-id uint))
  (match (map-get? vesting-schedules schedule-id)
    schedule
    (if (get revoked schedule)
      (ok u0)
      (let (
        (elapsed (if (> block-height (get start-block schedule))
                    (- block-height (get start-block schedule))
                    u0))
        (cliff (get cliff-blocks schedule))
        (duration (get duration-blocks schedule))
        (total (get total-amount schedule))
      )
        (if (< elapsed cliff)
          (ok u0)
          (if (>= elapsed duration)
            (ok total)
            (ok (/ (* total elapsed) duration))
          )
        )
      )
    )
    (ok u0)
  )
)

;; Calculate claimable amount
(define-read-only (get-claimable-amount (schedule-id uint))
  (match (map-get? vesting-schedules schedule-id)
    schedule
    (let ((vested (unwrap! (get-vested-amount schedule-id) (err u0))))
      (ok (- vested (get claimed-amount schedule)))
    )
    (ok u0)
  )
)

;; --- Public functions ---

;; Create vesting schedule (only contract owner)
(define-public (create-schedule
  (beneficiary principal)
  (total-amount uint)
  (cliff-blocks uint)
  (duration-blocks uint)
  (revocable bool)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> total-amount u0) ERR-INVALID-SCHEDULE)
    (asserts! (> duration-blocks u0) ERR-INVALID-SCHEDULE)
    (asserts! (<= cliff-blocks duration-blocks) ERR-INVALID-SCHEDULE)
    
    (let ((schedule-id (+ (var-get schedule-count) u1)))
      ;; Transfer tokens to this contract
      (try! (contract-call? .oxc-token transfer total-amount tx-sender (as-contract tx-sender) none))
      
      ;; Create schedule
      (map-set vesting-schedules schedule-id {
        beneficiary: beneficiary,
        total-amount: total-amount,
        claimed-amount: u0,
        start-block: block-height,
        cliff-blocks: cliff-blocks,
        duration-blocks: duration-blocks,
        revocable: revocable,
        revoked: false
      })
      
      ;; Track beneficiary's schedules
      (map-set beneficiary-schedules beneficiary 
        (unwrap! (as-max-len? 
          (append (get-beneficiary-schedules beneficiary) schedule-id) 
          u10
        ) ERR-INVALID-SCHEDULE)
      )
      
      (var-set schedule-count schedule-id)
      (print { type: "schedule-created", id: schedule-id, beneficiary: beneficiary, amount: total-amount })
      (ok schedule-id)
    )
  )
)

;; Claim vested tokens
(define-public (claim (schedule-id uint))
  (let (
    (schedule (unwrap! (map-get? vesting-schedules schedule-id) ERR-SCHEDULE-NOT-FOUND))
    (claimable (unwrap! (get-claimable-amount schedule-id) ERR-NO-TOKENS-AVAILABLE))
  )
    (asserts! (is-eq tx-sender (get beneficiary schedule)) ERR-NOT-AUTHORIZED)
    (asserts! (> claimable u0) ERR-NO-TOKENS-AVAILABLE)
    (asserts! (not (get revoked schedule)) ERR-ALREADY-REVOKED)
    
    ;; Transfer tokens to beneficiary
    (try! (as-contract (contract-call? .oxc-token transfer claimable tx-sender tx-sender none)))
    
    ;; Update claimed amount
    (map-set vesting-schedules schedule-id 
      (merge schedule { claimed-amount: (+ (get claimed-amount schedule) claimable) })
    )
    
    (print { type: "tokens-claimed", schedule-id: schedule-id, amount: claimable })
    (ok claimable)
  )
)

;; Revoke vesting schedule (only owner, only if revocable)
(define-public (revoke (schedule-id uint))
  (let ((schedule (unwrap! (map-get? vesting-schedules schedule-id) ERR-SCHEDULE-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get revocable schedule) ERR-NOT-AUTHORIZED)
    (asserts! (not (get revoked schedule)) ERR-ALREADY-REVOKED)
    
    (let (
      (vested (unwrap! (get-vested-amount schedule-id) ERR-NO-TOKENS-AVAILABLE))
      (unvested (- (get total-amount schedule) vested))
    )
      ;; Return unvested tokens to owner
      (if (> unvested u0)
        (try! (as-contract (contract-call? .oxc-token transfer unvested tx-sender CONTRACT-OWNER none)))
        true
      )
      
      ;; Mark as revoked
      (map-set vesting-schedules schedule-id (merge schedule { revoked: true }))
      (print { type: "schedule-revoked", schedule-id: schedule-id, unvested-returned: unvested })
      (ok true)
    )
  )
)
