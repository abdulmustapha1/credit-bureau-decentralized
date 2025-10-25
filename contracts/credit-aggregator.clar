;; Decentralized Credit Bureau - Credit Aggregator
;; Aggregates encrypted credit data from multiple sources
;; Provides privacy-preserving data storage and verification

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u300))
(define-constant ERR_DATA_SOURCE_NOT_FOUND (err u301))
(define-constant ERR_INVALID_DATA_HASH (err u302))
(define-constant ERR_DATA_EXPIRED (err u303))
(define-constant ERR_INSUFFICIENT_VERIFICATION (err u304))
(define-constant ERR_USER_NOT_FOUND (err u305))
(define-constant ERR_PERMISSION_DENIED (err u306))
(define-constant ERR_INVALID_SIGNATURE (err u307))
(define-constant DATA_FRESHNESS_BLOCKS u4320) ;; 30 days assuming ~144 blocks per day
(define-constant MIN_VERIFICATION_SOURCES u3)
(define-constant MAX_DATA_SOURCES u20)
(define-constant VERIFICATION_FEE u100000) ;; 0.1 STX in microstx

;; Data Variables
(define-data-var next-user-id uint u1)
(define-data-var next-source-id uint u1)
(define-data-var total-users uint u0)
(define-data-var total-data-points uint u0)
(define-data-var platform-fee-rate uint u2) ;; 2% platform fee

;; Data Maps

;; User credit profiles
(define-map user-profiles
  { user-id: uint }
  {
    wallet-address: principal,
    encrypted-identity: (string-ascii 128),
    registration-block: uint,
    last-update: uint,
    privacy-settings: uint, ;; Bitfield for privacy preferences
    total-data-sources: uint,
    verification-status: uint
  }
)

;; Principal to user ID mapping
(define-map user-lookup
  { wallet: principal }
  { user-id: uint }
)

;; Data sources registry
(define-map data-sources
  { source-id: uint }
  {
    source-name: (string-ascii 64),
    source-type: uint, ;; 1: Bank, 2: Crypto, 3: Utility, 4: Alternative
    verifier-address: principal,
    is-authorized: bool,
    reputation-score: uint,
    total-verifications: uint,
    accuracy-rate: uint
  }
)

;; User data points from various sources
(define-map user-data
  { user-id: uint, source-id: uint }
  {
    encrypted-data: (string-ascii 256), ;; Encrypted financial data
    data-hash: (buff 64), ;; Hash for integrity verification
    submission-block: uint,
    verification-block: (optional uint),
    verifier: (optional principal),
    data-type: uint, ;; 1: Payment history, 2: Account balance, 3: Transaction volume
    confidence-score: uint,
    is-verified: bool
  }
)

;; Data access permissions
(define-map access-permissions
  { user-id: uint, accessor: principal }
  {
    permission-level: uint, ;; 1: Basic, 2: Detailed, 3: Full
    granted-at: uint,
    expires-at: uint,
    access-count: uint,
    max-access: uint
  }
)

;; Verification challenges
(define-map verification-challenges
  { challenge-id: uint }
  {
    user-id: uint,
    source-id: uint,
    challenger: principal,
    challenge-data: (string-ascii 128),
    submitted-at: uint,
    resolution: (optional bool),
    resolved-by: (optional principal)
  }
)

;; User statistics
(define-map user-stats
  { user-id: uint }
  {
    total-data-points: uint,
    verified-data-points: uint,
    last-activity: uint,
    reputation-score: uint,
    privacy-violations: uint
  }
)

;; Private Functions

(define-private (is-authorized-verifier (verifier principal) (source-id uint))
  (match (map-get? data-sources { source-id: source-id })
    source (and 
      (get is-authorized source)
      (is-eq (get verifier-address source) verifier)
    )
    false
  )
)

(define-private (calculate-confidence-score (source-reputation uint) (data-age uint))
  (let (
    (age-factor (if (> data-age DATA_FRESHNESS_BLOCKS) u50 u100))
    (reputation-factor (/ (* source-reputation u100) u100))
  )
    (/ (* age-factor reputation-factor) u100)
  )
)

(define-private (is-data-fresh (submission-block uint))
  (<= (- block-height submission-block) DATA_FRESHNESS_BLOCKS)
)

(define-private (has-access-permission (user-id uint) (accessor principal))
  (match (map-get? access-permissions { user-id: user-id, accessor: accessor })
    permission (and
      (> (get expires-at permission) block-height)
      (< (get access-count permission) (get max-access permission))
    )
    false
  )
)

