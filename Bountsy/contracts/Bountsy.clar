;; Bountsy Smart Contract
;; A decentralized bounty system for task rewards and completion incentives

;; Constants
(define-constant system-owner tx-sender)
(define-constant err-owner-access-only (err u100))
(define-constant err-bounty-not-exists (err u101))
(define-constant err-permission-denied (err u102))
(define-constant err-amount-error (err u103))
(define-constant err-bounty-locked (err u104))
(define-constant err-insufficient-rewards (err u105))
(define-constant err-already-pledged (err u106))
(define-constant err-balance-too-low (err u107))
(define-constant err-expired-bounty (err u108))
(define-constant err-still-valid (err u109))
(define-constant err-invalid-expiry (err u110))

;; Data Variables
(define-data-var bounty-index uint u1)
(define-data-var service-charge uint u250) ;; 2.5% service charge (250 basis points)

;; Data Maps
(define-map bounties
  uint
  {
    issuer: principal,
    task-title: (string-ascii 100),
    task-details: (string-ascii 500),
    reward-pool: uint,
    pledged-total: uint,
    expiry-block: uint,
    open-status: bool,
    claimed-status: bool,
    winner: principal
  }
)

(define-map pledges
  {bounty-id: uint, backer: principal}
  {pledge-amount: uint, pledge-time: uint}
)

(define-map backer-pledges
  {bounty-id: uint, backer: principal}
  uint
)

(define-map bounty-backers
  uint
  (list 100 principal)
)

;; Read-only functions
(define-read-only (get-bounty (bounty-id uint))
  (map-get? bounties bounty-id)
)

(define-read-only (get-pledge (bounty-id uint) (backer principal))
  (map-get? pledges {bounty-id: bounty-id, backer: backer})
)

(define-read-only (get-backer-pledge (bounty-id uint) (backer principal))
  (default-to u0 (map-get? backer-pledges {bounty-id: bounty-id, backer: backer}))
)

(define-read-only (get-bounty-backers (bounty-id uint))
  (default-to (list) (map-get? bounty-backers bounty-id))
)

(define-read-only (get-bounty-index)
  (var-get bounty-index)
)

(define-read-only (get-service-charge)
  (var-get service-charge)
)

(define-read-only (check-bounty-expired (bounty-id uint))
  (match (get-bounty bounty-id)
    bounty-details (> stacks-block-height (get expiry-block bounty-details))
    true
  )
)

(define-read-only (calculate-service-charge (amount uint))
  (/ (* amount (var-get service-charge)) u10000)
)

;; Private functions
(define-private (add-backer-to-list (bounty-id uint) (backer principal))
  (let (
    (current-backers (get-bounty-backers bounty-id))
  )
    (if (is-none (index-of current-backers backer))
      (begin
        (map-set bounty-backers bounty-id (unwrap! (as-max-len? (append current-backers backer) u100) (err u999)))
        (ok true)
      )
      (ok true)
    )
  )
)

;; Public functions
(define-public (post-bounty (task-title (string-ascii 100)) (task-details (string-ascii 500)) (reward-pool uint) (expiry-block uint) (winner principal))
  (let (
    (bounty-id (var-get bounty-index))
  )
    (asserts! (> reward-pool u0) err-amount-error)
    (asserts! (> expiry-block stacks-block-height) err-invalid-expiry)
    
    (map-set bounties bounty-id {
      issuer: tx-sender,
      task-title: task-title,
      task-details: task-details,
      reward-pool: reward-pool,
      pledged-total: u0,
      expiry-block: expiry-block,
      open-status: true,
      claimed-status: false,
      winner: winner
    })
    
    (var-set bounty-index (+ bounty-id u1))
    (ok bounty-id)
  )
)

(define-public (pledge-to-bounty (bounty-id uint) (amount uint))
  (let (
    (bounty-details (unwrap! (get-bounty bounty-id) err-bounty-not-exists))
    (previous-pledge (get-backer-pledge bounty-id tx-sender))
  )
    (asserts! (> amount u0) err-amount-error)
    (asserts! (get open-status bounty-details) err-bounty-locked)
    (asserts! (not (check-bounty-expired bounty-id)) err-expired-bounty)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set pledges {bounty-id: bounty-id, backer: tx-sender} {
      pledge-amount: amount,
      pledge-time: stacks-block-height
    })
    
    (map-set backer-pledges {bounty-id: bounty-id, backer: tx-sender} (+ previous-pledge amount))
    
    (try! (add-backer-to-list bounty-id tx-sender))
    
    (map-set bounties bounty-id (merge bounty-details {
      pledged-total: (+ (get pledged-total bounty-details) amount)
    }))
    
    (ok true)
  )
)

