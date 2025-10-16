;; River Monitoring Stations Contract
;; Manages monitoring station network and sensor infrastructure

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-INVALID-DATA (err u203))
(define-constant ERR-STATION-INACTIVE (err u204))
(define-constant ERR-INVALID-COORDINATES (err u205))
(define-constant ERR-SENSOR-MALFUNCTION (err u206))
(define-constant ERR-MAINTENANCE-REQUIRED (err u207))
(define-constant ERR-INSUFFICIENT-FUNDS (err u208))
(define-constant ERR-INVALID-LOCATION (err u209))

;; Station status constants
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-INACTIVE "inactive")
(define-constant STATUS-MAINTENANCE "maintenance")
(define-constant STATUS-OFFLINE "offline")

;; Sensor types
(define-constant SENSOR-PH "ph-sensor")
(define-constant SENSOR-OXYGEN "oxygen-sensor")
(define-constant SENSOR-TEMPERATURE "temp-sensor")
(define-constant SENSOR-TURBIDITY "turbidity-sensor")
(define-constant SENSOR-CONDUCTIVITY "conductivity-sensor")

;; Data Variables
(define-data-var next-station-id uint u1)
(define-data-var next-sensor-id uint u1)
(define-data-var total-stations uint u0)
(define-data-var active-stations uint u0)
(define-data-var maintenance-fund uint u0)

;; Data Maps
(define-map MonitoringStations
  { station-id: uint }
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    latitude: int,           ;; Scaled by 1000000 for precision
    longitude: int,          ;; Scaled by 1000000 for precision
    river-name: (string-ascii 80),
    watershed: (string-ascii 80),
    owner: principal,
    operator: (optional principal),
    status: (string-ascii 20),
    installation-date: uint,
    last-maintenance: uint,
    next-maintenance: uint,
    sensor-count: uint,
    data-points-collected: uint,
    is-certified: bool,
    station-type: (string-ascii 30)
  }
)

(define-map Sensors
  { sensor-id: uint }
  {
    station-id: uint,
    sensor-type: (string-ascii 30),
    model: (string-ascii 50),
    manufacturer: (string-ascii 50),
    serial-number: (string-ascii 30),
    installation-date: uint,
    last-calibration: uint,
    next-calibration: uint,
    status: (string-ascii 20),
    accuracy-rating: uint,    ;; Percentage scaled by 100
    measurement-range-min: uint,
    measurement-range-max: uint,
    is-functional: bool
  }
)

(define-map StationOperators
  { operator: principal }
  {
    name: (string-ascii 50),
    organization: (string-ascii 100),
    certification-level: uint,
    stations-managed: (list 20 uint),
    total-stations: uint,
    years-experience: uint,
    is-certified: bool,
    last-training: uint
  }
)

(define-map MaintenanceRecords
  { record-id: uint }
  {
    station-id: uint,
    performed-by: principal,
    maintenance-type: (string-ascii 40),
    date-performed: uint,
    description: (string-ascii 300),
    cost: uint,
    next-scheduled: uint,
    parts-replaced: (list 10 (string-ascii 50)),
    duration-hours: uint
  }
)

(define-map LocationRegistry
  { location-hash: (buff 32) }
  {
    station-id: uint,
    coordinates: (tuple (lat int) (lon int)),
    elevation: uint,          ;; Meters above sea level
    water-depth: uint,        ;; Average depth in centimeters
    flow-rate: uint,          ;; Average flow in L/s
    accessibility: (string-ascii 20),
    environmental-factors: (list 5 (string-ascii 30))
  }
)

(define-map StationNetwork
  { network-id: uint }
  {
    network-name: (string-ascii 80),
    coordinator: principal,
    stations: (list 50 uint),
    region: (string-ascii 50),
    established-date: uint,
    total-coverage-area: uint, ;; Square kilometers
    is-active: bool
  }
)