(define-private (update-user-stats (user-id uint) (verified bool))
  (let (
    (current-stats (default-to
      { total-data-points: u0, verified-data-points: u0, last-activity: u0, reputation-score: u50, privacy-violations: u0 }
      (map-get? user-stats { user-id: user-id })
    ))
  )
    (map-set user-stats
      { user-id: user-id }
      {
        total-data-points: (+ (get total-data-points current-stats) u1),
        verified-data-points: (if verified (+ (get verified-data-points current-stats) u1) (get verified-data-points current-stats)),
        last-activity: block-height,
        reputation-score: (if verified 
          (if (< (get reputation-score current-stats) u95) (+ (get reputation-score current-stats) u1) u100)
          (get reputation-score current-stats)
        ),
        privacy-violations: (get privacy-violations current-stats)
      }
    )
  )
)

(define-private (encrypt-data-hash (data (string-ascii 256)))
  ;; Simplified hash function for demo - in production would use proper encryption
  (sha256 (unwrap-panic (to-consensus-buff? (concat data "_salt_2023"))))
)

;; Public Functions

;; Register new user profile
(define-public (register-user (encrypted-identity (string-ascii 128)) (privacy-settings uint))
  (let (
    (user-id (var-get next-user-id))
  )
    (asserts! (is-none (map-get? user-lookup { wallet: tx-sender })) ERR_USER_NOT_FOUND)
    
    ;; Create user profile
    (map-set user-profiles
      { user-id: user-id }
      {
        wallet-address: tx-sender,
        encrypted-identity: encrypted-identity,
        registration-block: block-height,
        last-update: block-height,
        privacy-settings: privacy-settings,
        total-data-sources: u0,
        verification-status: u0
      }
    )
    
    ;; Create lookup mapping
    (map-set user-lookup
      { wallet: tx-sender }
      { user-id: user-id }
    )
    
    ;; Initialize user statistics
    (map-set user-stats
      { user-id: user-id }
      {
        total-data-points: u0,
        verified-data-points: u0,
        last-activity: block-height,
        reputation-score: u50,
        privacy-violations: u0
      }
    )
    
    ;; Update counters
    (var-set next-user-id (+ user-id u1))
    (var-set total-users (+ (var-get total-users) u1))
    
    (ok user-id)
  )
)

;; Submit encrypted credit data
(define-public (submit-data 
  (source-id uint)
  (encrypted-data (string-ascii 256))
  (data-type uint)
)
  (let (
    (user-lookup-result (unwrap! (map-get? user-lookup { wallet: tx-sender }) ERR_USER_NOT_FOUND))
    (user-id (get user-id user-lookup-result))
    (source (unwrap! (map-get? data-sources { source-id: source-id }) ERR_DATA_SOURCE_NOT_FOUND))
    (data-hash (encrypt-data-hash encrypted-data))
    (confidence (calculate-confidence-score (get reputation-score source) u0))
  )
    (asserts! (get is-authorized source) ERR_NOT_AUTHORIZED)
    (asserts! (<= data-type u3) ERR_INVALID_DATA_HASH) ;; Valid data type
    
    ;; Store encrypted data
    (map-set user-data
      { user-id: user-id, source-id: source-id }
      {
        encrypted-data: encrypted-data,
        data-hash: data-hash,
        submission-block: block-height,
        verification-block: none,
        verifier: none,
        data-type: data-type,
        confidence-score: confidence,
        is-verified: false
      }
    )
    
    ;; Update user profile
    (match (map-get? user-profiles { user-id: user-id })
      profile (map-set user-profiles
        { user-id: user-id }
        (merge profile {
          last-update: block-height,
          total-data-sources: (+ (get total-data-sources profile) u1)
        })
      )
      false
    )
    
    ;; Update statistics
    (update-user-stats user-id false)
    (var-set total-data-points (+ (var-get total-data-points) u1))
    
    (ok true)
  )
)

;; Verify submitted data (verifier only)
(define-public (verify-data 
  (user-id uint)
  (source-id uint)
  (verification-result bool)
  (verification-notes (string-ascii 128))
)
  (let (
    (data-entry (unwrap! (map-get? user-data { user-id: user-id, source-id: source-id }) ERR_DATA_SOURCE_NOT_FOUND))
  )
    (asserts! (is-authorized-verifier tx-sender source-id) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (get verification-block data-entry)) ERR_INSUFFICIENT_VERIFICATION) ;; Not already verified
    
    ;; Pay verification fee
    (try! (stx-transfer? VERIFICATION_FEE tx-sender (as-contract tx-sender)))
    
    ;; Update data verification
    (map-set user-data
      { user-id: user-id, source-id: source-id }
      (merge data-entry {
        verification-block: (some block-height),
        verifier: (some tx-sender),
        is-verified: verification-result
      })
    )
    
    ;; Update source statistics
    (match (map-get? data-sources { source-id: source-id })
      source (map-set data-sources
        { source-id: source-id }
        (merge source {
          total-verifications: (+ (get total-verifications source) u1),
          accuracy-rate: (if verification-result 
            (if (< (get accuracy-rate source) u99) (+ (get accuracy-rate source) u1) u100)
            (if (> (get accuracy-rate source) u1) (- (get accuracy-rate source) u1) u0)
          )
        })
      )
      false
    )
    
    ;; Update user statistics
    (update-user-stats user-id verification-result)
    
    (ok verification-result)
  )
)

