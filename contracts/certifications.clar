;; Certifications Management Contract
;; Handles industry certifications, renewals, and validation

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-CERT-NOT-FOUND (err u201))
(define-constant ERR-INVALID-EXPIRY (err u202))
(define-constant ERR-ALREADY-EXISTS (err u203))
(define-constant ERR-EXPIRED (err u204))
(define-constant ERR-INVALID-INPUT (err u205))

;; Data Variables
(define-data-var next-cert-type-id uint u1)
(define-data-var next-cert-id uint u1)

;; Data Maps
(define-map certification-types
  { cert-type-id: uint }
  {
    name: (string-ascii 100),
    issuing-authority: (string-ascii 100),
    validity-period: uint,
    renewal-required: bool,
    created-by: principal,
    created-at: uint
  }
)

(define-map user-certifications
  { cert-id: uint }
  {
    user: principal,
    cert-type-id: uint,
    issue-date: uint,
    expiry-date: uint,
    status: (string-ascii 20),
    verification-code: (string-ascii 50),
    renewed-count: uint
  }
)

(define-map certification-renewals
  { cert-id: uint, renewal-id: uint }
  {
    renewal-date: uint,
    new-expiry: uint,
    renewed-by: principal
  }
)

;; Read-only functions
(define-read-only (get-certification-type (cert-type-id uint))
  (map-get? certification-types { cert-type-id: cert-type-id })
)

(define-read-only (get-user-certification (cert-id uint))
  (map-get? user-certifications { cert-id: cert-id })
)

(define-read-only (get-renewal (cert-id uint) (renewal-id uint))
  (map-get? certification-renewals { cert-id: cert-id, renewal-id: renewal-id })
)

(define-read-only (is-certification-valid (cert-id uint))
  (match (get-user-certification cert-id)
    cert
    (and
      (is-eq (get status cert) "active")
      (> (get expiry-date cert) block-height)
    )
    false
  )
)

;; Public functions
(define-public (create-certification-type
  (name (string-ascii 100))
  (authority (string-ascii 100))
  (validity-period uint)
  (renewal-required bool))
  (let ((cert-type-id (var-get next-cert-type-id)))
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len authority) u0) ERR-INVALID-INPUT)
    (asserts! (> validity-period u0) ERR-INVALID-INPUT)

    (map-set certification-types
      { cert-type-id: cert-type-id }
      {
        name: name,
        issuing-authority: authority,
        validity-period: validity-period,
        renewal-required: renewal-required,
        created-by: tx-sender,
        created-at: block-height
      }
    )

    (var-set next-cert-type-id (+ cert-type-id u1))
    (ok cert-type-id)
  )
)

(define-public (issue-certification
  (user principal)
  (cert-type-id uint)
  (verification-code (string-ascii 50)))
  (let ((cert-id (var-get next-cert-id)))
    (match (get-certification-type cert-type-id)
      cert-type
      (let ((expiry-date (+ block-height (get validity-period cert-type))))
        (asserts! (> (len verification-code) u0) ERR-INVALID-INPUT)

        (map-set user-certifications
          { cert-id: cert-id }
          {
            user: user,
            cert-type-id: cert-type-id,
            issue-date: block-height,
            expiry-date: expiry-date,
            status: "active",
            verification-code: verification-code,
            renewed-count: u0
          }
        )

        (var-set next-cert-id (+ cert-id u1))
        (ok cert-id)
      )
      ERR-CERT-NOT-FOUND
    )
  )
)

(define-public (renew-certification (cert-id uint))
  (match (get-user-certification cert-id)
    cert
    (match (get-certification-type (get cert-type-id cert))
      cert-type
      (begin
        (asserts! (is-eq (get user cert) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (get renewal-required cert-type) ERR-NOT-AUTHORIZED)

        (let ((new-expiry (+ block-height (get validity-period cert-type)))
              (renewal-count (+ (get renewed-count cert) u1)))

          (map-set user-certifications
            { cert-id: cert-id }
            (merge cert {
              expiry-date: new-expiry,
              renewed-count: renewal-count
            })
          )

          (map-set certification-renewals
            { cert-id: cert-id, renewal-id: renewal-count }
            {
              renewal-date: block-height,
              new-expiry: new-expiry,
              renewed-by: tx-sender
            }
          )

          (ok true)
        )
      )
      ERR-CERT-NOT-FOUND
    )
    ERR-CERT-NOT-FOUND
  )
)

(define-public (revoke-certification (cert-id uint))
  (match (get-user-certification cert-id)
    cert
    (begin
      (asserts! (is-eq (get user cert) tx-sender) ERR-NOT-AUTHORIZED)
      (map-set user-certifications
        { cert-id: cert-id }
        (merge cert { status: "revoked" })
      )
      (ok true)
    )
    ERR-CERT-NOT-FOUND
  )
)
