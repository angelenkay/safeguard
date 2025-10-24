;; SafeGuard Network - Decentralized Mutual Aid Protocol
;; Community-driven emergency fund management

(define-constant creator tx-sender)
(define-constant err-creator-access (err u100))
(define-constant err-system-running (err u101))
(define-constant err-system-down (err u102))
(define-constant err-fund-unknown (err u103))
(define-constant err-funds-depleted (err u104))
(define-constant err-not-supporter (err u105))
(define-constant err-claim-unknown (err u106))
(define-constant err-label-required (err u107))
(define-constant err-pledge-required (err u108))
(define-constant err-cap-required (err u109))
(define-constant err-ref-invalid (err u110))
(define-constant err-value-invalid (err u111))
(define-constant err-not-steward (err u112))
(define-constant err-steward-conflict (err u113))
(define-constant err-entry-missing (err u114))
(define-constant err-window-closed (err u115))
(define-constant err-window-invalid (err u116))

(define-data-var system-enabled bool false)
(define-data-var fund-sequence uint u0)
(define-data-var entry-sequence uint u0)

(define-map mutual-funds
  { fund-ref: uint }
  {
    label: (string-ascii 50),
    reserves: uint,
    pledge: uint,
    disbursement-cap: uint,
    supporters: (list 200 principal),
    steward: principal,
    claim-window: uint,
    initialized-at: uint
  }
)

(define-map aid-claims
  { claim-ref: uint }
  {
    fund-ref: uint,
    claimant: principal,
    requested: uint,
    verdict: (string-ascii 20),
    filed-at: uint
  }
)

(define-map operation-entries
  { entry-ref: uint }
  {
    op-type: (string-ascii 20),
    fund-ref: (optional uint),
    claim-ref: (optional uint),
    agent: (optional principal),
    sum: (optional uint)
  }
)

(define-private (log-operation (op-type (string-ascii 20)) (fund-ref (optional uint)) (claim-ref (optional uint)) (agent (optional principal)) (sum (optional uint)))
  (let ((entry-ref (+ (var-get entry-sequence) u1)))
    (var-set entry-sequence entry-ref)
    (map-set operation-entries { entry-ref: entry-ref } { op-type: op-type, fund-ref: fund-ref, claim-ref: claim-ref, agent: agent, sum: sum })
    entry-ref
  )
)

(define-public (enable-system)
  (begin
    (asserts! (is-eq tx-sender creator) err-creator-access)
    (asserts! (not (var-get system-enabled)) err-system-running)
    (var-set system-enabled true)
    (log-operation "enable" none none none none)
    (ok true)
  )
)

(define-public (create-fund (label (string-ascii 50)) (pledge uint) (disbursement-cap uint) (steward principal) (claim-window uint))
  (begin
    (asserts! (var-get system-enabled) err-system-down)
    (asserts! (> (len label) u0) err-label-required)
    (asserts! (> pledge u0) err-pledge-required)
    (asserts! (> disbursement-cap pledge) err-cap-required)
    (asserts! (not (is-eq steward tx-sender)) err-steward-conflict)
    (asserts! (> claim-window u0) err-window-invalid)
    (let ((fund-ref (+ (var-get fund-sequence) u1)) (now (unwrap-panic (get-block-info? time u0))))
      (map-set mutual-funds { fund-ref: fund-ref } { label: label, reserves: u0, pledge: pledge, disbursement-cap: disbursement-cap, supporters: (list), steward: steward, claim-window: claim-window, initialized-at: now })
      (var-set fund-sequence fund-ref)
      (log-operation "create-fund" (some fund-ref) none (some steward) none)
      (ok fund-ref)
    )
  )
)

(define-public (pledge-support (fund-ref uint))
  (begin
    (asserts! (var-get system-enabled) err-system-down)
    (asserts! (> fund-ref u0) err-ref-invalid)
    (asserts! (<= fund-ref (var-get fund-sequence)) err-fund-unknown)
    (let ((fund (unwrap! (map-get? mutual-funds { fund-ref: fund-ref }) err-fund-unknown)))
      (asserts! (is-eq (stx-transfer? (get pledge fund) tx-sender (as-contract tx-sender)) (ok true)) err-funds-depleted)
      (log-operation "pledge-intent" (some fund-ref) none (some tx-sender) none)
      (ok true)
    )
  )
)

(define-public (accept-supporter (fund-ref uint) (supporter principal))
  (begin
    (asserts! (var-get system-enabled) err-system-down)
    (asserts! (> fund-ref u0) err-ref-invalid)
    (asserts! (<= fund-ref (var-get fund-sequence)) err-fund-unknown)
    (let ((fund (unwrap! (map-get? mutual-funds { fund-ref: fund-ref }) err-fund-unknown)))
      (asserts! (is-eq tx-sender (get steward fund)) err-not-steward)
      (asserts! (not (is-eq supporter tx-sender)) err-steward-conflict)
      (map-set mutual-funds { fund-ref: fund-ref } (merge fund { reserves: (+ (get reserves fund) (get pledge fund)), supporters: (unwrap! (as-max-len? (append (get supporters fund) supporter) u200) err-fund-unknown) }))
      (log-operation "accept-supporter" (some fund-ref) none (some supporter) none)
      (ok true)
    )
  )
)

