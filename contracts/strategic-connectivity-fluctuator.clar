;; Strategic Connectivity Fluctuator
;; A smart contract for tracking and managing audio connectivity issues during virtual meetings

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-already-exists (err u104))

;; Severity levels
(define-constant severity-low u1)
(define-constant severity-medium u2)
(define-constant severity-high u3)
(define-constant severity-critical u4)

;; Status types
(define-constant status-reported u1)
(define-constant status-investigating u2)
(define-constant status-resolved u3)
(define-constant status-dismissed u4)

;; Data Variables
(define-data-var total-incidents uint u0)
(define-data-var contract-active bool true)

;; Data Maps

;; Main incident storage
(define-map incidents
  { incident-id: uint }
  {
    reporter: principal,
    timestamp: uint,
    severity: uint,
    status: uint,
    description: (string-ascii 256),
    meeting-id: (string-ascii 64),
    duration-seconds: uint,
    resolved-at: (optional uint)
  }
)

;; User incident count tracking
(define-map user-incident-count
  { user: principal }
  { count: uint }
)

;; Incident resolution details
(define-map incident-resolutions
  { incident-id: uint }
  {
    resolved-by: principal,
    resolution-notes: (string-ascii 256),
    resolution-timestamp: uint
  }
)

;; Meeting incident history
(define-map meeting-incidents
  { meeting-id: (string-ascii 64) }
  { incident-count: uint, last-incident: uint }
)

;; User reputation scores
(define-map user-reputation
  { user: principal }
  { score: uint, last-updated: uint }
)

;; Private Functions

(define-private (increment-user-count (user principal))
  (let
    (
      (current-count (default-to u0 (get count (map-get? user-incident-count { user: user }))))
    )
    (map-set user-incident-count
      { user: user }
      { count: (+ current-count u1) }
    )
  )
)

(define-private (update-meeting-history (meeting-id (string-ascii 64)) (incident-id uint))
  (let
    (
      (current-data (map-get? meeting-incidents { meeting-id: meeting-id }))
      (current-count (default-to u0 (get incident-count current-data)))
    )
    (map-set meeting-incidents
      { meeting-id: meeting-id }
      { incident-count: (+ current-count u1), last-incident: incident-id }
    )
  )
)

(define-private (calculate-reputation-impact (severity uint) (status uint))
  (if (is-eq status status-resolved)
    (if (is-eq severity severity-critical)
      u10
      (if (is-eq severity severity-high)
        u5
        u2
      )
    )
    u0
  )
)

(define-private (is-valid-severity (severity uint))
  (or
    (is-eq severity severity-low)
    (or
      (is-eq severity severity-medium)
      (or
        (is-eq severity severity-high)
        (is-eq severity severity-critical)
      )
    )
  )
)

(define-private (is-valid-status (status uint))
  (or
    (is-eq status status-reported)
    (or
      (is-eq status status-investigating)
      (or
        (is-eq status status-resolved)
        (is-eq status status-dismissed)
      )
    )
  )
)

;; Public Functions

;; Report a new connectivity issue
(define-public (report-connectivity-issue
    (severity uint)
    (description (string-ascii 256))
    (meeting-id (string-ascii 64))
    (duration-seconds uint)
  )
  (let
    (
      (incident-id (+ (var-get total-incidents) u1))
      (reporter tx-sender)
      (current-time stacks-block-height)
    )
    (asserts! (var-get contract-active) err-unauthorized)
    (asserts! (is-valid-severity severity) err-invalid-input)
    (asserts! (> duration-seconds u0) err-invalid-input)
    
    (map-set incidents
      { incident-id: incident-id }
      {
        reporter: reporter,
        timestamp: current-time,
        severity: severity,
        status: status-reported,
        description: description,
        meeting-id: meeting-id,
        duration-seconds: duration-seconds,
        resolved-at: none
      }
    )
    
    (increment-user-count reporter)
    (update-meeting-history meeting-id incident-id)
    (var-set total-incidents incident-id)
    
    (ok incident-id)
  )
)

;; Update incident status
(define-public (update-incident-status (incident-id uint) (new-status uint))
  (let
    (
      (incident (unwrap! (map-get? incidents { incident-id: incident-id }) err-not-found))
      (reporter (get reporter incident))
    )
    (asserts! (is-eq tx-sender reporter) err-unauthorized)
    (asserts! (is-valid-status new-status) err-invalid-input)
    
    (map-set incidents
      { incident-id: incident-id }
      (merge incident {
        status: new-status,
        resolved-at: (if (is-eq new-status status-resolved)
          (some stacks-block-height)
          (get resolved-at incident)
        )
      })
    )
    
    (ok true)
  )
)

;; Resolve incident with notes
(define-public (resolve-incident (incident-id uint) (resolution-notes (string-ascii 256)))
  (let
    (
      (incident (unwrap! (map-get? incidents { incident-id: incident-id }) err-not-found))
      (reporter (get reporter incident))
    )
    (asserts! (is-eq tx-sender reporter) err-unauthorized)
    
    (map-set incidents
      { incident-id: incident-id }
      (merge incident {
        status: status-resolved,
        resolved-at: (some stacks-block-height)
      })
    )
    
    (map-set incident-resolutions
      { incident-id: incident-id }
      {
        resolved-by: tx-sender,
        resolution-notes: resolution-notes,
        resolution-timestamp: stacks-block-height
      }
    )
    
    (ok true)
  )
)

;; Update user reputation
(define-public (update-reputation (user principal))
  (let
    (
      (current-rep (map-get? user-reputation { user: user }))
      (current-score (default-to u0 (get score current-rep)))
    )
    (map-set user-reputation
      { user: user }
      { score: (+ current-score u1), last-updated: stacks-block-height }
    )
    (ok true)
  )
)

;; Toggle contract active status (owner only)
(define-public (toggle-contract-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; Read-only Functions

;; Get incident details
(define-read-only (get-incident-details (incident-id uint))
  (map-get? incidents { incident-id: incident-id })
)

;; Get user incident count
(define-read-only (get-user-incident-count (user principal))
  (default-to u0 (get count (map-get? user-incident-count { user: user })))
)

;; Get total incidents
(define-read-only (get-total-incidents)
  (var-get total-incidents)
)

;; Get meeting incident history
(define-read-only (get-meeting-history (meeting-id (string-ascii 64)))
  (map-get? meeting-incidents { meeting-id: meeting-id })
)

;; Get incident resolution details
(define-read-only (get-resolution-details (incident-id uint))
  (map-get? incident-resolutions { incident-id: incident-id })
)

;; Get user reputation
(define-read-only (get-user-reputation (user principal))
  (map-get? user-reputation { user: user })
)

;; Check if contract is active
(define-read-only (is-contract-active)
  (var-get contract-active)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  contract-owner
)

;; Get incident status
(define-read-only (get-incident-status (incident-id uint))
  (match (map-get? incidents { incident-id: incident-id })
    incident (some (get status incident))
    none
  )
)

;; Check if incident is resolved
(define-read-only (is-incident-resolved (incident-id uint))
  (match (map-get? incidents { incident-id: incident-id })
    incident (is-eq (get status incident) status-resolved)
    false
  )
)

;; title: strategic-connectivity-fluctuator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

