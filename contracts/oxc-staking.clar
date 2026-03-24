;; OXC Staking Contract
;; Stake OXC tokens to earn rewards and participate in governance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u2001))
(define-constant ERR-INSUFFICIENT-BALANCE (err u2002))
(define-constant ERR-NO-STAKE (err u2003))
(define-constant ERR-STAKE-LOCKED (err u2004))
(define-constant ERR-INVALID-AMOUNT (err u2005))

;; Staking configuration
(define-constant MIN-STAKE-AMOUNT u1000000) ;; 1 OXC minimum
(define-constant LOCK-PERIOD u144) ;; ~1 day in blocks (10 min blocks)
(define-constant REWARD-RATE u100) ;; 1% per epoch (basis points)

;; Data vars
(define-data-var total-staked uint u0)
(define-data-var reward-pool uint u0)
(define-data-var last-reward-block uint block-height)

;; Data maps
(define-map stakes 
  principal 
  { 
    amount: uint,
    start-block: uint,
    rewards-claimed: uint
  }
)

;; --- Read-only functions ---

;; Get stake info for user
(define-read-only (get-stake (user principal))
  (map-get? stakes user)
)

;; Get total staked
(define-read-only (get-total-staked)
  (var-get total-staked)
)

;; Get reward pool
(define-read-only (get-reward-pool)
  (var-get reward-pool)
)

;; Calculate pending rewards for user
(define-read-only (get-pending-rewards (user principal))
  (match (map-get? stakes user)
    stake-info
    (let (
      (blocks-staked (- block-height (get start-block stake-info)))
      (stake-amount (get amount stake-info))
      (total (var-get total-staked))
    )
      (if (> total u0)
        (ok (/ (* (* stake-amount blocks-staked) REWARD-RATE) u10000))
        (ok u0)
      )
    )
    (ok u0)
  )
)

;; Check if stake is unlocked
(define-read-only (is-stake-unlocked (user principal))
  (match (map-get? stakes user)
    stake-info
    (>= (- block-height (get start-block stake-info)) LOCK-PERIOD)
    false
  )
)

;; --- Public functions ---

;; Stake OXC tokens
(define-public (stake (amount uint))
  (begin
    (asserts! (>= amount MIN-STAKE-AMOUNT) ERR-INVALID-AMOUNT)
    (let (
      (current-stake (default-to { amount: u0, start-block: block-height, rewards-claimed: u0 } (map-get? stakes tx-sender)))
      (new-amount (+ (get amount current-stake) amount))
    )
      ;; Transfer tokens to this contract
      (try! (contract-call? .oxc-token transfer amount tx-sender (as-contract tx-sender) none))
      ;; Update stake
      (map-set stakes tx-sender {
        amount: new-amount,
        start-block: block-height,
        rewards-claimed: (get rewards-claimed current-stake)
      })
      (var-set total-staked (+ (var-get total-staked) amount))
      (print { type: "stake", user: tx-sender, amount: amount, total: new-amount })
      (ok true)
    )
  )
)

;; Unstake OXC tokens
(define-public (unstake (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (let ((stake-info (unwrap! (map-get? stakes tx-sender) ERR-NO-STAKE)))
      (asserts! (>= (get amount stake-info) amount) ERR-INSUFFICIENT-BALANCE)
      (asserts! (is-stake-unlocked tx-sender) ERR-STAKE-LOCKED)
      (let ((new-amount (- (get amount stake-info) amount)))
        ;; Transfer tokens back to user
        (try! (as-contract (contract-call? .oxc-token transfer amount tx-sender tx-sender none)))
        ;; Update or remove stake
        (if (is-eq new-amount u0)
          (map-delete stakes tx-sender)
          (map-set stakes tx-sender {
            amount: new-amount,
            start-block: (get start-block stake-info),
            rewards-claimed: (get rewards-claimed stake-info)
          })
        )
        (var-set total-staked (- (var-get total-staked) amount))
        (print { type: "unstake", user: tx-sender, amount: amount, remaining: new-amount })
        (ok true)
      )
    )
  )
)

;; Claim rewards
(define-public (claim-rewards)
  (let (
    (stake-info (unwrap! (map-get? stakes tx-sender) ERR-NO-STAKE))
    (pending (unwrap! (get-pending-rewards tx-sender) ERR-NO-STAKE))
  )
    (asserts! (> pending u0) ERR-INVALID-AMOUNT)
    (asserts! (<= pending (var-get reward-pool)) ERR-INSUFFICIENT-BALANCE)
    ;; Transfer rewards
    (try! (as-contract (contract-call? .oxc-token transfer pending tx-sender tx-sender none)))
    ;; Update stake info
    (map-set stakes tx-sender {
      amount: (get amount stake-info),
      start-block: block-height,
      rewards-claimed: (+ (get rewards-claimed stake-info) pending)
    })
    (var-set reward-pool (- (var-get reward-pool) pending))
    (print { type: "claim-rewards", user: tx-sender, amount: pending })
    (ok pending)
  )
)

;; --- Admin functions ---

;; Add to reward pool
(define-public (add-rewards (amount uint))
  (begin
    (try! (contract-call? .oxc-token transfer amount tx-sender (as-contract tx-sender) none))
    (var-set reward-pool (+ (var-get reward-pool) amount))
    (print { type: "add-rewards", from: tx-sender, amount: amount })
    (ok true)
  )
)
