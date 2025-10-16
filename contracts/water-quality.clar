;; Water Quality Monitoring Contract
;; Tracks and manages water quality data for river monitoring systems

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-DATA (err u103))
(define-constant ERR-INVALID-RANGE (err u104))
(define-constant ERR-QUALITY-CRITICAL (err u105))
(define-constant ERR-SENSOR-OFFLINE (err u106))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u107))
(define-constant ERR-INVALID-TIMESTAMP (err u108))

;; Water quality thresholds (scaled by 100)
(define-constant MIN-PH u600)        ;; pH 6.0
(define-constant MAX-PH u850)        ;; pH 8.5
(define-constant MIN-OXYGEN u500)    ;; 5.0 mg/L dissolved oxygen
(define-constant MAX-TEMPERATURE u2500) ;; 25.0C maximum temperature
(define-constant MAX-TURBIDITY u500)    ;; 5.0 NTU maximum turbidity
(define-constant CRITICAL-SCORE u3000)  ;; 30.00 critical quality score

;; Data Variables
(define-data-var next-measurement-id uint u1)
(define-data-var next-alert-id uint u1)
(define-data-var total-measurements uint u0)
(define-data-var active-alerts uint u0)
(define-data-var system-status bool true)

;; Data Maps
(define-map WaterQualityMeasurements
  { measurement-id: uint }
  {
    station-id: uint,
    recorded-by: principal,
    timestamp: uint,
    location: (string-ascii 100),
    ph-level: uint,           ;; Scaled by 100 (e.g., 750 = pH 7.5)
    dissolved-oxygen: uint,   ;; mg/L scaled by 100
    temperature: uint,        ;; Celsius scaled by 100
    turbidity: uint,          ;; NTU scaled by 100
    conductivity: uint,       ;; uS/cm
    nitrate-level: uint,      ;; mg/L scaled by 100
    phosphate-level: uint,    ;; mg/L scaled by 100
    quality-score: uint,      ;; Overall score scaled by 100
    is-valid: bool,
    verified: bool
  }
)

(define-map QualityAlerts
  { alert-id: uint }
  {
    measurement-id: uint,
    station-id: uint,
    alert-type: (string-ascii 30),
    severity-level: uint,     ;; 1-5 scale
    parameter: (string-ascii 20),
    value: uint,
    threshold: uint,
    message: (string-ascii 200),
    created-at: uint,
    resolved: bool,
    resolved-at: (optional uint)
  }
)

(define-map StationOperators
  { operator: principal }
  {
    name: (string-ascii 50),
    authorized-stations: (list 10 uint),
    measurements-count: uint,
    last-activity: uint,
    is-active: bool,
    reputation-score: uint
  }
)

(define-map QualityTrends
  { station-id: uint, parameter: (string-ascii 20) }
  {
    current-value: uint,
    previous-value: uint,
    trend-direction: (string-ascii 10), ;; "up", "down", "stable"
    change-rate: uint,
    last-updated: uint,
    sample-count: uint
  }
)

(define-map DailyAverages
  { station-id: uint, date: uint }
  {
    avg-ph: uint,
    avg-oxygen: uint,
    avg-temperature: uint,
    avg-turbidity: uint,
    avg-quality-score: uint,
    measurement-count: uint,
    max-quality-score: uint,
    min-quality-score: uint
  }
)

;; Read-only Functions
(define-read-only (get-measurement (measurement-id uint))
  (map-get? WaterQualityMeasurements { measurement-id: measurement-id })
)

(define-read-only (get-alert (alert-id uint))
  (map-get? QualityAlerts { alert-id: alert-id })
)

(define-read-only (get-operator-info (operator principal))
  (map-get? StationOperators { operator: operator })
)

(define-read-only (get-quality-trend (station-id uint) (parameter (string-ascii 20)))
  (map-get? QualityTrends { station-id: station-id, parameter: parameter })
)

(define-read-only (get-daily-average (station-id uint) (date uint))
  (map-get? DailyAverages { station-id: station-id, date: date })
)

(define-read-only (get-system-stats)
  {
    next-measurement-id: (var-get next-measurement-id),
    next-alert-id: (var-get next-alert-id),
    total-measurements: (var-get total-measurements),
    active-alerts: (var-get active-alerts),
    system-status: (var-get system-status)
  }
)

