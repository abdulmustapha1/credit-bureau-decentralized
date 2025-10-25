;; Decentralized Credit Bureau - Score Calculator
;; Calculates credit scores using privacy-preserving algorithms
;; Provides transparent and auditable credit scoring mechanisms

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u400))
(define-constant ERR_INVALID_SCORE_PARAMETERS (err u401))
(define-constant ERR_INSUFFICIENT_DATA (err u402))
(define-constant ERR_SCORE_NOT_FOUND (err u403))
(define-constant ERR_ALGORITHM_NOT_FOUND (err u404))
(define-constant ERR_INVALID_WEIGHT (err u405))
(define-constant ERR_USER_NOT_FOUND (err u406))
(define-constant ERR_LENDER_NOT_AUTHORIZED (err u407))
(define-constant MIN_CREDIT_SCORE u300)
(define-constant MAX_CREDIT_SCORE u850)
(define-constant SCORE_CALCULATION_FEE u50000) ;; 0.05 STX
(define-constant MIN_DATA_POINTS u5) ;; Minimum data points for scoring
(define-constant SCORE_VALIDITY_BLOCKS u2160) ;; 15 days validity

;; Data Variables
(define-data-var next-score-id uint u1)
(define-data-var next-algorithm-id uint u1)
(define-data-var total-scores-calculated uint u0)
(define-data-var default-algorithm-id uint u1)
(define-data-var score-request-fee uint u25000) ;; 0.025 STX for score requests

;; Data Maps

;; Credit scoring algorithms with weights
(define-map scoring-algorithms
  { algorithm-id: uint }
  {
    algorithm-name: (string-ascii 64),
    creator: principal,
    is-active: bool,
    payment-history-weight: uint, ;; Out of 100
    credit-utilization-weight: uint,
    credit-length-weight: uint,
    credit-mix-weight: uint,
    new-credit-weight: uint,
    alternative-data-weight: uint,
    created-at: uint,
    usage-count: uint,
    accuracy-rating: uint
  }
)

;; User credit scores with history
(define-map credit-scores
  { user-id: uint, score-id: uint }
  {
    credit-score: uint,
    algorithm-used: uint,
    calculation-timestamp: uint,
    data-points-used: uint,
    confidence-level: uint, ;; Percentage confidence in score accuracy
    score-breakdown: {
      payment-history-score: uint,
      utilization-score: uint,
      length-score: uint,
      mix-score: uint,
      new-credit-score: uint,
      alternative-score: uint
    },
    is-current: bool
  }
)

;; Score access logs for lenders
(define-map score-access-log
  { access-id: uint }
  {
    user-id: uint,
    lender: principal,
    score-accessed: uint,
    access-timestamp: uint,
    permission-level: uint,
    fee-paid: uint
  }
)

;; Authorized lenders and their access levels
(define-map authorized-lenders
  { lender: principal }
  {
    is-authorized: bool,
    access-level: uint, ;; 1: Basic, 2: Detailed, 3: Full
    total-requests: uint,
    fee-rate: uint, ;; Custom fee rate for this lender
    registration-date: uint,
    compliance-status: bool
  }
)

;; Score calculation requests
(define-map score-requests
  { request-id: uint }
  {
    user-id: uint,
    requester: principal,
    algorithm-preference: uint,
    submitted-at: uint,
    completed-at: (optional uint),
    status: uint, ;; 1: Pending, 2: Completed, 3: Failed
    fee-paid: uint
  }
)

;; User score statistics
(define-map user-score-stats
  { user-id: uint }
  {
    total-scores-calculated: uint,
    current-score: uint,
    highest-score: uint,
    lowest-score: uint,
    last-calculation: uint,
    score-trend: uint, ;; 1: Improving, 2: Stable, 3: Declining
    lender-requests: uint
  }
)

;; Algorithm performance metrics
(define-map algorithm-metrics
  { algorithm-id: uint }
  {
    total-calculations: uint,
    average-score: uint,
    accuracy-votes: uint,
    positive-feedback: uint,
    last-used: uint,
    performance-score: uint
  }
)

;; Private Functions

(define-private (calculate-payment-history-score (payment-data uint) (weight uint))
  ;; Simplified calculation - in production would analyze actual payment patterns
  (let (
    (base-score (if (> payment-data u80) u40 (/ (* payment-data u40) u80)))
  )
    (/ (* base-score weight) u100)
  )
)

