;; title: cors-rage-intensity-monitor
;; version: 1.0.0
;; summary: Measure and track developer frustration from CORS errors
;; description: A smart contract to log CORS-related incidents with intensity ratings and generate analytics on developer rage

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-INTENSITY (err u201))
(define-constant ERR-INVALID-INPUT (err u202))
(define-constant ERR-INCIDENT-NOT-FOUND (err u203))
(define-constant ERR-OVERFLOW (err u204))
(define-constant MIN-INTENSITY u1)
(define-constant MAX-INTENSITY u10)
(define-constant MAX-URL-LENGTH u256)
(define-constant RAGE-THRESHOLD u7) ;; Intensity >= 7 is considered high rage

;; Data Variables
(define-data-var total-cors-incidents uint u0)
(define-data-var cumulative-rage-score uint u0)
(define-data-var highest-rage-recorded uint u0)
(define-data-var incident-counter uint u0)
(define-data-var contract-active bool true)
(define-data-var total-high-rage-incidents uint u0)

;; Data Maps

;; Store individual CORS incidents with full details
(define-map cors-incidents
  { incident-id: uint }
  {
    reporter: principal,
    endpoint-url: (string-ascii 256),
    rage-intensity: uint,
    error-message: (string-ascii 256),
    timestamp: uint,
    resolved: bool
  }
)

;; Track rage statistics per developer
(define-map developer-rage-stats
  { developer: principal }
  {
    total-incidents: uint,
    cumulative-rage: uint,
    average-rage: uint,
    peak-rage: uint,
    last-incident-time: uint
  }
)

;; Track CORS issues per endpoint
(define-map endpoint-stats
  { endpoint-url: (string-ascii 256) }
  {
    incident-count: uint,
    total-rage-score: uint,
    average-rage: uint,
    last-incident: uint,
    most-common-error: (string-ascii 256)
  }
)

;; Track error message frequency
(define-map error-frequency
  { error-message: (string-ascii 256) }
  { occurrence-count: uint }
)

;; Track rage intensity distribution
(define-map rage-distribution
  { intensity-level: uint }
  { count: uint }
)

;; Track incident mitigation actions
(define-map incident-mitigations
  { incident-id: uint }
  {
    mitigator: principal,
    mitigation-time: uint,
    action-taken: (string-ascii 256),
    effectiveness: uint
  }
)

;; Private Functions

;; Validate rage intensity is within acceptable range
(define-private (is-valid-intensity (intensity uint))
  (and (>= intensity MIN-INTENSITY) (<= intensity MAX-INTENSITY))
)

;; Check if rage is considered high
(define-private (is-high-rage (intensity uint))
  (>= intensity RAGE-THRESHOLD)
)

;; Calculate average from total and count
(define-private (calculate-average (total uint) (count uint))
  (if (is-eq count u0)
    u0
    (/ total count)
  )
)

;; Update the rage distribution map
(define-private (update-rage-distribution (intensity uint))
  (let
    (
      (current-dist (default-to { count: u0 } (map-get? rage-distribution { intensity-level: intensity })))
      (new-count (+ (get count current-dist) u1))
    )
    (map-set rage-distribution
      { intensity-level: intensity }
      { count: new-count }
    )
    (ok new-count)
  )
)

;; Update error message frequency tracker
(define-private (update-error-frequency (error-message (string-ascii 256)))
  (let
    (
      (current-freq (default-to { occurrence-count: u0 } (map-get? error-frequency { error-message: error-message })))
      (new-count (+ (get occurrence-count current-freq) u1))
    )
    (map-set error-frequency
      { error-message: error-message }
      { occurrence-count: new-count }
    )
    (ok new-count)
  )
)

;; Get the maximum of two values
(define-private (max-uint (a uint) (b uint))
  (if (> a b) a b)
)

;; Read-only Functions

;; Get total CORS incidents recorded
(define-read-only (get-total-incidents)
  (ok (var-get total-cors-incidents))
)

;; Get cumulative rage score across all incidents
(define-read-only (get-cumulative-rage-score)
  (ok (var-get cumulative-rage-score))
)

;; Get average rage intensity across all incidents
(define-read-only (get-average-rage-intensity)
  (let
    (
      (total-incidents (var-get total-cors-incidents))
      (total-rage (var-get cumulative-rage-score))
    )
    (ok (calculate-average total-rage total-incidents))
  )
)

;; Get highest rage intensity ever recorded
(define-read-only (get-highest-rage-recorded)
  (ok (var-get highest-rage-recorded))
)

;; Get total high-rage incidents (intensity >= 7)
(define-read-only (get-high-rage-incident-count)
  (ok (var-get total-high-rage-incidents))
)

;; Get specific incident details
(define-read-only (get-incident (incident-id uint))
  (ok (map-get? cors-incidents { incident-id: incident-id }))
)

;; Get developer rage statistics
(define-read-only (get-developer-rage-stats (developer principal))
  (ok (map-get? developer-rage-stats { developer: developer }))
)

;; Get endpoint statistics
(define-read-only (get-endpoint-stats (endpoint-url (string-ascii 256)))
  (ok (map-get? endpoint-stats { endpoint-url: endpoint-url }))
)

;; Get error message frequency
(define-read-only (get-error-frequency (error-message (string-ascii 256)))
  (ok (default-to { occurrence-count: u0 } (map-get? error-frequency { error-message: error-message })))
)

;; Get rage distribution for a specific intensity level
(define-read-only (get-rage-distribution (intensity-level uint))
  (ok (default-to { count: u0 } (map-get? rage-distribution { intensity-level: intensity-level })))
)

