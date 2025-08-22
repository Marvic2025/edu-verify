;; ------------------------------------------------------------
;; EduVerify - Blockchain Exam Integrity System (Clarity)
;; Roles: admin, examiners
;; Features: create exams, add questions, submit hashed answers,
;;           record results, verify on-chain - with time windows
;; ------------------------------------------------------------

;; ------------------------
;; CONSTANTS & ERROR CODES
;; ------------------------
(define-constant ERR_UNAUTHORIZED        (err u100))
(define-constant ERR_NOT_EXAMINER        (err u101))
(define-constant ERR_EXAM_NOT_FOUND      (err u102))
(define-constant ERR_OUTSIDE_WINDOW      (err u103))
(define-constant ERR_ALREADY_SUBMITTED   (err u104))
(define-constant ERR_NO_SUBMISSION       (err u105))
(define-constant ERR_INVALID_WINDOW      (err u106))

;; ------------------------
;; ADMIN / OWNERSHIP
;; ------------------------
(define-data-var admin principal tx-sender)

(define-read-only (get-admin)
  (ok (var-get admin))
)

(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
    (var-set admin new-admin)
    (ok new-admin)
  )
)

;; ------------------------
;; EXAMINER REGISTRY
;; ------------------------
(define-map examiners
  { who: principal } { active: bool }
)

(define-read-only (is-examiner (who principal))
  (match (map-get? examiners {who: who})
    examiner-data (ok (get active examiner-data))
    (ok false)
  )
)

(define-public (add-examiner (who principal))
  (begin
    (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
    (map-set examiners {who: who} {active: true})
    (ok true)
  )
)

(define-public (remove-examiner (who principal))
  (begin
    (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
    (map-set examiners {who: who} {active: false})
    (ok true)
  )
)

(define-read-only (only-examiner (who principal))
  (match (map-get? examiners {who: who})
    examiner-data (ok (is-eq (get active examiner-data) true))
    (ok false)
  )
)

;; ------------------------
;; EXAMS
;; ------------------------
(define-data-var next-exam-id uint u0)

(define-map exams
  { id: uint }
  {
    title: (string-ascii 64),
    start-height: uint,
    end-height: uint,
    created-by: principal
  }
)

(define-map question-count
  { exam-id: uint } { count: uint }
)

(define-map questions
  { exam-id: uint, qid: uint }
  { qhash: (string-ascii 100) }) ;; store hash/commitment only

;; Create a new exam (admin only)
(define-public (create-exam (title (string-ascii 64)) (start uint) (end uint))
  (let ((nid (+ (var-get next-exam-id) u1)))
    (begin
      (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
      (asserts! (< start end) ERR_INVALID_WINDOW)
      (map-set exams {id: nid}
        {
          title: title,
          start-height: start,
          end-height: end,
          created-by: tx-sender
        }
      )
      (map-set question-count {exam-id: nid} {count: u0})
      (var-set next-exam-id nid)
      (ok nid)
    )
  )
)

;; Add a question (examiner only). Returns new qid.
(define-public (add-question (exam-id uint) (qhash (string-ascii 100)))
  (let (
        (isx (match (map-get? examiners {who: tx-sender})
               examiner-data (get active examiner-data)
               false))
        (exam (map-get? exams {id: exam-id}))
      )
    (begin
      (asserts! isx ERR_NOT_EXAMINER)
      (match exam
        e
        (let (
              (qct-opt (map-get? question-count {exam-id: exam-id}))
              (current-count (match qct-opt qc (get count qc) u0))
              (new-qid (+ current-count u1))
            )
          (begin
            (map-set questions {exam-id: exam-id, qid: new-qid} {qhash: qhash})
            (map-set question-count {exam-id: exam-id} {count: new-qid})
            (ok new-qid)
          )
        )
        ERR_EXAM_NOT_FOUND
      )
    )
  )
)

;; ------------------------
;; SUBMISSIONS & RESULTS
;; ------------------------
(define-map submissions
  { exam-id: uint, student: principal }
  { answer-hash: (string-ascii 100), submitted-at: uint }
)

(define-map results
  { exam-id: uint, student: principal }
  { score: uint, recorded-by: principal, recorded-at: uint }
)

(define-read-only (get-exam (exam-id uint))
  (map-get? exams {id: exam-id})
)

(define-read-only (get-question (exam-id uint) (qid uint))
  (map-get? questions {exam-id: exam-id, qid: qid})
)

(define-read-only (get-submission (exam-id uint) (student principal))
  (map-get? submissions {exam-id: exam-id, student: student})
)

(define-read-only (get-result (exam-id uint) (student principal))
  (map-get? results {exam-id: exam-id, student: student})
)

;; Helper: check within exam window (returns response bool)
(define-read-only (within-window (exam-id uint))
  (match (map-get? exams {id: exam-id})
    e
    (ok (and (>= stacks-block-height (get start-height e))
             (<= stacks-block-height (get end-height e))))
    ERR_EXAM_NOT_FOUND
  )
)

;; Students submit a single hashed answer during the exam window
(define-public (submit-answer (exam-id uint) (ans-hash (string-ascii 100)))
  (let (
        (erec (map-get? exams {id: exam-id}))
        (existing (map-get? submissions {exam-id: exam-id, student: tx-sender}))
      )
    (begin
      (asserts! (is-none existing) ERR_ALREADY_SUBMITTED)
      (let ((e (unwrap! erec ERR_EXAM_NOT_FOUND)))
        (begin
          (asserts!
            (and (>= stacks-block-height (get start-height e))
                 (<= stacks-block-height (get end-height e)))
            ERR_OUTSIDE_WINDOW)
          (map-set submissions {exam-id: exam-id, student: tx-sender}
            { answer-hash: ans-hash, submitted-at: stacks-block-height })
          (ok true)
        )
      )
    )
  )
)

;; Examiners record a final score (requires a submission exists)
(define-public (record-result (exam-id uint) (student principal) (score uint))
  (let (
        (isx (match (map-get? examiners {who: tx-sender})
               examiner-data (get active examiner-data)
               false))
        (sub  (map-get? submissions {exam-id: exam-id, student: student}))
      )
    (begin
      (asserts! isx ERR_NOT_EXAMINER)
      (let ((submission (unwrap! sub ERR_NO_SUBMISSION)))
        (begin
          (map-set results {exam-id: exam-id, student: student}
            { score: score, recorded-by: tx-sender, recorded-at: stacks-block-height })
          (ok true)
        )
      )
    )
  )
)

;; Public verification helper: returns (ok true) if result exists for (exam-id, student)
(define-read-only (verify-result-exists (exam-id uint) (student principal))
  (match (map-get? results {exam-id: exam-id, student: student})
    result-data (ok true)
    (ok false)
  )
)

;; Convenience: total questions in an exam
(define-read-only (get-question-count (exam-id uint))
  (match (map-get? question-count {exam-id: exam-id})
    qc (ok (get count qc))
    (ok u0)
  )
)