(define-read-only (calculate-quality-score (ph uint) (oxygen uint) (temperature uint) (turbidity uint))
  (let 
    (
      (ph-score (if (and (>= ph MIN-PH) (<= ph MAX-PH)) u2500 u0))
      (oxygen-score (if (>= oxygen MIN-OXYGEN) u2500 u0))
      (temp-score (if (<= temperature MAX-TEMPERATURE) u2500 u0))
      (turb-score (if (<= turbidity MAX-TURBIDITY) u2500 u0))
    )
    (/ (+ ph-score oxygen-score temp-score turb-score) u4)
  )
)

(define-read-only (is-quality-critical (quality-score uint))
  (<= quality-score CRITICAL-SCORE)
)

(define-read-only (get-parameter-status (parameter (string-ascii 20)) (value uint))
  (if (is-eq parameter "ph")
    (if (and (>= value MIN-PH) (<= value MAX-PH)) "normal" "warning")
    (if (is-eq parameter "oxygen")
      (if (>= value MIN-OXYGEN) "normal" "critical")
      (if (is-eq parameter "temperature")
        (if (<= value MAX-TEMPERATURE) "normal" "warning")
        (if (is-eq parameter "turbidity")
          (if (<= value MAX-TURBIDITY) "normal" "warning")
          "unknown"
        )
      )
    )
  )
)

;; Private Functions
(define-private (is-authorized-for-station (station-id uint) (authorized-stations (list 10 uint)))
  (is-some (index-of authorized-stations station-id))
)

(define-private (update-quality-trend (station-id uint) (parameter (string-ascii 20)) (new-value uint))
  (let 
    (
      (existing-trend (map-get? QualityTrends { station-id: station-id, parameter: parameter }))
      (current-time stacks-block-height)
    )
    (match existing-trend
      trend (let 
        (
          (previous-val (get current-value trend))
          (direction (if (> new-value previous-val) "up" (if (< new-value previous-val) "down" "stable")))
          (change (if (> new-value previous-val) (- new-value previous-val) (- previous-val new-value)))
        )
        (map-set QualityTrends
          { station-id: station-id, parameter: parameter }
          {
            current-value: new-value,
            previous-value: previous-val,
            trend-direction: direction,
            change-rate: change,
            last-updated: current-time,
            sample-count: (+ (get sample-count trend) u1)
          }
        )
      )
      (map-set QualityTrends
        { station-id: station-id, parameter: parameter }
        {
          current-value: new-value,
          previous-value: new-value,
          trend-direction: "stable",
          change-rate: u0,
          last-updated: current-time,
          sample-count: u1
        }
      )
    )
    (ok true)
  )
)

(define-private (create-alert (measurement-id uint) (station-id uint) (alert-type (string-ascii 30)) (severity uint) (parameter (string-ascii 20)) (value uint) (threshold uint) (message (string-ascii 200)))
  (let ((alert-id (var-get next-alert-id)))
    (map-set QualityAlerts
      { alert-id: alert-id }
      {
        measurement-id: measurement-id,
        station-id: station-id,
        alert-type: alert-type,
        severity-level: severity,
        parameter: parameter,
        value: value,
        threshold: threshold,
        message: message,
        created-at: stacks-block-height,
        resolved: false,
        resolved-at: none
      }
    )
    (var-set next-alert-id (+ alert-id u1))
    (var-set active-alerts (+ (var-get active-alerts) u1))
    (ok alert-id)
  )
)

;; Public Functions
(define-public (register-operator (name (string-ascii 50)) (authorized-stations (list 10 uint)))
  (let ((existing-operator (map-get? StationOperators { operator: tx-sender })))
    (asserts! (is-none existing-operator) ERR-ALREADY-EXISTS)
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    
    (map-set StationOperators
      { operator: tx-sender }
      {
        name: name,
        authorized-stations: authorized-stations,
        measurements-count: u0,
        last-activity: stacks-block-height,
        is-active: true,
        reputation-score: u100
      }
    )
    
    (ok true)
  )
)

