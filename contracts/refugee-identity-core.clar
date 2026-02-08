;; Refugee Digital Identity System
;; A blockchain-based portable identity solution for displaced persons
;; Enables verified credentials, aid access, and financial services without traditional documentation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-verified (err u105))
(define-constant err-org-not-registered (err u106))
(define-constant err-identity-suspended (err u107))
(define-constant err-invalid-input (err u108))
(define-constant err-document-expired (err u109))
(define-constant err-insufficient-verification (err u110))

;; Identity status types
(define-constant status-active u1)
(define-constant status-suspended u2)
(define-constant status-verified u3)
(define-constant status-revoked u4)

;; Organization authority levels
(define-constant authority-basic u1)
(define-constant authority-medium u2)
(define-constant authority-high u3)

;; Document types
(define-constant doc-type-education u1)
(define-constant doc-type-medical u2)
(define-constant doc-type-employment u3)
(define-constant doc-type-identification u4)
(define-constant doc-type-skills u5)

;; Data Variables
(define-data-var identity-counter uint u0)
(define-data-var document-counter uint u0)
(define-data-var organization-counter uint u0)
(define-data-var aid-record-counter uint u0)
(define-data-var financial-access-counter uint u0)

;; Data Maps

;; Core identity storage
(define-map identities
  principal
  {
    identity-id: uint,
    full-name: (string-ascii 100),
    date-of-birth: (string-ascii 20),
    nationality: (string-ascii 50),
    biometric-hash: (buff 32),
    status: uint,
    verification-level: uint,
    registration-block: uint,
    last-updated-block: uint,
    emergency-contact: (string-ascii 100),
    current-location: (string-ascii 100)
  }
)

;; Document registry
(define-map documents
  uint
  {
    document-id: uint,
    owner: principal,
    document-type: uint,
    document-hash: (buff 32),
    issuer: principal,
    issue-date: uint,
    expiration-date: uint,
    verification-status: bool,
    metadata: (string-ascii 200)
  }
)

;; Document ownership index
(define-map identity-documents
  { owner: principal, doc-index: uint }
  uint
)

;; Document count per identity
(define-map identity-document-count
  principal
  uint
)

;; Organization registry for verifiers
(define-map organizations
  principal
  {
    org-id: uint,
    org-name: (string-ascii 100),
    authority-level: uint,
    registration-block: uint,
    verification-count: uint,
    is-active: bool,
    org-type: (string-ascii 50)
  }
)

;; Verification records
(define-map verifications
  { identity: principal, verifier: principal }
  {
    verification-date: uint,
    verification-level: uint,
    notes: (string-ascii 200),
    is-valid: bool
  }
)

;; Aid distribution records
(define-map aid-records
  uint
  {
    record-id: uint,
    recipient: principal,
    aid-type: (string-ascii 50),
    provider: principal,
    amount-value: uint,
    distribution-date: uint,
    location: (string-ascii 100),
    notes: (string-ascii 200)
  }
)

;; Aid records per identity
(define-map identity-aid-records
  { recipient: principal, aid-index: uint }
  uint
)

;; Aid record count per identity
(define-map identity-aid-count
  principal
  uint
)

;; Financial access records
(define-map financial-access
  uint
  {
    access-id: uint,
    identity-owner: principal,
    institution: principal,
    access-type: (string-ascii 50),
    granted-date: uint,
    is-active: bool,
    credit-score: uint
  }
)

;; Financial access index
(define-map identity-financial-access
  { owner: principal, access-index: uint }
  uint
)

;; Financial access count
(define-map identity-financial-count
  principal
  uint
)

;; Public Functions

;; Register a new identity
(define-public (register-identity 
  (full-name (string-ascii 100))
  (date-of-birth (string-ascii 20))
  (nationality (string-ascii 50))
  (biometric-hash (buff 32))
  (emergency-contact (string-ascii 100))
  (current-location (string-ascii 100)))
  (let
    (
      (caller tx-sender)
      (new-id (+ (var-get identity-counter) u1))
    )
    (asserts! (is-none (map-get? identities caller)) err-already-exists)
    (asserts! (> (len full-name) u0) err-invalid-input)
    (asserts! (> (len date-of-birth) u0) err-invalid-input)
    
    (map-set identities caller {
      identity-id: new-id,
      full-name: full-name,
      date-of-birth: date-of-birth,
      nationality: nationality,
      biometric-hash: biometric-hash,
      status: status-active,
      verification-level: u0,
      registration-block: stacks-block-height,
      last-updated-block: stacks-block-height,
      emergency-contact: emergency-contact,
      current-location: current-location
    })
    
    (var-set identity-counter new-id)
    (ok new-id)
  )
)