;; Read-only Functions
(define-read-only (get-station (station-id uint))
  (map-get? MonitoringStations { station-id: station-id })
)

(define-read-only (get-sensor (sensor-id uint))
  (map-get? Sensors { sensor-id: sensor-id })
)

(define-read-only (get-operator-info (operator principal))
  (map-get? StationOperators { operator: operator })
)

(define-read-only (get-maintenance-record (record-id uint))
  (map-get? MaintenanceRecords { record-id: record-id })
)

(define-read-only (get-location-info (location-hash (buff 32)))
  (map-get? LocationRegistry { location-hash: location-hash })
)

(define-read-only (get-network-info (network-id uint))
  (map-get? StationNetwork { network-id: network-id })
)

(define-read-only (get-system-stats)
  {
    next-station-id: (var-get next-station-id),
    next-sensor-id: (var-get next-sensor-id),
    total-stations: (var-get total-stations),
    active-stations: (var-get active-stations),
    maintenance-fund: (var-get maintenance-fund)
  }
)

(define-read-only (calculate-distance (lat1 int) (lon1 int) (lat2 int) (lon2 int))
  ;; Simplified distance calculation (Euclidean approximation)
  (let 
    (
      (lat-diff (if (> lat1 lat2) (- lat1 lat2) (- lat2 lat1)))
      (lon-diff (if (> lon1 lon2) (- lon1 lon2) (- lon2 lon1)))
    )
    (+ (* lat-diff lat-diff) (* lon-diff lon-diff))
  )
)

(define-read-only (is-station-due-maintenance (station-id uint))
  (match (map-get? MonitoringStations { station-id: station-id })
    station (>= stacks-block-height (get next-maintenance station))
    false
  )
)

(define-read-only (get-stations-by-status (status (string-ascii 20)))
  ;; This would require iteration in a real implementation
  ;; For now, return system stats for demonstration
  (get-system-stats)
)

;; Private Functions
(define-private (validate-coordinates (latitude int) (longitude int))
  (and
    (and (>= latitude -90000000) (<= latitude 90000000))   ;; -90 to 90 degrees
    (and (>= longitude -180000000) (<= longitude 180000000)) ;; -180 to 180 degrees
  )
)

(define-private (generate-location-hash (latitude int) (longitude int))
  (keccak256 (unwrap-panic (to-consensus-buff? (tuple (lat latitude) (lon longitude)))))
)

(define-private (update-station-status (station-id uint) (new-status (string-ascii 20)))
  (let ((station (unwrap! (map-get? MonitoringStations { station-id: station-id }) (err false))))
    (map-set MonitoringStations
      { station-id: station-id }
      (merge station { status: new-status })
    )
    (ok true)
  )
)

(define-private (schedule-maintenance (station-id uint) (maintenance-type (string-ascii 40)) (days-from-now uint))
  (let ((station (unwrap! (map-get? MonitoringStations { station-id: station-id }) (err false))))
    (map-set MonitoringStations
      { station-id: station-id }
      (merge station {
        next-maintenance: (+ stacks-block-height (* days-from-now u144)) ;; Approximately 144 blocks per day
      })
    )
    (ok true)
  )
)

