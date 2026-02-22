;; title: InstitutionGov
;; version: 1.0.0
;; summary: Institutional rule-making protocol with faculty-student participation and multi-phase policy approval mechanics
;; description: A governance contract enabling educational institutions to propose, review, and enact policies
;;              through a structured multi-phase process involving faculty and student stakeholders.
;;              Policies move through Draft -> Faculty Review -> Student Review -> Final Approval -> Enacted (or Rejected).

;; ============================================================
;; CONSTANTS
;; ============================================================

;; --- Error Codes ---
(define-constant ERR-NOT-AUTHORIZED    (err u100))
(define-constant ERR-NOT-ADMIN         (err u101))
(define-constant ERR-NOT-FACULTY       (err u102))
(define-constant ERR-NOT-STUDENT       (err u103))
(define-constant ERR-ALREADY-MEMBER    (err u104))
(define-constant ERR-NOT-MEMBER        (err u105))
(define-constant ERR-MEMBER-INACTIVE   (err u106))
(define-constant ERR-POLICY-NOT-FOUND  (err u107))
(define-constant ERR-INVALID-PHASE     (err u108))
(define-constant ERR-ALREADY-VOTED     (err u109))
(define-constant ERR-INVALID-ROLE      (err u110))
(define-constant ERR-QUORUM-NOT-MET    (err u111))
(define-constant ERR-INVALID-INPUT     (err u112))

;; --- Member Roles ---
(define-constant ROLE-FACULTY u1)
(define-constant ROLE-STUDENT u2)

;; --- Policy Phases (sequential approval pipeline) ---
(define-constant PHASE-DRAFT           u0)  ;; Newly proposed, awaiting admin review
(define-constant PHASE-FACULTY-REVIEW  u1)  ;; Open for faculty voting
(define-constant PHASE-STUDENT-REVIEW  u2)  ;; Open for student advisory voting
(define-constant PHASE-FINAL-APPROVAL  u3)  ;; Admin conducts quorum check and enacts
(define-constant PHASE-ENACTED         u4)  ;; Policy is live and active
(define-constant PHASE-REJECTED        u5)  ;; Policy was rejected at any phase

;; --- Governance Thresholds ---
;; Faculty must reach 51% approval (of votes cast) to pass faculty review
(define-constant FACULTY-APPROVAL-PCT  u51)
;; Minimum number of faculty votes required before enactment
(define-constant MIN-FACULTY-VOTES     u1)

;; Contract deployer holds permanent admin authority
(define-constant CONTRACT-ADMIN tx-sender)

;; ============================================================
;; DATA VARS
;; ============================================================

;; Auto-incrementing policy ID counter
(define-data-var policy-counter uint u0)