;; Grant data access permission
(define-public (grant-access 
  (accessor principal)
  (permission-level uint)
  (duration-blocks uint)
  (max-access uint)
)
  (let (
    (user-lookup-result (unwrap! (map-get? user-lookup { wallet: tx-sender }) ERR_USER_NOT_FOUND))
    (user-id (get user-id user-lookup-result))
  )
    (asserts! (<= permission-level u3) ERR_PERMISSION_DENIED) ;; Valid permission level
    (asserts! (> max-access u0) ERR_PERMISSION_DENIED) ;; Valid access count
    
    (map-set access-permissions
      { user-id: user-id, accessor: accessor }
      {
        permission-level: permission-level,
        granted-at: block-height,
        expires-at: (+ block-height duration-blocks),
        access-count: u0,
        max-access: max-access
      }
    )
    (ok true)
  )
)

;; Revoke data access permission
(define-public (revoke-access (accessor principal))
  (let (
    (user-lookup-result (unwrap! (map-get? user-lookup { wallet: tx-sender }) ERR_USER_NOT_FOUND))
    (user-id (get user-id user-lookup-result))
  )
    (map-delete access-permissions { user-id: user-id, accessor: accessor })
    (ok true)
  )
)

;; Read-only Functions

;; Get user profile by wallet address
(define-read-only (get-user-profile (wallet principal))
  (match (map-get? user-lookup { wallet: wallet })
    lookup (map-get? user-profiles { user-id: (get user-id lookup) })
    none
  )
)

;; Get user data with privacy controls
(define-read-only (get-user-data (user-id uint) (source-id uint))
  (match (map-get? user-profiles { user-id: user-id })
    profile (if (or 
      (is-eq tx-sender (get wallet-address profile))
      (has-access-permission user-id tx-sender)
    )
      (ok (map-get? user-data { user-id: user-id, source-id: source-id }))
      ERR_PERMISSION_DENIED
    )
    ERR_USER_NOT_FOUND
  )
)

;; Get data source information
(define-read-only (get-data-source (source-id uint))
  (map-get? data-sources { source-id: source-id })
)

;; Get user statistics
(define-read-only (get-user-stats (user-id uint))
  (map-get? user-stats { user-id: user-id })
)

;; Get access permissions
(define-read-only (get-access-permission (user-id uint) (accessor principal))
  (map-get? access-permissions { user-id: user-id, accessor: accessor })
)

;; Check if data is fresh
(define-read-only (check-data-freshness (user-id uint) (source-id uint))
  (match (map-get? user-data { user-id: user-id, source-id: source-id })
    data (ok (is-data-fresh (get submission-block data)))
    ERR_DATA_SOURCE_NOT_FOUND
  )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-users: (var-get total-users),
    total-data-points: (var-get total-data-points),
    platform-fee-rate: (var-get platform-fee-rate),
    next-user-id: (var-get next-user-id),
    data-freshness-blocks: DATA_FRESHNESS_BLOCKS
  }
)

;; Administrative Functions

;; Register new data source
(define-public (register-data-source 
  (source-name (string-ascii 64))
  (source-type uint)
  (verifier-address principal)
)
  (let (
    (source-id (var-get next-source-id))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= source-type u4) ERR_DATA_SOURCE_NOT_FOUND) ;; Valid source type
    
    (map-set data-sources
      { source-id: source-id }
      {
        source-name: source-name,
        source-type: source-type,
        verifier-address: verifier-address,
        is-authorized: true,
        reputation-score: u75, ;; Starting reputation
        total-verifications: u0,
        accuracy-rate: u100
      }
    )
    
    (var-set next-source-id (+ source-id u1))
    (ok source-id)
  )
)

;; Update platform fee rate
(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-rate u10) ERR_PERMISSION_DENIED) ;; Max 10% fee
    (var-set platform-fee-rate new-rate)
    (ok new-rate)
  )
)

;; Deauthorize data source
(define-public (deauthorize-source (source-id uint))
  (let (
    (source (unwrap! (map-get? data-sources { source-id: source-id }) ERR_DATA_SOURCE_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set data-sources
      { source-id: source-id }
      (merge source { is-authorized: false })
    )
    (ok true)
  )
)

