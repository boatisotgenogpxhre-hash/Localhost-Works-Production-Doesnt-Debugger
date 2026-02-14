;; title: environment-variable-amnesia-rate
;; version: 1.0.0
;; summary: Track deployment failures caused by missing environment variables
;; description: A smart contract to monitor and measure "amnesia rate" - how often developers forget to set env vars in production

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-INPUT (err u101))
(define-constant ERR-INCIDENT-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-OVERFLOW (err u104))
(define-constant MAX-STRING-LENGTH u256)
(define-constant MAX-INTENSITY u10)

;; Data Variables
(define-data-var total-incidents uint u0)
(define-data-var total-affected-deployments uint u0)
(define-data-var contract-paused bool false)
(define-data-var incident-counter uint u0)

;; Data Maps
;; Store individual incidents with detailed information
(define-map incidents
  { incident-id: uint }
  {
    developer: principal,
    variable-name: (string-ascii 64),
    project-name: (string-ascii 64),
    timestamp: uint,
    severity: uint,
    resolved: bool
  }
)

;; Track statistics per developer
(define-map developer-stats
  { developer: principal }
  {
    total-incidents: uint,
    total-deployments: uint,
    last-incident-time: uint,
    amnesia-rate: uint
  }
)

;; Track statistics per project
(define-map project-stats
  { project-name: (string-ascii 64) }
  {
    total-incidents: uint,
    total-deployments: uint,
    most-forgotten-var: (string-ascii 64),
    last-incident: uint
  }
)

;; Track which variables are most commonly forgotten
(define-map variable-frequency
  { variable-name: (string-ascii 64) }
  { forget-count: uint }
)

;; Track resolution status and notes
(define-map incident-resolutions
  { incident-id: uint }
  {
    resolver: principal,
    resolution-time: uint,
    notes: (string-ascii 256)
  }
)

;; Private Functions

;; Calculate amnesia rate percentage (incident-count / deployments * 100)
(define-private (calculate-amnesia-rate (incident-count uint) (deployments uint))
  (if (is-eq deployments u0)
    u0
    (/ (* incident-count u100) deployments)
  )
)

;; Validate severity level
(define-private (is-valid-severity (severity uint))
  (and (>= severity u1) (<= severity MAX-INTENSITY))
)

;; Validate string length
(define-private (is-valid-string-length (str-len uint))
  (<= str-len MAX-STRING-LENGTH)
)

;; Update variable frequency counter
(define-private (increment-variable-frequency (variable-name (string-ascii 64)))
  (let
    (
      (current-count (default-to { forget-count: u0 } (map-get? variable-frequency { variable-name: variable-name })))
      (new-count (+ (get forget-count current-count) u1))
    )
    (map-set variable-frequency
      { variable-name: variable-name }
      { forget-count: new-count }
    )
    (ok new-count)
  )
)

;; Read-only Functions (Getters)

;; Get total incidents recorded in the system
(define-read-only (get-total-incidents)
  (ok (var-get total-incidents))
)

;; Get total affected deployments
(define-read-only (get-total-affected-deployments)
  (ok (var-get total-affected-deployments))
)

;; Get specific incident details
(define-read-only (get-incident (incident-id uint))
  (ok (map-get? incidents { incident-id: incident-id }))
)

;; Get developer statistics
(define-read-only (get-developer-stats (developer principal))
  (ok (map-get? developer-stats { developer: developer }))
)

;; Get project statistics
(define-read-only (get-project-stats (project-name (string-ascii 64)))
  (ok (map-get? project-stats { project-name: project-name }))
)

;; Get how many times a specific variable was forgotten
(define-read-only (get-variable-forget-count (variable-name (string-ascii 64)))
  (ok (default-to { forget-count: u0 } (map-get? variable-frequency { variable-name: variable-name })))
)

;; Get incident resolution details
(define-read-only (get-incident-resolution (incident-id uint))
  (ok (map-get? incident-resolutions { incident-id: incident-id }))
)

;; Check if contract is paused
(define-read-only (is-contract-paused)
  (ok (var-get contract-paused))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)

;; Public Functions