;; Get mitigation details for an incident
(define-read-only (get-incident-mitigation (incident-id uint))
  (ok (map-get? incident-mitigations { incident-id: incident-id }))
)

;; Check if contract is active
(define-read-only (is-contract-active)
  (ok (var-get contract-active))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)

;; Public Functions

;; Log a new CORS incident with rage intensity
(define-public (log-cors-incident
    (endpoint-url (string-ascii 256))
    (rage-intensity uint)
    (error-message (string-ascii 256))
  )
  (let
    (
      (incident-id (+ (var-get incident-counter) u1))
      (current-time stacks-block-height)
      (reporter tx-sender)
      (dev-stats (default-to
        { total-incidents: u0, cumulative-rage: u0, average-rage: u0, peak-rage: u0, last-incident-time: u0 }
        (map-get? developer-rage-stats { developer: reporter })
      ))
      (endpoint-data (default-to
        { incident-count: u0, total-rage-score: u0, average-rage: u0, last-incident: u0, most-common-error: "" }
        (map-get? endpoint-stats { endpoint-url: endpoint-url })
      ))
      (new-dev-incidents (+ (get total-incidents dev-stats) u1))
      (new-dev-cumulative (+ (get cumulative-rage dev-stats) rage-intensity))
      (new-endpoint-count (+ (get incident-count endpoint-data) u1))
      (new-endpoint-rage (+ (get total-rage-score endpoint-data) rage-intensity))
    )
    ;; Validation
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-intensity rage-intensity) ERR-INVALID-INTENSITY)
    (asserts! (> (len endpoint-url) u0) ERR-INVALID-INPUT)
    (asserts! (> (len error-message) u0) ERR-INVALID-INPUT)
    
    ;; Store incident
    (map-set cors-incidents
      { incident-id: incident-id }
      {
        reporter: reporter,
        endpoint-url: endpoint-url,
        rage-intensity: rage-intensity,
        error-message: error-message,
        timestamp: current-time,
        resolved: false
      }
    )
    
    ;; Update developer stats
    (map-set developer-rage-stats
      { developer: reporter }
      {
        total-incidents: new-dev-incidents,
        cumulative-rage: new-dev-cumulative,
        average-rage: (calculate-average new-dev-cumulative new-dev-incidents),
        peak-rage: (max-uint rage-intensity (get peak-rage dev-stats)),
        last-incident-time: current-time
      }
    )
    
    ;; Update endpoint stats
    (map-set endpoint-stats
      { endpoint-url: endpoint-url }
      {
        incident-count: new-endpoint-count,
        total-rage-score: new-endpoint-rage,
        average-rage: (calculate-average new-endpoint-rage new-endpoint-count),
        last-incident: current-time,
        most-common-error: error-message
      }
    )
    
    ;; Update global statistics
    (var-set incident-counter incident-id)
    (var-set total-cors-incidents (+ (var-get total-cors-incidents) u1))
    (var-set cumulative-rage-score (+ (var-get cumulative-rage-score) rage-intensity))
    (var-set highest-rage-recorded (max-uint rage-intensity (var-get highest-rage-recorded)))
    
    ;; Update high rage counter if applicable
    (if (is-high-rage rage-intensity)
      (var-set total-high-rage-incidents (+ (var-get total-high-rage-incidents) u1))
      true
    )
    
    ;; Update distribution and frequency trackers
    (unwrap-panic (update-rage-distribution rage-intensity))
    (unwrap-panic (update-error-frequency error-message))
    
    (ok incident-id)
  )
)

;; Mark an incident as resolved
(define-public (resolve-cors-incident (incident-id uint))
  (let
    (
      (incident (unwrap! (map-get? cors-incidents { incident-id: incident-id }) ERR-INCIDENT-NOT-FOUND))
      (resolver tx-sender)
    )
    ;; Only reporter or contract owner can resolve
    (asserts!
      (or (is-eq resolver (get reporter incident)) (is-eq resolver CONTRACT-OWNER))
      ERR-NOT-AUTHORIZED
    )
    
    ;; Update incident status
    (map-set cors-incidents
      { incident-id: incident-id }
      (merge incident { resolved: true })
    )
    
    (ok true)
  )
)

;; Record mitigation actions taken for an incident
(define-public (record-mitigation
    (incident-id uint)
    (action-taken (string-ascii 256))
    (effectiveness uint)
  )
  (let
    (
      (incident (unwrap! (map-get? cors-incidents { incident-id: incident-id }) ERR-INCIDENT-NOT-FOUND))
      (mitigator tx-sender)
      (mitigation-time stacks-block-height)
    )
    ;; Validate effectiveness rating (1-10)
    (asserts! (is-valid-intensity effectiveness) ERR-INVALID-INTENSITY)
    (asserts! (> (len action-taken) u0) ERR-INVALID-INPUT)
    
    ;; Store mitigation details
    (map-set incident-mitigations
      { incident-id: incident-id }
      {
        mitigator: mitigator,
        mitigation-time: mitigation-time,
        action-taken: action-taken,
        effectiveness: effectiveness
      }
    )
    
    (ok true)
  )
)

;; Admin function: Toggle contract active status
(define-public (toggle-contract-status)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; Admin function: Reset statistics (emergency use only)
(define-public (reset-global-stats)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set total-cors-incidents u0)
    (var-set cumulative-rage-score u0)
    (var-set highest-rage-recorded u0)
    (var-set total-high-rage-incidents u0)
    (ok true)
  )
)