;; Public Functions
(define-public (register-monitoring-station
  (name (string-ascii 100))
  (location (string-ascii 100))
  (latitude int)
  (longitude int)
  (river-name (string-ascii 80))
  (watershed (string-ascii 80))
  (station-type (string-ascii 30))
  )
  (let 
    (
      (station-id (var-get next-station-id))
      (location-hash (generate-location-hash latitude longitude))
    )
    ;; Validate input data
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    (asserts! (> (len location) u0) ERR-INVALID-DATA)
    (asserts! (validate-coordinates latitude longitude) ERR-INVALID-COORDINATES)
    (asserts! (is-none (map-get? LocationRegistry { location-hash: location-hash })) ERR-ALREADY-EXISTS)
    
    ;; Register the station
    (map-set MonitoringStations
      { station-id: station-id }
      {
        name: name,
        location: location,
        latitude: latitude,
        longitude: longitude,
        river-name: river-name,
        watershed: watershed,
        owner: tx-sender,
        operator: none,
        status: STATUS-INACTIVE,
        installation-date: stacks-block-height,
        last-maintenance: stacks-block-height,
        next-maintenance: (+ stacks-block-height u4320), ;; ~30 days
        sensor-count: u0,
        data-points-collected: u0,
        is-certified: false,
        station-type: station-type
      }
    )
    
    ;; Register location
    (map-set LocationRegistry
      { location-hash: location-hash }
      {
        station-id: station-id,
        coordinates: (tuple (lat latitude) (lon longitude)),
        elevation: u0,
        water-depth: u0,
        flow-rate: u0,
        accessibility: "unknown",
        environmental-factors: (list)
      }
    )
    
    ;; Update system counters
    (var-set next-station-id (+ station-id u1))
    (var-set total-stations (+ (var-get total-stations) u1))
    
    (ok station-id)
  )
)

(define-public (install-sensor
  (station-id uint)
  (sensor-type (string-ascii 30))
  (model (string-ascii 50))
  (manufacturer (string-ascii 50))
  (serial-number (string-ascii 30))
  (accuracy-rating uint)
  (range-min uint)
  (range-max uint)
  )
  (let 
    (
      (sensor-id (var-get next-sensor-id))
      (station (unwrap! (map-get? MonitoringStations { station-id: station-id }) ERR-NOT-FOUND))
    )
    ;; Validate station ownership or operator permission
    (asserts! (or 
      (is-eq tx-sender (get owner station))
      (is-eq (some tx-sender) (get operator station))
    ) ERR-UNAUTHORIZED)
    
    ;; Validate sensor data
    (asserts! (> (len sensor-type) u0) ERR-INVALID-DATA)
    (asserts! (> (len model) u0) ERR-INVALID-DATA)
    (asserts! (> range-min u0) ERR-INVALID-DATA)
    (asserts! (> range-max range-min) ERR-INVALID-DATA)
    (asserts! (and (> accuracy-rating u0) (<= accuracy-rating u10000)) ERR-INVALID-DATA)
    
    ;; Install sensor
    (map-set Sensors
      { sensor-id: sensor-id }
      {
        station-id: station-id,
        sensor-type: sensor-type,
        model: model,
        manufacturer: manufacturer,
        serial-number: serial-number,
        installation-date: stacks-block-height,
        last-calibration: stacks-block-height,
        next-calibration: (+ stacks-block-height u2160), ;; ~15 days
        status: STATUS-ACTIVE,
        accuracy-rating: accuracy-rating,
        measurement-range-min: range-min,
        measurement-range-max: range-max,
        is-functional: true
      }
    )
    
    ;; Update station sensor count
    (map-set MonitoringStations
      { station-id: station-id }
      (merge station {
        sensor-count: (+ (get sensor-count station) u1)
      })
    )
    
    ;; Update system counter
    (var-set next-sensor-id (+ sensor-id u1))
    
    (ok sensor-id)
  )
)

(define-public (assign-station-operator (station-id uint) (operator-address principal))
  (let ((station (unwrap! (map-get? MonitoringStations { station-id: station-id }) ERR-NOT-FOUND)))
    ;; Only station owner can assign operators
    (asserts! (is-eq tx-sender (get owner station)) ERR-UNAUTHORIZED)
    
    ;; Operator must be registered
    (asserts! (is-some (map-get? StationOperators { operator: operator-address })) ERR-NOT-FOUND)
    
    ;; Assign operator
    (map-set MonitoringStations
      { station-id: station-id }
      (merge station { operator: (some operator-address) })
    )
    
    (ok true)
  )
)

