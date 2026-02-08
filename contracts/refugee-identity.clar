;; Refugee Digital Identity System
;; A blockchain-based portable identity verification platform for displaced persons

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-access-denied (err u105))
(define-constant err-expired (err u106))
(define-constant err-not-verified (err u107))
(define-constant err-org-not-registered (err u108))

;; Data Variables
(define-data-var identity-counter uint u0)
(define-data-var credential-counter uint u0)
(define-data-var organization-counter uint u0)

;; Data Maps

;; Store complete identity information
(define-map identities
  principal
  {
    identity-id: uint,
    full-name: (string-ascii 100),
    date-of-birth: (string-ascii 10),
    nationality: (string-ascii 50),
    registration-timestamp: uint,
    last-updated: uint,
    verification-level: uint,
    is-active: bool,
    endorsement-count: uint
  }
)

;; Store credentials linked to identities
(define-map credentials
  { owner: principal, credential-id: uint }
  {
    credential-type: (string-ascii 50),
    issuer: (string-ascii 100),
    title: (string-ascii 100),
    description: (string-ascii 500),
    issue-date: (string-ascii 10),
    expiry-date: (string-ascii 10),
    is-verified: bool,
    is-revoked: bool,
    created-at: uint
  }
)

;; Track credential counts per identity
(define-map identity-credential-count
  principal
  uint
)

;; Store organization verifiers
(define-map organizations
  principal
  {
    org-id: uint,
    org-name: (string-ascii 100),
    org-type: (string-ascii 50),
    registration-date: uint,
    is-verified: bool,
    verification-count: uint
  }
)

;; Store endorsements from organizations
(define-map endorsements
  { identity-owner: principal, endorser: principal }
  {
    endorsement-date: uint,
    endorsement-level: uint,
    notes: (string-ascii 200),
    is-active: bool
  }
)

;; Access control for credential sharing
(define-map access-permissions
  { identity-owner: principal, accessor: principal }
  {
    granted-at: uint,
    expires-at: uint,
    access-level: uint,
    is-active: bool
  }
)

;; Verification requests tracking
(define-map verification-requests
  { requester: principal, identity-owner: principal }
  {
    request-date: uint,
    status: (string-ascii 20),
    notes: (string-ascii 200)
  }
)

;; Public Functions

;; Register a new digital identity
(define-public (register-identity (full-name (string-ascii 100)) (date-of-birth (string-ascii 10)) (nationality (string-ascii 50)))
  (let
    (
      (identity-id (+ (var-get identity-counter) u1))
      (sender tx-sender)
    )
    (asserts! (is-none (map-get? identities sender)) err-already-exists)
    (asserts! (> (len full-name) u0) err-invalid-input)
    (asserts! (> (len nationality) u0) err-invalid-input)
    
    (map-set identities sender {
      identity-id: identity-id,
      full-name: full-name,
      date-of-birth: date-of-birth,
      nationality: nationality,
      registration-timestamp: stacks-block-height,
      last-updated: stacks-block-height,
      verification-level: u0,
      is-active: true,
      endorsement-count: u0
    })
    
    (map-set identity-credential-count sender u0)
    (var-set identity-counter identity-id)
    (ok identity-id)
  )
)

