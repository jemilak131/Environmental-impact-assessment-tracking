;; impact-assessment-manager
;; Coordinate environmental reviews, collect public comments, track mitigation commitments, 
;; ensure permit conditions, and monitor compliance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-invalid-data (err u105))

;; Assessment status options
(define-constant status-pending u0)
(define-constant status-under-review u1)
(define-constant status-public-comment u2)
(define-constant status-approved u3)
(define-constant status-denied u4)
(define-constant status-monitoring u5)

;; Compliance status options
(define-constant compliance-compliant u0)
(define-constant compliance-non-compliant u1)
(define-constant compliance-under-review u2)

;; Data Variables
(define-data-var assessment-counter uint u0)
(define-data-var comment-counter uint u0)
(define-data-var mitigation-counter uint u0)
(define-data-var permit-counter uint u0)

;; Data Maps
(define-map assessments
    uint
    {
        project-name: (string-ascii 200),
        location: (string-ascii 200),
        submitter: principal,
        submission-date: uint,
        status: uint,
        description: (string-ascii 500),
        reviewer: (optional principal),
        review-date: (optional uint)
    }
)

(define-map public-comments
    uint
    {
        assessment-id: uint,
        commenter: principal,
        comment-text: (string-ascii 1000),
        submission-date: uint,
        is-reviewed: bool
    }
)

(define-map mitigation-measures
    uint
    {
        assessment-id: uint,
        measure-description: (string-ascii 500),
        responsible-party: principal,
        deadline: uint,
        status: uint,
        completion-date: (optional uint),
        verification-notes: (string-ascii 300)
    }
)

(define-map permit-conditions
    uint
    {
        assessment-id: uint,
        condition-description: (string-ascii 500),
        compliance-status: uint,
        last-inspection: (optional uint),
        inspector: (optional principal),
        notes: (string-ascii 300)
    }
)

(define-map assessment-reviewers
    principal
    bool
)

;; Authorization Functions
(define-private (is-contract-owner)
    (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-reviewer)
    (default-to false (map-get? assessment-reviewers tx-sender))
)

;; Public Functions

;; Register a new environmental assessment
(define-public (register-assessment (project-name (string-ascii 200)) 
                                   (location (string-ascii 200))
                                   (description (string-ascii 500)))
    (let
        (
            (assessment-id (+ (var-get assessment-counter) u1))
        )
        (asserts! (> (len project-name) u0) err-invalid-data)
        (asserts! (> (len location) u0) err-invalid-data)
        (map-set assessments assessment-id
            {
                project-name: project-name,
                location: location,
                submitter: tx-sender,
                submission-date: stacks-block-height,
                status: status-pending,
                description: description,
                reviewer: none,
                review-date: none
            }
        )
        (var-set assessment-counter assessment-id)
        (ok assessment-id)
    )
)

;; Submit public comment on an assessment
(define-public (submit-public-comment (assessment-id uint) 
                                      (comment-text (string-ascii 1000)))
    (let
        (
            (comment-id (+ (var-get comment-counter) u1))
            (assessment (map-get? assessments assessment-id))
        )
        (asserts! (is-some assessment) err-not-found)
        (asserts! (> (len comment-text) u0) err-invalid-data)
        (map-set public-comments comment-id
            {
                assessment-id: assessment-id,
                commenter: tx-sender,
                comment-text: comment-text,
                submission-date: stacks-block-height,
                is-reviewed: false
            }
        )
        (var-set comment-counter comment-id)
        (ok comment-id)
    )
)

;; Add authorized reviewer
(define-public (add-reviewer (reviewer principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-set assessment-reviewers reviewer true)
        (ok true)
    )
)

;; Remove authorized reviewer
(define-public (remove-reviewer (reviewer principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-delete assessment-reviewers reviewer)
        (ok true)
    )
)

;; Update assessment status
(define-public (update-assessment-status (assessment-id uint) (new-status uint))
    (let
        (
            (assessment (unwrap! (map-get? assessments assessment-id) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-authorized-reviewer)) err-unauthorized)
        (asserts! (<= new-status status-monitoring) err-invalid-status)
        (map-set assessments assessment-id
            (merge assessment {
                status: new-status,
                reviewer: (some tx-sender),
                review-date: (some stacks-block-height)
            })
        )
        (ok true)
    )
)