(define-public (register-operator
  (name (string-ascii 50))
  (organization (string-ascii 100))
  (certification-level uint)
  (years-experience uint)
  )
  (let ((existing-operator (map-get? StationOperators { operator: tx-sender })))
    (asserts! (is-none existing-operator) ERR-ALREADY-EXISTS)
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    (asserts! (> (len organization) u0) ERR-INVALID-DATA)
    (asserts! (<= certification-level u5) ERR-INVALID-DATA)
    
    (map-set StationOperators
      { operator: tx-sender }
      {
        name: name,
        organization: organization,
        certification-level: certification-level,
        stations-managed: (list),
        total-stations: u0,
        years-experience: years-experience,
        is-certified: (>= certification-level u3),
        last-training: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (activate-station (station-id uint))
  (let ((station (unwrap! (map-get? MonitoringStations { station-id: station-id }) ERR-NOT-FOUND)))
    ;; Only owner or assigned operator can activate
    (asserts! (or 
      (is-eq tx-sender (get owner station))
      (is-eq (some tx-sender) (get operator station))
    ) ERR-UNAUTHORIZED)
    
    ;; Station must have at least one sensor
    (asserts! (> (get sensor-count station) u0) ERR-INVALID-DATA)
    
    ;; Update station status
    (map-set MonitoringStations
      { station-id: station-id }
      (merge station { status: STATUS-ACTIVE })
    )
    
    ;; Update active stations counter
    (var-set active-stations (+ (var-get active-stations) u1))
    
    (ok true)
  )
)

(define-public (perform-maintenance
  (station-id uint)
  (maintenance-type (string-ascii 40))
  (description (string-ascii 300))
  (cost uint)
  (parts-replaced (list 10 (string-ascii 50)))
  (duration-hours uint)
  )
  (let 
    (
      (station (unwrap! (map-get? MonitoringStations { station-id: station-id }) ERR-NOT-FOUND))
      (record-id (var-get next-sensor-id)) ;; Reusing counter for simplicity
    )
    ;; Only authorized personnel can perform maintenance
    (asserts! (or 
      (is-eq tx-sender (get owner station))
      (is-eq (some tx-sender) (get operator station))
    ) ERR-UNAUTHORIZED)
    
    ;; Record maintenance
    (map-set MaintenanceRecords
      { record-id: record-id }
      {
        station-id: station-id,
        performed-by: tx-sender,
        maintenance-type: maintenance-type,
        date-performed: stacks-block-height,
        description: description,
        cost: cost,
        next-scheduled: (+ stacks-block-height u4320), ;; ~30 days
        parts-replaced: parts-replaced,
        duration-hours: duration-hours
      }
    )
    
    ;; Update station maintenance info
    (map-set MonitoringStations
      { station-id: station-id }
      (merge station {
        last-maintenance: stacks-block-height,
        next-maintenance: (+ stacks-block-height u4320),
        status: STATUS-ACTIVE
      })
    )
    
    ;; Update maintenance fund
    (var-set maintenance-fund (+ (var-get maintenance-fund) cost))
    
    (ok record-id)
  )
)

(define-public (update-location-details
  (location-hash (buff 32))
  (elevation uint)
  (water-depth uint)
  (flow-rate uint)
  (accessibility (string-ascii 20))
  (environmental-factors (list 5 (string-ascii 30)))
  )
  (let ((location-info (unwrap! (map-get? LocationRegistry { location-hash: location-hash }) ERR-NOT-FOUND)))
    ;; Only station owner can update location details
    (let ((station (unwrap! (map-get? MonitoringStations { station-id: (get station-id location-info) }) ERR-NOT-FOUND)))
      (asserts! (is-eq tx-sender (get owner station)) ERR-UNAUTHORIZED)
      
      (map-set LocationRegistry
        { location-hash: location-hash }
        (merge location-info {
          elevation: elevation,
          water-depth: water-depth,
          flow-rate: flow-rate,
          accessibility: accessibility,
          environmental-factors: environmental-factors
        })
      )
      
      (ok true)
    )
  )
)