(define-private (calculate-utilization-score (utilization-rate uint) (weight uint))
  (let (
    (base-score (if (< utilization-rate u30) u35 (- u35 (/ (* (- utilization-rate u30) u35) u70))))
  )
    (/ (* base-score weight) u100)
  )
)

(define-private (calculate-credit-length-score (months uint) (weight uint))
  (let (
    (base-score (if (> months u84) u15 (/ (* months u15) u84))) ;; 7 years = 84 months
  )
    (/ (* base-score weight) u100)
  )
)

(define-private (calculate-credit-mix-score (account-types uint) (weight uint))
  (let (
    (base-score (if (> account-types u4) u10 (/ (* account-types u10) u4)))
  )
    (/ (* base-score weight) u100)
  )
)

(define-private (calculate-alternative-score (alt-data-points uint) (weight uint))
  (let (
    (base-score (if (> alt-data-points u10) u20 (/ (* alt-data-points u20) u10)))
  )
    (/ (* base-score weight) u100)
  )
)

(define-private (normalize-score (raw-score uint))
  (let (
    (normalized (+ MIN_CREDIT_SCORE (/ (* raw-score (- MAX_CREDIT_SCORE MIN_CREDIT_SCORE)) u100)))
  )
    (if (> normalized MAX_CREDIT_SCORE) MAX_CREDIT_SCORE normalized)
  )
)

(define-private (is-authorized-lender (lender principal))
  (default-to false (get is-authorized (map-get? authorized-lenders { lender: lender })))
)

(define-private (calculate-confidence-level (data-points uint) (data-freshness uint))
  (let (
    (data-factor (if (>= data-points MIN_DATA_POINTS) u80 (/ (* data-points u80) MIN_DATA_POINTS)))
    (freshness-factor (if (< data-freshness u30) u20 u10)) ;; Fresher data = higher confidence
  )
    (+ data-factor freshness-factor)
  )
)

(define-private (update-algorithm-metrics (algorithm-id uint) (calculated-score uint))
  (let (
    (current-metrics (default-to
      { total-calculations: u0, average-score: u0, accuracy-votes: u0, positive-feedback: u0, last-used: u0, performance-score: u50 }
      (map-get? algorithm-metrics { algorithm-id: algorithm-id })
    ))
    (new-total (+ (get total-calculations current-metrics) u1))
    (new-average (/ (+ (* (get average-score current-metrics) (get total-calculations current-metrics)) calculated-score) new-total))
  )
    (map-set algorithm-metrics
      { algorithm-id: algorithm-id }
      (merge current-metrics {
        total-calculations: new-total,
        average-score: new-average,
        last-used: block-height
      })
    )
  )
)

(define-private (update-user-score-stats (user-id uint) (new-score uint))
  (let (
    (current-stats (default-to
      { total-scores-calculated: u0, current-score: u0, highest-score: u0, lowest-score: MAX_CREDIT_SCORE, last-calculation: u0, score-trend: u2, lender-requests: u0 }
      (map-get? user-score-stats { user-id: user-id })
    ))
    (trend (if (> new-score (get current-score current-stats)) u1 
            (if (< new-score (get current-score current-stats)) u3 u2)))
  )
    (map-set user-score-stats
      { user-id: user-id }
      {
        total-scores-calculated: (+ (get total-scores-calculated current-stats) u1),
        current-score: new-score,
        highest-score: (if (> new-score (get highest-score current-stats)) new-score (get highest-score current-stats)),
        lowest-score: (if (< new-score (get lowest-score current-stats)) new-score (get lowest-score current-stats)),
        last-calculation: block-height,
        score-trend: trend,
        lender-requests: (get lender-requests current-stats)
      }
    )
  )
)

;; Public Functions