(define-public (file-claim (fund-ref uint) (requested uint))
  (begin
    (asserts! (var-get system-enabled) err-system-down)
    (asserts! (> fund-ref u0) err-ref-invalid)
    (asserts! (<= fund-ref (var-get fund-sequence)) err-fund-unknown)
    (asserts! (> requested u0) err-value-invalid)
    (let ((fund (unwrap! (map-get? mutual-funds { fund-ref: fund-ref }) err-fund-unknown)) (claim-ref (+ (var-get fund-sequence) u1)) (now (unwrap-panic (get-block-info? time u0))))
      (asserts! (is-some (index-of (get supporters fund) tx-sender)) err-not-supporter)
      (asserts! (<= requested (get disbursement-cap fund)) err-funds-depleted)
      (asserts! (<= now (+ (get initialized-at fund) (get claim-window fund))) err-window-closed)
      (map-set aid-claims { claim-ref: claim-ref } { fund-ref: fund-ref, claimant: tx-sender, requested: requested, verdict: "reviewing", filed-at: now })
      (var-set fund-sequence claim-ref)
      (log-operation "file-claim" (some fund-ref) (some claim-ref) (some tx-sender) (some requested))
      (ok claim-ref)
    )
  )
)

(define-public (resolve-claim (claim-ref uint) (grant bool))
  (begin
    (asserts! (var-get system-enabled) err-system-down)
    (asserts! (> claim-ref u0) err-ref-invalid)
    (asserts! (<= claim-ref (var-get fund-sequence)) err-claim-unknown)
    (let ((claim (unwrap! (map-get? aid-claims { claim-ref: claim-ref }) err-claim-unknown)) (fund (unwrap! (map-get? mutual-funds { fund-ref: (get fund-ref claim) }) err-fund-unknown)) (now (unwrap-panic (get-block-info? time u0))))
      (asserts! (is-eq tx-sender (get steward fund)) err-not-steward)
      (asserts! (<= now (+ (get filed-at claim) (get claim-window fund))) err-window-closed)
      (if grant
        (begin
          (asserts! (>= (get reserves fund) (get requested claim)) err-funds-depleted)
          (map-set mutual-funds { fund-ref: (get fund-ref claim) } (merge fund { reserves: (- (get reserves fund) (get requested claim)) }))
          (unwrap! (as-contract (stx-transfer? (get requested claim) tx-sender (get claimant claim))) err-funds-depleted)
          (map-set aid-claims { claim-ref: claim-ref } (merge claim { verdict: "granted" }))
          (log-operation "resolve-claim" (some (get fund-ref claim)) (some claim-ref) (some (get claimant claim)) (some (get requested claim)))
        )
        (begin
          (map-set aid-claims { claim-ref: claim-ref } (merge claim { verdict: "denied" }))
          (log-operation "resolve-claim" (some (get fund-ref claim)) (some claim-ref) (some (get claimant claim)) none)
        )
      )
      (ok true)
    )
  )
)

(define-public (delegate-stewardship (fund-ref uint) (new-steward principal))
  (begin
    (asserts! (var-get system-enabled) err-system-down)
    (asserts! (> fund-ref u0) err-ref-invalid)
    (asserts! (<= fund-ref (var-get fund-sequence)) err-fund-unknown)
    (asserts! (not (is-eq new-steward tx-sender)) err-steward-conflict)
    (let ((fund (unwrap! (map-get? mutual-funds { fund-ref: fund-ref }) err-fund-unknown)))
      (asserts! (is-eq tx-sender (get steward fund)) err-not-steward)
      (map-set mutual-funds { fund-ref: fund-ref } (merge fund { steward: new-steward }))
      (log-operation "delegate" (some fund-ref) none (some new-steward) none)
      (ok true)
    )
  )
)

(define-read-only (lookup-fund (fund-ref uint))
  (begin
    (asserts! (> fund-ref u0) err-ref-invalid)
    (asserts! (<= fund-ref (var-get fund-sequence)) err-fund-unknown)
    (ok (unwrap! (map-get? mutual-funds { fund-ref: fund-ref }) err-fund-unknown))
  )
)

(define-read-only (lookup-claim (claim-ref uint))
  (begin
    (asserts! (> claim-ref u0) err-ref-invalid)
    (asserts! (<= claim-ref (var-get fund-sequence)) err-claim-unknown)
    (ok (unwrap! (map-get? aid-claims { claim-ref: claim-ref }) err-claim-unknown))
  )
)

(define-read-only (lookup-entry (entry-ref uint))
  (begin
    (asserts! (> entry-ref u0) err-ref-invalid)
    (asserts! (<= entry-ref (var-get entry-sequence)) err-entry-missing)
    (ok (unwrap! (map-get? operation-entries { entry-ref: entry-ref }) err-entry-missing))
  )
)

(define-read-only (count-entries)
  (ok (var-get entry-sequence))
)