;; Record a new environment variable incident
(define-public (record-incident 
    (variable-name (string-ascii 64))
    (project-name (string-ascii 64))
    (severity uint)
  )
  (let
    (
      (incident-id (+ (var-get incident-counter) u1))
      (current-time stacks-block-height)
      (developer tx-sender)
      (dev-stats (default-to 
        { total-incidents: u0, total-deployments: u0, last-incident-time: u0, amnesia-rate: u0 }
        (map-get? developer-stats { developer: developer })
      ))
      (proj-stats (default-to
        { total-incidents: u0, total-deployments: u0, most-forgotten-var: "", last-incident: u0 }
        (map-get? project-stats { project-name: project-name })
      ))
      (new-dev-incidents (+ (get total-incidents dev-stats) u1))
      (new-dev-deployments (+ (get total-deployments dev-stats) u1))
      (new-proj-incidents (+ (get total-incidents proj-stats) u1))
      (new-proj-deployments (+ (get total-deployments proj-stats) u1))
    )
    ;; Validation checks
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-severity severity) ERR-INVALID-INPUT)
    (asserts! (> (len variable-name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len project-name) u0) ERR-INVALID-INPUT)
    
    ;; Store incident
    (map-set incidents
      { incident-id: incident-id }
      {
        developer: developer,
        variable-name: variable-name,
        project-name: project-name,
        timestamp: current-time,
        severity: severity,
        resolved: false
      }
    )
    
    ;; Update developer stats
    (map-set developer-stats
      { developer: developer }
      {
        total-incidents: new-dev-incidents,
        total-deployments: new-dev-deployments,
        last-incident-time: current-time,
        amnesia-rate: (calculate-amnesia-rate new-dev-incidents new-dev-deployments)
      }
    )
    
    ;; Update project stats
    (map-set project-stats
      { project-name: project-name }
      {
        total-incidents: new-proj-incidents,
        total-deployments: new-proj-deployments,
        most-forgotten-var: variable-name,
        last-incident: current-time
      }
    )
    
    ;; Update variable frequency
    (unwrap-panic (increment-variable-frequency variable-name))
    
    ;; Update global counters
    (var-set incident-counter incident-id)
    (var-set total-incidents (+ (var-get total-incidents) u1))
    (var-set total-affected-deployments (+ (var-get total-affected-deployments) u1))
    
    (ok incident-id)
  )
)

;; Resolve an incident
(define-public (resolve-incident
    (incident-id uint)
    (resolution-notes (string-ascii 256))
  )
  (let
    (
      (incident (unwrap! (map-get? incidents { incident-id: incident-id }) ERR-INCIDENT-NOT-FOUND))
      (resolver tx-sender)
      (resolution-time stacks-block-height)
    )
    ;; Only developer who reported or contract owner can resolve
    (asserts! 
      (or (is-eq resolver (get developer incident)) (is-eq resolver CONTRACT-OWNER))
      ERR-NOT-AUTHORIZED
    )
    
    ;; Update incident status
    (map-set incidents
      { incident-id: incident-id }
      (merge incident { resolved: true })
    )
    
    ;; Store resolution details
    (map-set incident-resolutions
      { incident-id: incident-id }
      {
        resolver: resolver,
        resolution-time: resolution-time,
        notes: resolution-notes
      }
    )
    
    (ok true)
  )
)

;; Admin function: Toggle contract pause status
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Increment deployment count for a developer (successful deployments)
(define-public (record-successful-deployment (project-name (string-ascii 64)))
  (let
    (
      (developer tx-sender)
      (dev-stats (default-to 
        { total-incidents: u0, total-deployments: u0, last-incident-time: u0, amnesia-rate: u0 }
        (map-get? developer-stats { developer: developer })
      ))
      (proj-stats (default-to
        { total-incidents: u0, total-deployments: u0, most-forgotten-var: "", last-incident: u0 }
        (map-get? project-stats { project-name: project-name })
      ))
      (new-dev-deployments (+ (get total-deployments dev-stats) u1))
      (new-proj-deployments (+ (get total-deployments proj-stats) u1))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Update developer stats
    (map-set developer-stats
      { developer: developer }
      {
        total-incidents: (get total-incidents dev-stats),
        total-deployments: new-dev-deployments,
        last-incident-time: (get last-incident-time dev-stats),
        amnesia-rate: (calculate-amnesia-rate (get total-incidents dev-stats) new-dev-deployments)
      }
    )
    
    ;; Update project stats
    (map-set project-stats
      { project-name: project-name }
      {
        total-incidents: (get total-incidents proj-stats),
        total-deployments: new-proj-deployments,
        most-forgotten-var: (get most-forgotten-var proj-stats),
        last-incident: (get last-incident proj-stats)
      }
    )
    
    (ok new-dev-deployments)
  )
)