;; Calculate credit score for a user
(define-public (calculate-credit-score 
  (user-id uint)
  (payment-history-data uint) ;; 0-100 payment performance
  (utilization-data uint) ;; 0-100 utilization percentage
  (credit-length-months uint) ;; Months of credit history
  (account-types uint) ;; Number of different account types
  (new-accounts uint) ;; Recent new accounts
  (alternative-data uint) ;; Alternative credit indicators
  (algorithm-id uint)
)
  (let (
    (algorithm (unwrap! (map-get? scoring-algorithms { algorithm-id: algorithm-id }) ERR_ALGORITHM_NOT_FOUND))
    (score-id (var-get next-score-id))
    (data-points (+ (if (> payment-history-data u0) u1 u0)
                   (+ (if (> utilization-data u0) u1 u0)
                     (+ (if (> credit-length-months u0) u1 u0)
                       (+ (if (> account-types u0) u1 u0)
                         (+ (if (> new-accounts u0) u1 u0)
                           (if (> alternative-data u0) u1 u0)))))))
  )
    (asserts! (get is-active algorithm) ERR_ALGORITHM_NOT_FOUND)
    (asserts! (>= data-points MIN_DATA_POINTS) ERR_INSUFFICIENT_DATA)
    
    ;; Pay calculation fee
    (try! (stx-transfer? SCORE_CALCULATION_FEE tx-sender (as-contract tx-sender)))
    
    ;; Calculate individual component scores
    (let (
      (payment-score (calculate-payment-history-score payment-history-data (get payment-history-weight algorithm)))
      (util-score (calculate-utilization-score utilization-data (get credit-utilization-weight algorithm)))
      (length-score (calculate-credit-length-score credit-length-months (get credit-length-weight algorithm)))
      (mix-score (calculate-credit-mix-score account-types (get credit-mix-weight algorithm)))
      (new-credit-score (if (< new-accounts u3) (/ (* u10 (get new-credit-weight algorithm)) u100) u0))
      (alt-score (calculate-alternative-score alternative-data (get alternative-data-weight algorithm)))
      (raw-total (+ payment-score (+ util-score (+ length-score (+ mix-score (+ new-credit-score alt-score))))))
      (final-score (normalize-score raw-total))
      (confidence (calculate-confidence-level data-points u15))
    )
      ;; Store the calculated score
      (map-set credit-scores
        { user-id: user-id, score-id: score-id }
        {
          credit-score: final-score,
          algorithm-used: algorithm-id,
          calculation-timestamp: block-height,
          data-points-used: data-points,
          confidence-level: confidence,
          score-breakdown: {
            payment-history-score: payment-score,
            utilization-score: util-score,
            length-score: length-score,
            mix-score: mix-score,
            new-credit-score: new-credit-score,
            alternative-score: alt-score
          },
          is-current: true
        }
      )
      
      ;; Update metrics and statistics
      (update-algorithm-metrics algorithm-id final-score)
      (update-user-score-stats user-id final-score)
      
      ;; Update counters
      (var-set next-score-id (+ score-id u1))
      (var-set total-scores-calculated (+ (var-get total-scores-calculated) u1))
      
      (ok { score-id: score-id, credit-score: final-score, confidence: confidence })
    )
  )
)

;; Request score access (for lenders)
(define-public (request-score-access (user-id uint) (access-level uint))
  (let (
    (lender-info (unwrap! (map-get? authorized-lenders { lender: tx-sender }) ERR_LENDER_NOT_AUTHORIZED))
    (access-fee (if (> (get fee-rate lender-info) u0) (get fee-rate lender-info) (var-get score-request-fee)))
    (access-id (var-get next-score-id))
  )
    (asserts! (get is-authorized lender-info) ERR_LENDER_NOT_AUTHORIZED)
    (asserts! (<= access-level (get access-level lender-info)) ERR_NOT_AUTHORIZED)
    
    ;; Pay access fee
    (try! (stx-transfer? access-fee tx-sender (as-contract tx-sender)))
    
    ;; Find current score for user
    (match (map-get? user-score-stats { user-id: user-id })
      stats (begin
        ;; Log the access
        (map-set score-access-log
          { access-id: access-id }
          {
            user-id: user-id,
            lender: tx-sender,
            score-accessed: (get current-score stats),
            access-timestamp: block-height,
            permission-level: access-level,
            fee-paid: access-fee
          }
        )
        
        ;; Update lender statistics
        (map-set authorized-lenders
          { lender: tx-sender }
          (merge lender-info { total-requests: (+ (get total-requests lender-info) u1) })
        )
        
        ;; Update user statistics
        (map-set user-score-stats
          { user-id: user-id }
          (merge stats { lender-requests: (+ (get lender-requests stats) u1) })
        )
        
        (var-set next-score-id (+ access-id u1))
        (ok (get current-score stats))
      )
      ERR_USER_NOT_FOUND
    )
  )
)