;; Active member counts (updated on register/deactivate)
(define-data-var active-faculty-count uint u0)
(define-data-var active-student-count uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Core policy storage
(define-map policies
  { policy-id: uint }
  {
    title:                (string-ascii 100),
    description:          (string-utf8 500),
    proposer:             principal,
    phase:                uint,
    faculty-votes-for:    uint,
    faculty-votes-against: uint,
    student-votes-for:    uint,
    student-votes-against: uint,
    created-at:           uint,
    updated-at:           uint,
    enacted-at:           (optional uint)
  }
)

;; Registered institution members (faculty and students)
(define-map members
  { member: principal }
  {
    role:          uint,
    active:        bool,
    registered-at: uint
  }
)

;; Prevent double-voting: faculty vote record per policy
(define-map faculty-votes
  { policy-id: uint, voter: principal }
  { vote: bool }   ;; true = in favour, false = against
)

;; Prevent double-voting: student vote record per policy
(define-map student-votes
  { policy-id: uint, voter: principal }
  { vote: bool }   ;; true = in favour, false = against
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

;; True when caller is the contract admin
(define-private (is-admin (caller principal))
  (is-eq caller CONTRACT-ADMIN)
)

;; True when caller is a registered, active faculty member
(define-private (is-active-faculty (caller principal))
  (match (map-get? members { member: caller })
    info (and (is-eq (get role info) ROLE-FACULTY) (get active info))
    false
  )
)

;; True when caller is a registered, active student member
(define-private (is-active-student (caller principal))
  (match (map-get? members { member: caller })
    info (and (is-eq (get role info) ROLE-STUDENT) (get active info))
    false
  )
)

;; Compute whether faculty quorum conditions are satisfied for enactment
(define-private (faculty-quorum-met (votes-for uint) (votes-against uint))
  (let ((total (+ votes-for votes-against)))
    (and
      (>= total MIN-FACULTY-VOTES)
      (>= (* votes-for u100) (* total FACULTY-APPROVAL-PCT))
    )
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS
;; ============================================================

;; ---------------------------------------------------------------------------
;; register-member
;; Admin registers a principal as a faculty member (role=1) or student (role=2).
;; A principal may only hold one role and cannot be re-registered once active.
;; ---------------------------------------------------------------------------
(define-public (register-member (member-principal principal) (role uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (or (is-eq role ROLE-FACULTY) (is-eq role ROLE-STUDENT)) ERR-INVALID-ROLE)
    (asserts! (is-none (map-get? members { member: member-principal })) ERR-ALREADY-MEMBER)
    (map-set members
      { member: member-principal }
      {
        role:          role,
        active:        true,
        registered-at: stacks-block-height
      }
    )
    (if (is-eq role ROLE-FACULTY)
      (var-set active-faculty-count (+ (var-get active-faculty-count) u1))
      (var-set active-student-count (+ (var-get active-student-count) u1))
    )
    (ok true)
  )
)

;; ---------------------------------------------------------------------------
;; deactivate-member
;; Admin deactivates a member, revoking voting rights without deleting history.
;; ---------------------------------------------------------------------------
(define-public (deactivate-member (member-principal principal))
  (let ((info (unwrap! (map-get? members { member: member-principal }) ERR-NOT-MEMBER)))
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (get active info) ERR-MEMBER-INACTIVE)
    (map-set members
      { member: member-principal }
      (merge info { active: false })
    )
    (if (is-eq (get role info) ROLE-FACULTY)
      (var-set active-faculty-count (- (var-get active-faculty-count) u1))
      (var-set active-student-count (- (var-get active-student-count) u1))
    )
    (ok true)
  )
)

;; ---------------------------------------------------------------------------
;; reactivate-member
;; Admin restores a previously deactivated member's participation rights.
;; ---------------------------------------------------------------------------
(define-public (reactivate-member (member-principal principal))
  (let ((info (unwrap! (map-get? members { member: member-principal }) ERR-NOT-MEMBER)))
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (not (get active info)) ERR-ALREADY-MEMBER)
    (map-set members
      { member: member-principal }
      (merge info { active: true })
    )
    (if (is-eq (get role info) ROLE-FACULTY)
      (var-set active-faculty-count (+ (var-get active-faculty-count) u1))
      (var-set active-student-count (+ (var-get active-student-count) u1))
    )
    (ok true)
  )
)

;; ---------------------------------------------------------------------------
;; propose-policy
;; Any active faculty member or the admin may submit a new policy proposal.
;; Returns the new policy ID on success.
;; ---------------------------------------------------------------------------
(define-public (propose-policy
    (title       (string-ascii 100))
    (description (string-utf8 500)))
  (let ((new-id (+ (var-get policy-counter) u1)))
    (asserts! (or (is-admin tx-sender) (is-active-faculty tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    (map-set policies
      { policy-id: new-id }
      {
        title:                 title,
        description:           description,
        proposer:              tx-sender,
        phase:                 PHASE-DRAFT,
        faculty-votes-for:     u0,
        faculty-votes-against: u0,
        student-votes-for:     u0,
        student-votes-against: u0,
        created-at:            stacks-block-height,
        updated-at:            stacks-block-height,
        enacted-at:            none
      }
    )
    (var-set policy-counter new-id)
    (ok new-id)
  )
)

;; ---------------------------------------------------------------------------
;; advance-phase
;; Admin moves a policy forward through the pipeline:
;;   Draft (0) -> Faculty Review (1) -> Student Review (2) -> Final Approval (3)
;; Enactment from Final Approval requires calling enact-policy (quorum-gated).
;; ---------------------------------------------------------------------------
(define-public (advance-phase (policy-id uint))
  (let (
    (policy        (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
    (current-phase (get phase policy))
  )
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    ;; May only advance active (non-terminal) phases up to FINAL-APPROVAL
    (asserts! (< current-phase PHASE-FINAL-APPROVAL) ERR-INVALID-PHASE)
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        phase:      (+ current-phase u1),
        updated-at: stacks-block-height
      })
    )
    (ok (+ current-phase u1))
  )
)

;; ---------------------------------------------------------------------------
;; reject-policy
;; Admin may reject a policy at any non-terminal phase, halting the pipeline.
;; ---------------------------------------------------------------------------
(define-public (reject-policy (policy-id uint))
  (let ((policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (not (is-eq (get phase policy) PHASE-ENACTED))  ERR-INVALID-PHASE)
    (asserts! (not (is-eq (get phase policy) PHASE-REJECTED)) ERR-INVALID-PHASE)
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        phase:      PHASE-REJECTED,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; ---------------------------------------------------------------------------
;; faculty-vote
;; Active faculty cast a binding vote during the Faculty Review phase.
;; Each member may vote only once per policy.
;; ---------------------------------------------------------------------------
(define-public (faculty-vote (policy-id uint) (vote-for bool))
  (let ((policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-active-faculty tx-sender) ERR-NOT-FACULTY)
    (asserts! (is-eq (get phase policy) PHASE-FACULTY-REVIEW) ERR-INVALID-PHASE)
    (asserts! (is-none (map-get? faculty-votes { policy-id: policy-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    ;; Record the vote
    (map-set faculty-votes
      { policy-id: policy-id, voter: tx-sender }
      { vote: vote-for }
    )
    ;; Increment the appropriate tally on the policy
    (if vote-for
      (map-set policies { policy-id: policy-id }
        (merge policy {
          faculty-votes-for: (+ (get faculty-votes-for policy) u1),
          updated-at:        stacks-block-height
        })
      )
      (map-set policies { policy-id: policy-id }
        (merge policy {
          faculty-votes-against: (+ (get faculty-votes-against policy) u1),
          updated-at:            stacks-block-height
        })
      )
    )
    (ok true)
  )
)

;; ---------------------------------------------------------------------------
;; student-vote
;; Active students cast an advisory vote during the Student Review phase.
;; Results are recorded and visible, providing community input to the admin.
;; Each student may vote only once per policy.
;; ---------------------------------------------------------------------------
(define-public (student-vote (policy-id uint) (vote-for bool))
  (let ((policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-active-student tx-sender) ERR-NOT-STUDENT)
    (asserts! (is-eq (get phase policy) PHASE-STUDENT-REVIEW) ERR-INVALID-PHASE)
    (asserts! (is-none (map-get? student-votes { policy-id: policy-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    ;; Record the vote
    (map-set student-votes
      { policy-id: policy-id, voter: tx-sender }
      { vote: vote-for }
    )
    ;; Increment the appropriate tally on the policy
    (if vote-for
      (map-set policies { policy-id: policy-id }
        (merge policy {
          student-votes-for: (+ (get student-votes-for policy) u1),
          updated-at:        stacks-block-height
        })
      )
      (map-set policies { policy-id: policy-id }
        (merge policy {
          student-votes-against: (+ (get student-votes-against policy) u1),
          updated-at:            stacks-block-height
        })
      )
    )
    (ok true)
  )
)

;; ---------------------------------------------------------------------------
;; enact-policy
;; Admin finalises a policy that has reached Final Approval.
;; Requires: minimum faculty votes cast AND majority (>=51%) voted in favour.
;; Records the block height at enactment for an on-chain audit trail.
;; ---------------------------------------------------------------------------
(define-public (enact-policy (policy-id uint))
  (let ((policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (is-eq (get phase policy) PHASE-FINAL-APPROVAL) ERR-INVALID-PHASE)
    (asserts!
      (faculty-quorum-met
        (get faculty-votes-for policy)
        (get faculty-votes-against policy))
      ERR-QUORUM-NOT-MET)
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        phase:      PHASE-ENACTED,
        updated-at: stacks-block-height,
        enacted-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Return the full record for a policy (none if not found)
(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

;; Return the full record for a member (none if not registered)
(define-read-only (get-member (member-principal principal))
  (map-get? members { member: member-principal })
)

;; Return whether a faculty member has voted on a specific policy
(define-read-only (has-faculty-voted (policy-id uint) (voter principal))
  (is-some (map-get? faculty-votes { policy-id: policy-id, voter: voter }))
)

;; Return whether a student has voted on a specific policy
(define-read-only (has-student-voted (policy-id uint) (voter principal))
  (is-some (map-get? student-votes { policy-id: policy-id, voter: voter }))
)

;; Return a faculty member's vote direction for a given policy
(define-read-only (get-faculty-vote (policy-id uint) (voter principal))
  (map-get? faculty-votes { policy-id: policy-id, voter: voter })
)

;; Return a student's vote direction for a given policy
(define-read-only (get-student-vote (policy-id uint) (voter principal))
  (map-get? student-votes { policy-id: policy-id, voter: voter })
)

;; Return aggregated vote tallies and current phase for a policy
(define-read-only (get-vote-summary (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy (ok {
      phase:                 (get phase policy),
      faculty-votes-for:     (get faculty-votes-for policy),
      faculty-votes-against: (get faculty-votes-against policy),
      student-votes-for:     (get student-votes-for policy),
      student-votes-against: (get student-votes-against policy)
    })
    ERR-POLICY-NOT-FOUND
  )
)

;; Return the total number of policies ever proposed
(define-read-only (get-policy-count)
  (var-get policy-counter)
)

;; Return the current count of active faculty members
(define-read-only (get-active-faculty-count)
  (var-get active-faculty-count)
)

;; Return the current count of active students
(define-read-only (get-active-student-count)
  (var-get active-student-count)
)

;; Return the principal that holds admin authority
(define-read-only (get-contract-admin)
  CONTRACT-ADMIN
)

;; Return a human-readable label for a phase constant
(define-read-only (get-phase-label (phase uint))
  (if (is-eq phase PHASE-DRAFT)          "Draft"
  (if (is-eq phase PHASE-FACULTY-REVIEW) "Faculty Review"
  (if (is-eq phase PHASE-STUDENT-REVIEW) "Student Review"
  (if (is-eq phase PHASE-FINAL-APPROVAL) "Final Approval"
  (if (is-eq phase PHASE-ENACTED)        "Enacted"
  (if (is-eq phase PHASE-REJECTED)       "Rejected"
    "Unknown"))))))
)

;; Return whether the faculty quorum conditions are currently met for a policy
(define-read-only (check-faculty-quorum (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy (ok (faculty-quorum-met
                  (get faculty-votes-for policy)
                  (get faculty-votes-against policy)))
    ERR-POLICY-NOT-FOUND
  )
)
