;; OXC Token - SIP-010 Fungible Token
;; Governance and utility token for 0xCast prediction markets

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u1001))
(define-constant ERR-NOT-TOKEN-OWNER (err u1002))
(define-constant ERR-INSUFFICIENT-BALANCE (err u1003))
(define-constant ERR-INVALID-AMOUNT (err u1004))

;; Token configuration
(define-constant TOKEN-NAME "0xCast Token")
(define-constant TOKEN-SYMBOL "OXC")
(define-constant TOKEN-DECIMALS u6)
(define-constant TOTAL-SUPPLY u100000000000000) ;; 100M with 6 decimals

;; Data vars
(define-data-var token-uri (optional (string-utf8 256)) (some u"https://0xcast.com/token/metadata.json"))

;; Data maps
(define-map balances principal uint)
(define-map allowances { owner: principal, spender: principal } uint)

;; SIP-010 Trait Implementation
(impl-trait 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE.sip-010-trait-ft-standard.sip-010-trait)

;; --- Read-only functions ---

;; Get token name
(define-read-only (get-name)
  (ok TOKEN-NAME)
)

;; Get token symbol
(define-read-only (get-symbol)
  (ok TOKEN-SYMBOL)
)

;; Get token decimals
(define-read-only (get-decimals)
  (ok TOKEN-DECIMALS)
)

;; Get token URI
(define-read-only (get-token-uri)
  (ok (var-get token-uri))
)

;; Get total supply
(define-read-only (get-total-supply)
  (ok TOTAL-SUPPLY)
)

;; Get balance of address
(define-read-only (get-balance (account principal))
  (ok (default-to u0 (map-get? balances account)))
)

;; Get allowance
(define-read-only (get-allowance (owner principal) (spender principal))
  (ok (default-to u0 (map-get? allowances { owner: owner, spender: spender })))
)

;; --- Public functions ---

;; Transfer tokens
(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (is-eq tx-sender sender) ERR-NOT-TOKEN-OWNER)
    (let ((sender-balance (default-to u0 (map-get? balances sender))))
      (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
      (map-set balances sender (- sender-balance amount))
      (map-set balances recipient (+ (default-to u0 (map-get? balances recipient)) amount))
      (match memo to-print (print to-print) 0x)
      (print { type: "transfer", sender: sender, recipient: recipient, amount: amount })
      (ok true)
    )
  )
)

;; Approve spender
(define-public (approve (spender principal) (amount uint))
  (begin
    (map-set allowances { owner: tx-sender, spender: spender } amount)
    (print { type: "approval", owner: tx-sender, spender: spender, amount: amount })
    (ok true)
  )
)

;; Transfer from (using allowance)
(define-public (transfer-from (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (let (
      (allowance (default-to u0 (map-get? allowances { owner: sender, spender: tx-sender })))
      (sender-balance (default-to u0 (map-get? balances sender)))
    )
      (asserts! (>= allowance amount) ERR-NOT-AUTHORIZED)
      (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
      (map-set allowances { owner: sender, spender: tx-sender } (- allowance amount))
      (map-set balances sender (- sender-balance amount))
      (map-set balances recipient (+ (default-to u0 (map-get? balances recipient)) amount))
      (match memo to-print (print to-print) 0x)
      (print { type: "transfer-from", sender: sender, recipient: recipient, amount: amount, spender: tx-sender })
      (ok true)
    )
  )
)

;; --- Admin functions ---

;; Set token URI (only contract owner)
(define-public (set-token-uri (new-uri (optional (string-utf8 256))))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set token-uri new-uri)
    (ok true)
  )
)

;; --- Initial distribution ---
;; Mint initial supply to contract owner on deployment
(map-set balances CONTRACT-OWNER TOTAL-SUPPLY)