(define-public (release-bounty (bounty-id uint))
  (let (
    (bounty-details (unwrap! (get-bounty bounty-id) err-bounty-not-exists))
    (charge-amount (calculate-service-charge (get pledged-total bounty-details)))
    (winner-payout (- (get pledged-total bounty-details) charge-amount))
  )
    (asserts! (or (is-eq tx-sender (get issuer bounty-details)) (is-eq tx-sender system-owner)) err-permission-denied)
    (asserts! (get open-status bounty-details) err-bounty-locked)
    (asserts! (>= (get pledged-total bounty-details) (get reward-pool bounty-details)) err-insufficient-rewards)
    
    (try! (as-contract (stx-transfer? winner-payout tx-sender (get winner bounty-details))))
    (try! (as-contract (stx-transfer? charge-amount tx-sender system-owner)))
    
    (map-set bounties bounty-id (merge bounty-details {
      open-status: false,
      claimed-status: true
    }))
    
    (ok true)
  )
)

(define-public (revoke-bounty (bounty-id uint))
  (let (
    (bounty-details (unwrap! (get-bounty bounty-id) err-bounty-not-exists))
  )
    (asserts! (or (is-eq tx-sender (get issuer bounty-details)) (is-eq tx-sender system-owner)) err-permission-denied)
    (asserts! (get open-status bounty-details) err-bounty-locked)
    (asserts! (not (get claimed-status bounty-details)) err-bounty-locked)
    
    (map-set bounties bounty-id (merge bounty-details {
      open-status: false
    }))
    
    (ok true)
  )
)

(define-public (return-all-pledges (bounty-id uint))
  (let (
    (bounty-details (unwrap! (get-bounty bounty-id) err-bounty-not-exists))
    (backers (get-bounty-backers bounty-id))
  )
    (asserts! (or (is-eq tx-sender (get issuer bounty-details)) (is-eq tx-sender system-owner)) err-permission-denied)
    (asserts! (not (get open-status bounty-details)) err-bounty-locked)
    (asserts! (not (get claimed-status bounty-details)) err-bounty-locked)
    (asserts! (or (check-bounty-expired bounty-id) (< (get pledged-total bounty-details) (get reward-pool bounty-details))) err-still-valid)
    
    (fold return-backer-pledge backers (ok true))
  )
)

(define-private (return-backer-pledge (backer principal) (last-result (response bool uint)))
  (match last-result
    ok-result (let (
      (bounty-id (var-get bounty-index))
      (return-amount (get-backer-pledge bounty-id backer))
    )
      (if (> return-amount u0)
        (begin
          (try! (as-contract (stx-transfer? return-amount tx-sender backer)))
          (map-delete backer-pledges {bounty-id: bounty-id, backer: backer})
          (ok true)
        )
        (ok true)
      )
    )
    err-result (err err-result)
  )
)

(define-public (reclaim-pledge (bounty-id uint))
  (let (
    (bounty-details (unwrap! (get-bounty bounty-id) err-bounty-not-exists))
    (return-amount (get-backer-pledge bounty-id tx-sender))
  )
    (asserts! (> return-amount u0) err-bounty-not-exists)
    (asserts! (not (get open-status bounty-details)) err-bounty-locked)
    (asserts! (not (get claimed-status bounty-details)) err-bounty-locked)
    
    (try! (as-contract (stx-transfer? return-amount tx-sender tx-sender)))
    
    (map-delete backer-pledges {bounty-id: bounty-id, backer: tx-sender})
    
    (ok true)
  )
)

;; Admin functions
(define-public (adjust-service-charge (new-charge uint))
  (begin
    (asserts! (is-eq tx-sender system-owner) err-owner-access-only)
    (asserts! (<= new-charge u1000) err-amount-error)
    (var-set service-charge new-charge)
    (ok true)
  )
)

(define-public (force-close-bounty (bounty-id uint))
  (let (
    (bounty-details (unwrap! (get-bounty bounty-id) err-bounty-not-exists))
  )
    (asserts! (is-eq tx-sender system-owner) err-owner-access-only)
    
    (map-set bounties bounty-id (merge bounty-details {
      open-status: false
    }))
    
    (ok true)
  )
)