;; Update existing identity information
(define-public (update-identity (full-name (string-ascii 100)) (date-of-birth (string-ascii 10)) (nationality (string-ascii 50)))
  (let
    (
      (sender tx-sender)
      (existing-identity (unwrap! (map-get? identities sender) err-not-found))
    )
    (asserts! (get is-active existing-identity) err-unauthorized)
    (asserts! (> (len full-name) u0) err-invalid-input)
    
    (map-set identities sender (merge existing-identity {
      full-name: full-name,
      date-of-birth: date-of-birth,
      nationality: nationality,
      last-updated: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Add a new credential to identity
(define-public (add-credential 
  (credential-type (string-ascii 50))
  (issuer (string-ascii 100))
  (title (string-ascii 100))
  (description (string-ascii 500))
  (issue-date (string-ascii 10))
  (expiry-date (string-ascii 10))
)
  (let
    (
      (sender tx-sender)
      (existing-identity (unwrap! (map-get? identities sender) err-not-found))
      (current-count (default-to u0 (map-get? identity-credential-count sender)))
      (new-credential-id (+ current-count u1))
    )
    (asserts! (get is-active existing-identity) err-unauthorized)
    (asserts! (> (len credential-type) u0) err-invalid-input)
    (asserts! (> (len title) u0) err-invalid-input)
    
    (map-set credentials { owner: sender, credential-id: new-credential-id } {
      credential-type: credential-type,
      issuer: issuer,
      title: title,
      description: description,
      issue-date: issue-date,
      expiry-date: expiry-date,
      is-verified: false,
      is-revoked: false,
      created-at: stacks-block-height
    })
    
    (map-set identity-credential-count sender new-credential-id)
    (ok new-credential-id)
  )
)

;; Update existing credential
(define-public (update-credential
  (credential-id uint)
  (credential-type (string-ascii 50))
  (issuer (string-ascii 100))
  (title (string-ascii 100))
  (description (string-ascii 500))
  (issue-date (string-ascii 10))
  (expiry-date (string-ascii 10))
)
  (let
    (
      (sender tx-sender)
      (existing-credential (unwrap! (map-get? credentials { owner: sender, credential-id: credential-id }) err-not-found))
    )
    (asserts! (not (get is-revoked existing-credential)) err-unauthorized)
    (asserts! (> (len title) u0) err-invalid-input)
    
    (map-set credentials { owner: sender, credential-id: credential-id } (merge existing-credential {
      credential-type: credential-type,
      issuer: issuer,
      title: title,
      description: description,
      issue-date: issue-date,
      expiry-date: expiry-date
    }))
    
    (ok true)
  )
)

;; Revoke a credential
(define-public (revoke-credential (credential-id uint))
  (let
    (
      (sender tx-sender)
      (existing-credential (unwrap! (map-get? credentials { owner: sender, credential-id: credential-id }) err-not-found))
    )
    (map-set credentials { owner: sender, credential-id: credential-id } (merge existing-credential {
      is-revoked: true
    }))
    
    (ok true)
  )
)

;; Register an organization as a verifier
(define-public (register-organization (org-name (string-ascii 100)) (org-type (string-ascii 50)))
  (let
    (
      (sender tx-sender)
      (org-id (+ (var-get organization-counter) u1))
    )
    (asserts! (is-none (map-get? organizations sender)) err-already-exists)
    (asserts! (> (len org-name) u0) err-invalid-input)
    
    (map-set organizations sender {
      org-id: org-id,
      org-name: org-name,
      org-type: org-type,
      registration-date: stacks-block-height,
      is-verified: false,
      verification-count: u0
    })
    
    (var-set organization-counter org-id)
    (ok org-id)
  )
)

;; Verify organization (only contract owner)
(define-public (verify-organization (org-principal principal))
  (let
    (
      (organization (unwrap! (map-get? organizations org-principal) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set organizations org-principal (merge organization {
      is-verified: true
    }))
    
    (ok true)
  )
)

;; Endorse an identity (organizations only)
(define-public (endorse-identity (identity-owner principal) (endorsement-level uint) (notes (string-ascii 200)))
  (let
    (
      (sender tx-sender)
      (organization (unwrap! (map-get? organizations sender) err-org-not-registered))
      (identity (unwrap! (map-get? identities identity-owner) err-not-found))
    )
    (asserts! (get is-verified organization) err-not-verified)
    (asserts! (get is-active identity) err-unauthorized)
    (asserts! (<= endorsement-level u5) err-invalid-input)
    
    (map-set endorsements { identity-owner: identity-owner, endorser: sender } {
      endorsement-date: stacks-block-height,
      endorsement-level: endorsement-level,
      notes: notes,
      is-active: true
    })
    
    (map-set identities identity-owner (merge identity {
      endorsement-count: (+ (get endorsement-count identity) u1),
      verification-level: endorsement-level
    }))
    
    (map-set organizations sender (merge organization {
      verification-count: (+ (get verification-count organization) u1)
    }))
    
    (ok true)
  )
)

;; Grant access to credentials
(define-public (grant-access (accessor principal) (access-level uint) (duration uint))
  (let
    (
      (sender tx-sender)
      (identity (unwrap! (map-get? identities sender) err-not-found))
      (expires-at (+ stacks-block-height duration))
    )
    (asserts! (get is-active identity) err-unauthorized)
    (asserts! (<= access-level u3) err-invalid-input)
    (asserts! (> duration u0) err-invalid-input)
    
    (map-set access-permissions { identity-owner: sender, accessor: accessor } {
      granted-at: stacks-block-height,
      expires-at: expires-at,
      access-level: access-level,
      is-active: true
    })
    
    (ok true)
  )
)

;; Revoke access to credentials
(define-public (revoke-access (accessor principal))
  (let
    (
      (sender tx-sender)
      (permission (unwrap! (map-get? access-permissions { identity-owner: sender, accessor: accessor }) err-not-found))
    )
    (map-set access-permissions { identity-owner: sender, accessor: accessor } (merge permission {
      is-active: false
    }))
    
    (ok true)
  )
)

;; Request verification from an organization
(define-public (request-verification (verifier principal) (notes (string-ascii 200)))
  (let
    (
      (sender tx-sender)
      (identity (unwrap! (map-get? identities sender) err-not-found))
      (organization (unwrap! (map-get? organizations verifier) err-org-not-registered))
    )
    (asserts! (get is-active identity) err-unauthorized)
    (asserts! (get is-verified organization) err-not-verified)
    
    (map-set verification-requests { requester: verifier, identity-owner: sender } {
      request-date: stacks-block-height,
      status: "pending",
      notes: notes
    })
    
    (ok true)
  )
)

;; Deactivate identity
(define-public (deactivate-identity)
  (let
    (
      (sender tx-sender)
      (identity (unwrap! (map-get? identities sender) err-not-found))
    )
    (map-set identities sender (merge identity {
      is-active: false
    }))
    
    (ok true)
  )
)

;; Reactivate identity
(define-public (reactivate-identity)
  (let
    (
      (sender tx-sender)
      (identity (unwrap! (map-get? identities sender) err-not-found))
    )
    (map-set identities sender (merge identity {
      is-active: true
    }))
    
    (ok true)
  )
)

;; Read-only Functions

;; Get identity information
(define-read-only (get-identity (owner principal))
  (ok (map-get? identities owner))
)

;; Get credential information
(define-read-only (get-credential (owner principal) (credential-id uint))
  (ok (map-get? credentials { owner: owner, credential-id: credential-id }))
)

;; Get credential count for identity
(define-read-only (get-credential-count (owner principal))
  (ok (default-to u0 (map-get? identity-credential-count owner)))
)

;; Get organization information
(define-read-only (get-organization (org-principal principal))
  (ok (map-get? organizations org-principal))
)

;; Get endorsement information
(define-read-only (get-endorsement (identity-owner principal) (endorser principal))
  (ok (map-get? endorsements { identity-owner: identity-owner, endorser: endorser }))
)

;; Check if accessor has valid permission
(define-read-only (check-access-permission (identity-owner principal) (accessor principal))
  (let
    (
      (permission (map-get? access-permissions { identity-owner: identity-owner, accessor: accessor }))
    )
    (match permission
      perm
        (if (and 
              (get is-active perm)
              (< stacks-block-height (get expires-at perm))
            )
          (ok true)
          (ok false)
        )
      (ok false)
    )
  )
)

;; Get verification request status
(define-read-only (get-verification-request (verifier principal) (identity-owner principal))
  (ok (map-get? verification-requests { requester: verifier, identity-owner: identity-owner }))
)

;; Check if identity is verified
(define-read-only (is-identity-verified (owner principal))
  (match (map-get? identities owner)
    identity
      (ok (>= (get verification-level identity) u1))
    (ok false)
  )
)

;; Get total identity count
(define-read-only (get-identity-count)
  (ok (var-get identity-counter))
)

;; Get total organization count
(define-read-only (get-organization-count)
  (ok (var-get organization-counter))
)

;; Check if organization is verified
(define-read-only (is-organization-verified (org-principal principal))
  (match (map-get? organizations org-principal)
    org
      (ok (get is-verified org))
    (ok false)
  )
)

;; Get identity verification level
(define-read-only (get-verification-level (owner principal))
  (match (map-get? identities owner)
    identity
      (ok (some (get verification-level identity)))
    (ok none)
  )
)

;; Verify credential authenticity
(define-read-only (verify-credential-authenticity (owner principal) (credential-id uint))
  (match (map-get? credentials { owner: owner, credential-id: credential-id })
    credential
      (ok (and 
            (get is-verified credential)
            (not (get is-revoked credential))
          ))
    (ok false)
  )
)

;; title: refugee-identity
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