;; Read-only Functions

;; Get user's current credit score
(define-read-only (get-current-score (user-id uint))
  (match (map-get? user-score-stats { user-id: user-id })
    stats (some (get current-score stats))
    none
  )
)

;; Get detailed score breakdown
(define-read-only (get-score-details (user-id uint) (score-id uint))
  (map-get? credit-scores { user-id: user-id, score-id: score-id })
)

;; Get scoring algorithm details
(define-read-only (get-algorithm (algorithm-id uint))
  (map-get? scoring-algorithms { algorithm-id: algorithm-id })
)

;; Get user score history statistics
(define-read-only (get-user-score-history (user-id uint))
  (map-get? user-score-stats { user-id: user-id })
)

;; Get score access log entry
(define-read-only (get-access-log (access-id uint))
  (map-get? score-access-log { access-id: access-id })
)

;; Get algorithm performance metrics
(define-read-only (get-algorithm-metrics (algorithm-id uint))
  (map-get? algorithm-metrics { algorithm-id: algorithm-id })
)

;; Get platform scoring statistics
(define-read-only (get-scoring-stats)
  {
    total-scores-calculated: (var-get total-scores-calculated),
    next-score-id: (var-get next-score-id),
    default-algorithm: (var-get default-algorithm-id),
    score-request-fee: (var-get score-request-fee),
    min-credit-score: MIN_CREDIT_SCORE,
    max-credit-score: MAX_CREDIT_SCORE
  }
)

;; Administrative Functions

;; Create new scoring algorithm
(define-public (create-algorithm 
  (algorithm-name (string-ascii 64))
  (payment-weight uint)
  (utilization-weight uint)
  (length-weight uint)
  (mix-weight uint)
  (new-credit-weight uint)
  (alternative-weight uint)
)
  (let (
    (algorithm-id (var-get next-algorithm-id))
    (total-weight (+ payment-weight (+ utilization-weight (+ length-weight (+ mix-weight (+ new-credit-weight alternative-weight))))))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq total-weight u100) ERR_INVALID_WEIGHT) ;; Weights must sum to 100
    
    (map-set scoring-algorithms
      { algorithm-id: algorithm-id }
      {
        algorithm-name: algorithm-name,
        creator: tx-sender,
        is-active: true,
        payment-history-weight: payment-weight,
        credit-utilization-weight: utilization-weight,
        credit-length-weight: length-weight,
        credit-mix-weight: mix-weight,
        new-credit-weight: new-credit-weight,
        alternative-data-weight: alternative-weight,
        created-at: block-height,
        usage-count: u0,
        accuracy-rating: u50
      }
    )
    
    ;; Initialize algorithm metrics
    (map-set algorithm-metrics
      { algorithm-id: algorithm-id }
      {
        total-calculations: u0,
        average-score: u0,
        accuracy-votes: u0,
        positive-feedback: u0,
        last-used: u0,
        performance-score: u50
      }
    )
    
    (var-set next-algorithm-id (+ algorithm-id u1))
    (ok algorithm-id)
  )
)

;; Authorize new lender
(define-public (authorize-lender 
  (lender principal)
  (access-level uint)
  (custom-fee-rate uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= access-level u3) ERR_INVALID_SCORE_PARAMETERS)
    
    (map-set authorized-lenders
      { lender: lender }
      {
        is-authorized: true,
        access-level: access-level,
        total-requests: u0,
        fee-rate: custom-fee-rate,
        registration-date: block-height,
        compliance-status: true
      }
    )
    (ok true)
  )
)

;; Set default algorithm
(define-public (set-default-algorithm (algorithm-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (map-get? scoring-algorithms { algorithm-id: algorithm-id })) ERR_ALGORITHM_NOT_FOUND)
    (var-set default-algorithm-id algorithm-id)
    (ok algorithm-id)
  )
)

;; Update score request fee
(define-public (set-score-request-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set score-request-fee new-fee)
    (ok new-fee)
  )
)