;; Record mitigation measure
(define-public (record-mitigation-measure (assessment-id uint)
                                         (measure-description (string-ascii 500))
                                         (responsible-party principal)
                                         (deadline uint)
                                         (verification-notes (string-ascii 300)))
    (let
        (
            (mitigation-id (+ (var-get mitigation-counter) u1))
            (assessment (map-get? assessments assessment-id))
        )
        (asserts! (is-some assessment) err-not-found)
        (asserts! (or (is-contract-owner) (is-authorized-reviewer)) err-unauthorized)
        (asserts! (> (len measure-description) u0) err-invalid-data)
        (map-set mitigation-measures mitigation-id
            {
                assessment-id: assessment-id,
                measure-description: measure-description,
                responsible-party: responsible-party,
                deadline: deadline,
                status: status-pending,
                completion-date: none,
                verification-notes: verification-notes
            }
        )
        (var-set mitigation-counter mitigation-id)
        (ok mitigation-id)
    )
)

;; Update mitigation measure completion
(define-public (update-mitigation-completion (mitigation-id uint) 
                                            (new-status uint))
    (let
        (
            (mitigation (unwrap! (map-get? mitigation-measures mitigation-id) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-authorized-reviewer)) err-unauthorized)
        (map-set mitigation-measures mitigation-id
            (merge mitigation {
                status: new-status,
                completion-date: (some stacks-block-height)
            })
        )
        (ok true)
    )
)

;; Record permit condition
(define-public (record-permit-condition (assessment-id uint)
                                       (condition-description (string-ascii 500))
                                       (notes (string-ascii 300)))
    (let
        (
            (permit-id (+ (var-get permit-counter) u1))
            (assessment (map-get? assessments assessment-id))
        )
        (asserts! (is-some assessment) err-not-found)
        (asserts! (or (is-contract-owner) (is-authorized-reviewer)) err-unauthorized)
        (asserts! (> (len condition-description) u0) err-invalid-data)
        (map-set permit-conditions permit-id
            {
                assessment-id: assessment-id,
                condition-description: condition-description,
                compliance-status: compliance-under-review,
                last-inspection: none,
                inspector: none,
                notes: notes
            }
        )
        (var-set permit-counter permit-id)
        (ok permit-id)
    )
)

;; Update permit condition compliance
(define-public (update-permit-compliance (permit-id uint)
                                        (compliance-status uint)
                                        (notes (string-ascii 300)))
    (let
        (
            (permit (unwrap! (map-get? permit-conditions permit-id) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-authorized-reviewer)) err-unauthorized)
        (asserts! (<= compliance-status compliance-under-review) err-invalid-status)
        (map-set permit-conditions permit-id
            (merge permit {
                compliance-status: compliance-status,
                last-inspection: (some stacks-block-height),
                inspector: (some tx-sender),
                notes: notes
            })
        )
        (ok true)
    )
)

;; Mark comment as reviewed
(define-public (mark-comment-reviewed (comment-id uint))
    (let
        (
            (comment (unwrap! (map-get? public-comments comment-id) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-authorized-reviewer)) err-unauthorized)
        (map-set public-comments comment-id
            (merge comment { is-reviewed: true })
        )
        (ok true)
    )
)

;; Read-only Functions

(define-read-only (get-assessment (assessment-id uint))
    (ok (map-get? assessments assessment-id))
)

(define-read-only (get-public-comment (comment-id uint))
    (ok (map-get? public-comments comment-id))
)

(define-read-only (get-mitigation-measure (mitigation-id uint))
    (ok (map-get? mitigation-measures mitigation-id))
)

(define-read-only (get-permit-condition (permit-id uint))
    (ok (map-get? permit-conditions permit-id))
)

(define-read-only (get-assessment-counter)
    (ok (var-get assessment-counter))
)

(define-read-only (get-comment-counter)
    (ok (var-get comment-counter))
)

(define-read-only (get-mitigation-counter)
    (ok (var-get mitigation-counter))
)

(define-read-only (get-permit-counter)
    (ok (var-get permit-counter))
)

(define-read-only (is-reviewer (user principal))
    (ok (default-to false (map-get? assessment-reviewers user)))
)

(define-read-only (get-contract-owner)
    (ok contract-owner)
)