(define-public (record-water-quality 
  (station-id uint)
  (location (string-ascii 100))
  (ph-level uint)
  (dissolved-oxygen uint)
  (temperature uint)
  (turbidity uint)
  (conductivity uint)
  (nitrate-level uint)
  (phosphate-level uint)
  )
  (let 
    (
      (measurement-id (var-get next-measurement-id))
      (operator-info (unwrap! (map-get? StationOperators { operator: tx-sender }) ERR-UNAUTHORIZED))
      (quality-score (calculate-quality-score ph-level dissolved-oxygen temperature turbidity))
    )
    
    ;; Validate operator authorization
    (asserts! (get is-active operator-info) ERR-UNAUTHORIZED)
    (asserts! (is-authorized-for-station station-id (get authorized-stations operator-info)) ERR-INSUFFICIENT-PERMISSIONS)
    
    ;; Validate measurement data
    (asserts! (and (> ph-level u0) (<= ph-level u1400)) ERR-INVALID-RANGE)
    (asserts! (and (>= dissolved-oxygen u0) (<= dissolved-oxygen u2000)) ERR-INVALID-RANGE)
    (asserts! (and (>= temperature u0) (<= temperature u5000)) ERR-INVALID-RANGE)
    (asserts! (and (>= turbidity u0) (<= turbidity u10000)) ERR-INVALID-RANGE)
    
    ;; Record the measurement
    (map-set WaterQualityMeasurements
      { measurement-id: measurement-id }
      {
        station-id: station-id,
        recorded-by: tx-sender,
        timestamp: stacks-block-height,
        location: location,
        ph-level: ph-level,
        dissolved-oxygen: dissolved-oxygen,
        temperature: temperature,
        turbidity: turbidity,
        conductivity: conductivity,
        nitrate-level: nitrate-level,
        phosphate-level: phosphate-level,
        quality-score: quality-score,
        is-valid: true,
        verified: false
      }
    )
    
    ;; Update trends
    (unwrap-panic (update-quality-trend station-id "ph" ph-level))
    (unwrap-panic (update-quality-trend station-id "oxygen" dissolved-oxygen))
    (unwrap-panic (update-quality-trend station-id "temperature" temperature))
    (unwrap-panic (update-quality-trend station-id "turbidity" turbidity))
    
    ;; Check for critical conditions and create alerts
    (if (is-quality-critical quality-score)
      (begin
        (unwrap-panic (create-alert measurement-id station-id "quality-critical" u5 "overall" quality-score CRITICAL-SCORE "Critical water quality detected!"))
        true
      )
      true
    )
    
    (if (or (< ph-level MIN-PH) (> ph-level MAX-PH))
      (begin
        (unwrap-panic (create-alert measurement-id station-id "ph-warning" u3 "ph" ph-level (if (< ph-level MIN-PH) MIN-PH MAX-PH) "pH level outside safe range"))
        true
      )
      true
    )
    
    (if (< dissolved-oxygen MIN-OXYGEN)
      (begin
        (unwrap-panic (create-alert measurement-id station-id "oxygen-critical" u5 "oxygen" dissolved-oxygen MIN-OXYGEN "Critically low dissolved oxygen!"))
        true
      )
      true
    )
    
    ;; Update operator statistics
    (map-set StationOperators
      { operator: tx-sender }
      (merge operator-info {
        measurements-count: (+ (get measurements-count operator-info) u1),
        last-activity: stacks-block-height
      })
    )
    
    ;; Update system statistics
    (var-set next-measurement-id (+ measurement-id u1))
    (var-set total-measurements (+ (var-get total-measurements) u1))
    
    (ok measurement-id)
  )
)

(define-public (resolve-alert (alert-id uint))
  (let ((alert (unwrap! (map-get? QualityAlerts { alert-id: alert-id }) ERR-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (not (get resolved alert)) ERR-INVALID-DATA)
    
    (map-set QualityAlerts
      { alert-id: alert-id }
      (merge alert {
        resolved: true,
        resolved-at: (some stacks-block-height)
      })
    )
    
    (var-set active-alerts (- (var-get active-alerts) u1))
    (ok true)
  )
)

(define-public (verify-measurement (measurement-id uint))
  (let ((measurement (unwrap! (map-get? WaterQualityMeasurements { measurement-id: measurement-id }) ERR-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (get is-valid measurement) ERR-INVALID-DATA)
    
    (map-set WaterQualityMeasurements
      { measurement-id: measurement-id }
      (merge measurement { verified: true })
    )
    
    (ok true)
  )
)

(define-public (update-system-status (new-status bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set system-status new-status)
    (ok true)
  )
)

