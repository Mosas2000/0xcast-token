;; OXC Treasury Contract
;; DAO-controlled treasury for protocol funds

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u5001))
(define-constant ERR-INSUFFICIENT-FUNDS (err u5002))
(define-constant ERR-INVALID-AMOUNT (err u5003))
(define-constant ERR-TRANSFER-PENDING (err u5004))
(define-constant ERR-TRANSFER-NOT-FOUND (err u5005))
(define-constant ERR-TRANSFER-EXPIRED (err u5006))

;; Treasury configuration
(define-constant TIMELOCK-BLOCKS u288) ;; ~2 days
(define-constant MIN-SIGNERS u2) ;; Minimum signatures required

;; Data vars
(define-data-var transfer-count uint u0)
(define-data-var signers (list 5 principal) (list CONTRACT-OWNER))

;; Data maps
(define-map pending-transfers
  uint
  {
    recipient: principal,
    amount: uint,
    created-at: uint,
    executed: bool,
    signatures: (list 5 principal)
  }
)

;; --- Read-only functions ---

;; Get treasury balance
(define-read-only (get-balance)
  (contract-call? .oxc-token get-balance (as-contract tx-sender))
)

;; Get signers
(define-read-only (get-signers)
  (var-get signers)
)

;; Get pending transfer
(define-read-only (get-transfer (transfer-id uint))
  (map-get? pending-transfers transfer-id)
)

;; Check if address is signer
(define-read-only (is-signer (address principal))
  (is-some (index-of (var-get signers) address))
)

;; Check if transfer can be executed
(define-read-only (can-execute-transfer (transfer-id uint))
  (match (map-get? pending-transfers transfer-id)
    transfer
    (and
      (not (get executed transfer))
      (>= (len (get signatures transfer)) MIN-SIGNERS)
      (>= block-height (+ (get created-at transfer) TIMELOCK-BLOCKS))
    )
    false
  )
)

;; Check if transfer is expired (30 days)
(define-read-only (is-transfer-expired (transfer-id uint))
  (match (map-get? pending-transfers transfer-id)
    transfer
    (> block-height (+ (get created-at transfer) u4320)) ;; ~30 days
    true
  )
)

;; --- Public functions ---

;; Deposit tokens to treasury
(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (contract-call? .oxc-token transfer amount tx-sender (as-contract tx-sender) none))
    (print { type: "treasury-deposit", from: tx-sender, amount: amount })
    (ok true)
  )
)

;; Create transfer request (signers only)
(define-public (create-transfer (recipient principal) (amount uint))
  (begin
    (asserts! (is-signer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (let (
      (balance (unwrap! (get-balance) ERR-INSUFFICIENT-FUNDS))
      (transfer-id (+ (var-get transfer-count) u1))
    )
      (asserts! (>= balance amount) ERR-INSUFFICIENT-FUNDS)
      
      (map-set pending-transfers transfer-id {
        recipient: recipient,
        amount: amount,
        created-at: block-height,
        executed: false,
        signatures: (list tx-sender)
      })
      
      (var-set transfer-count transfer-id)
      (print { type: "transfer-created", id: transfer-id, recipient: recipient, amount: amount })
      (ok transfer-id)
    )
  )
)

;; Sign transfer request
(define-public (sign-transfer (transfer-id uint))
  (let ((transfer (unwrap! (map-get? pending-transfers transfer-id) ERR-TRANSFER-NOT-FOUND)))
    (asserts! (is-signer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get executed transfer)) ERR-TRANSFER-PENDING)
    (asserts! (not (is-transfer-expired transfer-id)) ERR-TRANSFER-EXPIRED)
    (asserts! (is-none (index-of (get signatures transfer) tx-sender)) ERR-NOT-AUTHORIZED)
    
    (map-set pending-transfers transfer-id
      (merge transfer {
        signatures: (unwrap! (as-max-len? 
          (append (get signatures transfer) tx-sender) 
          u5
        ) ERR-NOT-AUTHORIZED)
      })
    )
    
    (print { type: "transfer-signed", id: transfer-id, signer: tx-sender })
    (ok true)
  )
)

;; Execute approved transfer
(define-public (execute-transfer (transfer-id uint))
  (let ((transfer (unwrap! (map-get? pending-transfers transfer-id) ERR-TRANSFER-NOT-FOUND)))
    (asserts! (can-execute-transfer transfer-id) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-transfer-expired transfer-id)) ERR-TRANSFER-EXPIRED)
    
    ;; Execute transfer
    (try! (as-contract (contract-call? .oxc-token transfer 
      (get amount transfer) 
      tx-sender 
      (get recipient transfer) 
      none
    )))
    
    ;; Mark as executed
    (map-set pending-transfers transfer-id (merge transfer { executed: true }))
    
    (print { type: "transfer-executed", id: transfer-id, recipient: (get recipient transfer), amount: (get amount transfer) })
    (ok true)
  )
)

;; --- Admin functions ---

;; Add signer (only contract owner)
(define-public (add-signer (new-signer principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-signer new-signer)) ERR-NOT-AUTHORIZED)
    
    (var-set signers (unwrap! (as-max-len? 
      (append (var-get signers) new-signer) 
      u5
    ) ERR-NOT-AUTHORIZED))
    
    (print { type: "signer-added", signer: new-signer })
    (ok true)
  )
)

;; Remove signer (only contract owner)
(define-public (remove-signer (signer principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-signer signer) ERR-NOT-AUTHORIZED)
    (asserts! (> (len (var-get signers)) MIN-SIGNERS) ERR-NOT-AUTHORIZED)
    
    ;; Filter out the signer
    (var-set signers (filter not-signer (var-get signers)))
    (print { type: "signer-removed", signer: signer })
    (ok true)
  )
)

;; Helper function for filtering
(define-private (not-signer (s principal))
  (not (is-eq s tx-sender))
)
