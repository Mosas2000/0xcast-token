;; OXC Governance Contract
;; On-chain voting for 0xCast protocol governance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u3001))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u3002))
(define-constant ERR-ALREADY-VOTED (err u3003))
(define-constant ERR-VOTING-CLOSED (err u3004))
(define-constant ERR-PROPOSAL-ACTIVE (err u3005))
(define-constant ERR-NO-VOTING-POWER (err u3006))
(define-constant ERR-INVALID-PROPOSAL (err u3007))

;; Governance configuration
(define-constant VOTING-PERIOD u1008) ;; ~7 days in blocks
(define-constant EXECUTION-DELAY u144) ;; ~1 day delay after voting ends
(define-constant MIN-PROPOSAL-STAKE u100000000000) ;; 100 OXC to create proposal
(define-constant QUORUM-THRESHOLD u10) ;; 10% of total staked must vote

;; Proposal types
(define-constant PROPOSAL-TYPE-PARAMETER u1)
(define-constant PROPOSAL-TYPE-TREASURY u2)
(define-constant PROPOSAL-TYPE-UPGRADE u3)

;; Data vars
(define-data-var proposal-count uint u0)

;; Data maps
(define-map proposals 
  uint 
  {
    proposer: principal,
    title: (string-utf8 100),
    description: (string-utf8 500),
    proposal-type: uint,
    start-block: uint,
    end-block: uint,
    for-votes: uint,
    against-votes: uint,
    executed: bool,
    cancelled: bool
  }
)

(define-map votes 
  { proposal-id: uint, voter: principal }
  { vote: bool, amount: uint }
)

;; --- Read-only functions ---

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get vote for user on proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get proposal count
(define-read-only (get-proposal-count)
  (var-get proposal-count)
)

;; Check if voting is active
(define-read-only (is-voting-active (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
    (and 
      (>= block-height (get start-block proposal))
      (<= block-height (get end-block proposal))
      (not (get cancelled proposal))
    )
    false
  )
)

;; Check if proposal passed
(define-read-only (has-proposal-passed (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
    (and
      (> block-height (get end-block proposal))
      (not (get cancelled proposal))
      (> (get for-votes proposal) (get against-votes proposal))
    )
    false
  )
)

;; Check if proposal can be executed
(define-read-only (can-execute (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
    (and
      (has-proposal-passed proposal-id)
      (>= block-height (+ (get end-block proposal) EXECUTION-DELAY))
      (not (get executed proposal))
    )
    false
  )
)

;; Get voting power (based on staked OXC)
(define-read-only (get-voting-power (voter principal))
  (match (contract-call? .oxc-staking get-stake voter)
    stake-info (get amount stake-info)
    u0
  )
)

;; --- Public functions ---

;; Create a new proposal
(define-public (create-proposal 
  (title (string-utf8 100))
  (description (string-utf8 500))
  (proposal-type uint)
)
  (let (
    (voting-power (get-voting-power tx-sender))
    (proposal-id (+ (var-get proposal-count) u1))
  )
    (asserts! (>= voting-power MIN-PROPOSAL-STAKE) ERR-NO-VOTING-POWER)
    (asserts! (or 
      (is-eq proposal-type PROPOSAL-TYPE-PARAMETER)
      (is-eq proposal-type PROPOSAL-TYPE-TREASURY)
      (is-eq proposal-type PROPOSAL-TYPE-UPGRADE)
    ) ERR-INVALID-PROPOSAL)
    
    (map-set proposals proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      proposal-type: proposal-type,
      start-block: block-height,
      end-block: (+ block-height VOTING-PERIOD),
      for-votes: u0,
      against-votes: u0,
      executed: false,
      cancelled: false
    })
    (var-set proposal-count proposal-id)
    (print { type: "proposal-created", id: proposal-id, proposer: tx-sender, title: title })
    (ok proposal-id)
  )
)

;; Cast vote on proposal
(define-public (vote (proposal-id uint) (support bool))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (voting-power (get-voting-power tx-sender))
  )
    (asserts! (is-voting-active proposal-id) ERR-VOTING-CLOSED)
    (asserts! (> voting-power u0) ERR-NO-VOTING-POWER)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    
    ;; Record vote
    (map-set votes { proposal-id: proposal-id, voter: tx-sender } { vote: support, amount: voting-power })
    
    ;; Update vote counts
    (map-set proposals proposal-id 
      (merge proposal {
        for-votes: (if support (+ (get for-votes proposal) voting-power) (get for-votes proposal)),
        against-votes: (if (not support) (+ (get against-votes proposal) voting-power) (get against-votes proposal))
      })
    )
    
    (print { type: "vote-cast", proposal-id: proposal-id, voter: tx-sender, support: support, amount: voting-power })
    (ok true)
  )
)

;; Cancel proposal (only proposer, before voting ends)
(define-public (cancel-proposal (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get proposer proposal)) ERR-NOT-AUTHORIZED)
    (asserts! (is-voting-active proposal-id) ERR-VOTING-CLOSED)
    
    (map-set proposals proposal-id (merge proposal { cancelled: true }))
    (print { type: "proposal-cancelled", id: proposal-id })
    (ok true)
  )
)

;; Execute passed proposal
(define-public (execute-proposal (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (can-execute proposal-id) ERR-NOT-AUTHORIZED)
    
    (map-set proposals proposal-id (merge proposal { executed: true }))
    (print { type: "proposal-executed", id: proposal-id })
    (ok true)
  )
)