;; Update identity information
(define-public (update-identity-info
  (emergency-contact (string-ascii 100))
  (current-location (string-ascii 100)))
  (let
    (
      (caller tx-sender)
      (identity-data (unwrap! (map-get? identities caller) err-not-found))
    )
    (asserts! (is-eq (get status identity-data) status-active) err-identity-suspended)
    
    (map-set identities caller (merge identity-data {
      emergency-contact: emergency-contact,
      current-location: current-location,
      last-updated-block: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Register an organization as a verifier
(define-public (register-organization
  (org-name (string-ascii 100))
  (org-type (string-ascii 50)))
  (let
    (
      (caller tx-sender)
      (new-org-id (+ (var-get organization-counter) u1))
    )
    (asserts! (is-none (map-get? organizations caller)) err-already-exists)
    (asserts! (> (len org-name) u0) err-invalid-input)
    
    (map-set organizations caller {
      org-id: new-org-id,
      org-name: org-name,
      authority-level: authority-basic,
      registration-block: stacks-block-height,
      verification-count: u0,
      is-active: true,
      org-type: org-type
    })
    
    (var-set organization-counter new-org-id)
    (ok new-org-id)
  )
)

;; Upgrade organization authority level (contract owner only)
(define-public (upgrade-organization-authority
  (organization principal)
  (new-authority-level uint))
  (let
    (
      (org-data (unwrap! (map-get? organizations organization) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-authority-level authority-high) err-invalid-input)
    
    (map-set organizations organization (merge org-data {
      authority-level: new-authority-level
    }))
    
    (ok true)
  )
)

;; Verify an identity (organization only)
(define-public (verify-identity
  (identity-owner principal)
  (verification-level uint)
  (notes (string-ascii 200)))
  (let
    (
      (caller tx-sender)
      (org-data (unwrap! (map-get? organizations caller) err-org-not-registered))
      (identity-data (unwrap! (map-get? identities identity-owner) err-not-found))
    )
    (asserts! (get is-active org-data) err-unauthorized)
    (asserts! (<= verification-level (get authority-level org-data)) err-insufficient-verification)
    
    (map-set verifications { identity: identity-owner, verifier: caller } {
      verification-date: stacks-block-height,
      verification-level: verification-level,
      notes: notes,
      is-valid: true
    })
    
    (map-set identities identity-owner (merge identity-data {
      verification-level: (if (> verification-level (get verification-level identity-data))
        verification-level
        (get verification-level identity-data)),
      status: status-verified,
      last-updated-block: stacks-block-height
    }))
    
    (map-set organizations caller (merge org-data {
      verification-count: (+ (get verification-count org-data) u1)
    }))
    
    (ok true)
  )
)

;; Add a document/credential
(define-public (add-document
  (document-type uint)
  (document-hash (buff 32))
  (expiration-date uint)
  (metadata (string-ascii 200)))
  (let
    (
      (caller tx-sender)
      (identity-data (unwrap! (map-get? identities caller) err-not-found))
      (new-doc-id (+ (var-get document-counter) u1))
      (current-doc-count (default-to u0 (map-get? identity-document-count caller)))
    )
    (asserts! (is-eq (get status identity-data) status-active) err-identity-suspended)
    (asserts! (<= document-type doc-type-skills) err-invalid-input)
    
    (map-set documents new-doc-id {
      document-id: new-doc-id,
      owner: caller,
      document-type: document-type,
      document-hash: document-hash,
      issuer: caller,
      issue-date: stacks-block-height,
      expiration-date: expiration-date,
      verification-status: false,
      metadata: metadata
    })
    
    (map-set identity-documents { owner: caller, doc-index: current-doc-count } new-doc-id)
    (map-set identity-document-count caller (+ current-doc-count u1))
    (var-set document-counter new-doc-id)
    
    (ok new-doc-id)
  )
)

;; Verify a document (organization only)
(define-public (verify-document
  (document-id uint))
  (let
    (
      (caller tx-sender)
      (org-data (unwrap! (map-get? organizations caller) err-org-not-registered))
      (doc-data (unwrap! (map-get? documents document-id) err-not-found))
    )
    (asserts! (get is-active org-data) err-unauthorized)
    
    (map-set documents document-id (merge doc-data {
      verification-status: true,
      issuer: caller
    }))
    
    (ok true)
  )
)

;; Record aid received
(define-public (record-aid-received
  (recipient principal)
  (aid-type (string-ascii 50))
  (amount-value uint)
  (location (string-ascii 100))
  (notes (string-ascii 200)))
  (let
    (
      (caller tx-sender)
      (org-data (unwrap! (map-get? organizations caller) err-org-not-registered))
      (identity-data (unwrap! (map-get? identities recipient) err-not-found))
      (new-record-id (+ (var-get aid-record-counter) u1))
      (current-aid-count (default-to u0 (map-get? identity-aid-count recipient)))
    )
    (asserts! (get is-active org-data) err-unauthorized)
    
    (map-set aid-records new-record-id {
      record-id: new-record-id,
      recipient: recipient,
      aid-type: aid-type,
      provider: caller,
      amount-value: amount-value,
      distribution-date: stacks-block-height,
      location: location,
      notes: notes
    })
    
    (map-set identity-aid-records { recipient: recipient, aid-index: current-aid-count } new-record-id)
    (map-set identity-aid-count recipient (+ current-aid-count u1))
    (var-set aid-record-counter new-record-id)
    
    (ok new-record-id)
  )
)

;; Grant financial access
(define-public (grant-financial-access
  (identity-owner principal)
  (access-type (string-ascii 50))
  (credit-score uint))
  (let
    (
      (caller tx-sender)
      (org-data (unwrap! (map-get? organizations caller) err-org-not-registered))
      (identity-data (unwrap! (map-get? identities identity-owner) err-not-found))
      (new-access-id (+ (var-get financial-access-counter) u1))
      (current-access-count (default-to u0 (map-get? identity-financial-count identity-owner)))
    )
    (asserts! (get is-active org-data) err-unauthorized)
    (asserts! (is-eq (get status identity-data) status-verified) err-not-verified)
    (asserts! (>= (get verification-level identity-data) authority-medium) err-insufficient-verification)
    
    (map-set financial-access new-access-id {
      access-id: new-access-id,
      identity-owner: identity-owner,
      institution: caller,
      access-type: access-type,
      granted-date: stacks-block-height,
      is-active: true,
      credit-score: credit-score
    })
    
    (map-set identity-financial-access { owner: identity-owner, access-index: current-access-count } new-access-id)
    (map-set identity-financial-count identity-owner (+ current-access-count u1))
    (var-set financial-access-counter new-access-id)
    
    (ok new-access-id)
  )
)

;; Suspend identity (contract owner or organization)
(define-public (suspend-identity
  (identity-owner principal))
  (let
    (
      (caller tx-sender)
      (identity-data (unwrap! (map-get? identities identity-owner) err-not-found))
    )
    (asserts! (or 
      (is-eq caller contract-owner)
      (is-some (map-get? organizations caller))
    ) err-unauthorized)
    
    (map-set identities identity-owner (merge identity-data {
      status: status-suspended,
      last-updated-block: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Reactivate identity (identity owner only)
(define-public (reactivate-identity)
  (let
    (
      (caller tx-sender)
      (identity-data (unwrap! (map-get? identities caller) err-not-found))
    )
    (asserts! (is-eq (get status identity-data) status-suspended) err-invalid-status)
    
    (map-set identities caller (merge identity-data {
      status: status-active,
      last-updated-block: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Read-only Functions

;; Get identity information
(define-read-only (get-identity (identity-owner principal))
  (ok (map-get? identities identity-owner))
)

;; Get verification status
(define-read-only (get-verification-status (identity-owner principal) (verifier principal))
  (ok (map-get? verifications { identity: identity-owner, verifier: verifier }))
)

;; Get document information
(define-read-only (get-document-info (document-id uint))
  (ok (map-get? documents document-id))
)

;; Get document by index for an identity
(define-read-only (get-identity-document (owner principal) (doc-index uint))
  (match (map-get? identity-documents { owner: owner, doc-index: doc-index })
    doc-id (ok (map-get? documents doc-id))
    (ok none)
  )
)

;; Get document count for identity
(define-read-only (get-document-count (owner principal))
  (ok (default-to u0 (map-get? identity-document-count owner)))
)

;; Get aid record
(define-read-only (get-aid-record (record-id uint))
  (ok (map-get? aid-records record-id))
)

;; Get aid record by index
(define-read-only (get-identity-aid-record (recipient principal) (aid-index uint))
  (match (map-get? identity-aid-records { recipient: recipient, aid-index: aid-index })
    record-id (ok (map-get? aid-records record-id))
    (ok none)
  )
)

;; Get aid count for identity
(define-read-only (get-aid-count (recipient principal))
  (ok (default-to u0 (map-get? identity-aid-count recipient)))
)

;; Get financial access record
(define-read-only (get-financial-access (access-id uint))
  (ok (map-get? financial-access access-id))
)

;; Get financial access by index
(define-read-only (get-identity-financial-access (owner principal) (access-index uint))
  (match (map-get? identity-financial-access { owner: owner, access-index: access-index })
    access-id (ok (map-get? financial-access access-id))
    (ok none)
  )
)

;; Get financial access count
(define-read-only (get-financial-access-count (owner principal))
  (ok (default-to u0 (map-get? identity-financial-count owner)))
)

;; Get organization information
(define-read-only (get-organization-info (organization principal))
  (ok (map-get? organizations organization))
)

;; Check if identity is verified
(define-read-only (is-identity-verified (identity-owner principal))
  (match (map-get? identities identity-owner)
    identity-data (ok (is-eq (get status identity-data) status-verified))
    (ok false)
  )
)

;; Check eligibility for service
(define-read-only (check-eligibility (identity-owner principal) (required-verification-level uint))
  (match (map-get? identities identity-owner)
    identity-data (ok (and 
      (>= (get verification-level identity-data) required-verification-level)
      (is-eq (get status identity-data) status-verified)
    ))
    (ok false)
  )
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-identities: (var-get identity-counter),
    total-documents: (var-get document-counter),
    total-organizations: (var-get organization-counter),
    total-aid-records: (var-get aid-record-counter),
    total-financial-access: (var-get financial-access-counter)
  })
)

;; title: refugee-identity-core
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

