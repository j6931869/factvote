;; Article Manager Contract - Manages news articles and fact-checking votes
;; This contract handles article submissions, voting, and consensus determination

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ARTICLE_NOT_FOUND (err u101))
(define-constant ERR_ARTICLE_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_ARTICLE_DATA (err u103))
(define-constant ERR_VOTING_PERIOD_ENDED (err u104))
(define-constant ERR_VOTING_PERIOD_ACTIVE (err u105))
(define-constant ERR_ALREADY_VOTED (err u106))
(define-constant ERR_INSUFFICIENT_STAKE (err u107))
(define-constant ERR_INVALID_VOTE (err u108))
(define-constant ERR_ARTICLE_NOT_PENDING (err u109))
(define-constant ERR_INSUFFICIENT_VOTES (err u110))

;; Article status constants
(define-constant STATUS_PENDING u0)
(define-constant STATUS_VERIFIED u1)
(define-constant STATUS_DISPUTED u2)
(define-constant STATUS_FALSE u3)
(define-constant STATUS_EXPIRED u4)

;; Vote type constants
(define-constant VOTE_TRUE u1)
(define-constant VOTE_FALSE u2)
(define-constant VOTE_DISPUTED u3)

;; System parameters
(define-constant MIN_STAKE_AMOUNT u1000000) ;; 1 STX minimum stake
(define-constant VOTING_PERIOD u1440) ;; ~10 days in blocks
(define-constant MIN_VOTES_REQUIRED u3)
(define-constant CONSENSUS_THRESHOLD u66) ;; 66% majority required
(define-constant MAX_ARTICLE_TITLE_LENGTH u200)
(define-constant MAX_ARTICLE_URL_LENGTH u500)
(define-constant MAX_ARTICLE_DESCRIPTION_LENGTH u1000)

;; Data structures
(define-map articles
    uint ;; article-id
    {
        title: (string-ascii 200),
        url: (string-ascii 500),
        description: (string-ascii 1000),
        submitter: principal,
        submission-block: uint,
        voting-end-block: uint,
        status: uint,
        stake-amount: uint,
        total-votes: uint,
        true-votes: uint,
        false-votes: uint,
        disputed-votes: uint
    }
)

(define-map article-votes
    { article-id: uint, voter: principal }
    {
        vote: uint,
        weight: uint,
        vote-block: uint
    }
)

(define-map user-submissions
    principal
    (list 50 uint) ;; article-ids
)

(define-map user-votes
    principal
    (list 200 uint) ;; article-ids
)

(define-map moderators
    principal
    bool
)

;; Data variables
(define-data-var next-article-id uint u1)
(define-data-var total-articles uint u0)
(define-data-var total-stakes uint u0)
(define-data-var contract-balance uint u0)

;; Authorization functions
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-moderator (user principal))
    (default-to false (map-get? moderators user))
)

;; Validation functions
(define-private (validate-article-data (title (string-ascii 200)) (url (string-ascii 500)) (description (string-ascii 1000)))
    (and
        (> (len title) u0)
        (<= (len title) MAX_ARTICLE_TITLE_LENGTH)
        (> (len url) u0)
        (<= (len url) MAX_ARTICLE_URL_LENGTH)
        (> (len description) u0)
        (<= (len description) MAX_ARTICLE_DESCRIPTION_LENGTH)
    )
)

(define-private (is-valid-vote (vote uint))
    (or (is-eq vote VOTE_TRUE) (is-eq vote VOTE_FALSE) (is-eq vote VOTE_DISPUTED))
)

(define-private (is-voting-active (article-id uint))
    (match (map-get? articles article-id)
        article
        (and
            (is-eq (get status article) STATUS_PENDING)
            (<= stacks-block-height (get voting-end-block article))
        )
        false
    )
)

(define-private (has-user-voted (article-id uint) (voter principal))
    (is-some (map-get? article-votes { article-id: article-id, voter: voter }))
)

;; Public functions for article management
(define-public (submit-article
    (title (string-ascii 200))
    (url (string-ascii 500))
    (description (string-ascii 1000))
    (stake-amount uint)
)
    (let
        (
            (article-id (var-get next-article-id))
            (submitter tx-sender)
            (current-block stacks-block-height)
            (voting-end-block (+ current-block VOTING_PERIOD))
        )
        (asserts! (validate-article-data title url description) ERR_INVALID_ARTICLE_DATA)
        (asserts! (>= stake-amount MIN_STAKE_AMOUNT) ERR_INSUFFICIENT_STAKE)
        
        ;; Transfer stake to contract
        (try! (stx-transfer? stake-amount submitter (as-contract tx-sender)))
        
        ;; Store article data
        (map-set articles article-id
            {
                title: title,
                url: url,
                description: description,
                submitter: submitter,
                submission-block: current-block,
                voting-end-block: voting-end-block,
                status: STATUS_PENDING,
                stake-amount: stake-amount,
                total-votes: u0,
                true-votes: u0,
                false-votes: u0,
                disputed-votes: u0
            }
        )
        
        ;; Update user submissions list
        (map-set user-submissions submitter
            (unwrap-panic (as-max-len? (append (default-to (list) (map-get? user-submissions submitter)) article-id) u50))
        )
        
        ;; Update counters
        (var-set next-article-id (+ article-id u1))
        (var-set total-articles (+ (var-get total-articles) u1))
        (var-set total-stakes (+ (var-get total-stakes) stake-amount))
        (var-set contract-balance (+ (var-get contract-balance) stake-amount))
        
        (ok article-id)
    )
)

(define-public (vote-on-article (article-id uint) (vote uint) (vote-weight uint))
    (let
        (
            (voter tx-sender)
            (article (unwrap! (map-get? articles article-id) ERR_ARTICLE_NOT_FOUND))
            (current-votes (get total-votes article))
            (new-total-votes (+ current-votes u1))
        )
        (asserts! (is-voting-active article-id) ERR_VOTING_PERIOD_ENDED)
        (asserts! (is-valid-vote vote) ERR_INVALID_VOTE)
        (asserts! (not (has-user-voted article-id voter)) ERR_ALREADY_VOTED)
        (asserts! (> vote-weight u0) ERR_INVALID_VOTE)
        
        ;; Record the vote
        (map-set article-votes
            { article-id: article-id, voter: voter }
            {
                vote: vote,
                weight: vote-weight,
                vote-block: stacks-block-height
            }
        )
        
        ;; Update article vote counts
        (map-set articles article-id
            (merge article {
                total-votes: new-total-votes,
                true-votes: (if (is-eq vote VOTE_TRUE) (+ (get true-votes article) vote-weight) (get true-votes article)),
                false-votes: (if (is-eq vote VOTE_FALSE) (+ (get false-votes article) vote-weight) (get false-votes article)),
                disputed-votes: (if (is-eq vote VOTE_DISPUTED) (+ (get disputed-votes article) vote-weight) (get disputed-votes article))
            })
        )
        
        ;; Update user votes list
        (map-set user-votes voter
            (unwrap-panic (as-max-len? (append (default-to (list) (map-get? user-votes voter)) article-id) u200))
        )
        
        (ok true)
    )
)

(define-public (finalize-article (article-id uint))
    (let
        (
            (article (unwrap! (map-get? articles article-id) ERR_ARTICLE_NOT_FOUND))
            (total-weighted-votes (+ (get true-votes article) (get false-votes article) (get disputed-votes article)))
            (true-percentage (if (> total-weighted-votes u0) (/ (* (get true-votes article) u100) total-weighted-votes) u0))
            (false-percentage (if (> total-weighted-votes u0) (/ (* (get false-votes article) u100) total-weighted-votes) u0))
            (disputed-percentage (if (> total-weighted-votes u0) (/ (* (get disputed-votes article) u100) total-weighted-votes) u0))
        )
        (asserts! (is-eq (get status article) STATUS_PENDING) ERR_ARTICLE_NOT_PENDING)
        (asserts! (>= (get total-votes article) MIN_VOTES_REQUIRED) ERR_INSUFFICIENT_VOTES)
        
        ;; Determine final status based on voting results
        (let
            (
                (new-status
                    (if (>= true-percentage CONSENSUS_THRESHOLD)
                        STATUS_VERIFIED
                        (if (>= false-percentage CONSENSUS_THRESHOLD)
                            STATUS_FALSE
                            (if (>= disputed-percentage CONSENSUS_THRESHOLD)
                                STATUS_DISPUTED
                                (if (> stacks-block-height (get voting-end-block article))
                                    STATUS_EXPIRED
                                    STATUS_DISPUTED
                                )
                            )
                        )
                    )
                )
            )
            
            ;; Update article status
            (map-set articles article-id
                (merge article { status: new-status })
            )
            
            ;; Handle stake based on result
            (if (is-eq new-status STATUS_FALSE)
                ;; Burn stake for false articles
                (var-set contract-balance (- (var-get contract-balance) (get stake-amount article)))
                ;; Return stake for other outcomes
                (try! (as-contract (stx-transfer? (get stake-amount article) tx-sender (get submitter article))))
            )
            
            (ok new-status)
        )
    )
)

(define-public (moderate-article (article-id uint) (new-status uint))
    (let
        (
            (article (unwrap! (map-get? articles article-id) ERR_ARTICLE_NOT_FOUND))
        )
        (asserts! (or (is-contract-owner) (is-moderator tx-sender)) ERR_UNAUTHORIZED)
        (asserts! (<= new-status STATUS_EXPIRED) ERR_INVALID_VOTE)
        
        ;; Update article status
        (map-set articles article-id
            (merge article { status: new-status })
        )
        
        (ok true)
    )
)

;; Administrative functions
(define-public (add-moderator (moderator principal))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
        (map-set moderators moderator true)
        (ok true)
    )
)

(define-public (remove-moderator (moderator principal))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
        (map-delete moderators moderator)
        (ok true)
    )
)

(define-public (withdraw-contract-balance (amount uint))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
        (asserts! (<= amount (var-get contract-balance)) ERR_INSUFFICIENT_STAKE)
        
        (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
        (var-set contract-balance (- (var-get contract-balance) amount))
        
        (ok amount)
    )
)

;; Read-only functions
(define-read-only (get-article (article-id uint))
    (map-get? articles article-id)
)

(define-read-only (get-article-vote (article-id uint) (voter principal))
    (map-get? article-votes { article-id: article-id, voter: voter })
)

(define-read-only (get-article-stats (article-id uint))
    (match (map-get? articles article-id)
        article
        (let
            (
                (total-weighted-votes (+ (get true-votes article) (get false-votes article) (get disputed-votes article)))
            )
            (ok {
                total-votes: (get total-votes article),
                total-weighted-votes: total-weighted-votes,
                true-percentage: (if (> total-weighted-votes u0) (/ (* (get true-votes article) u100) total-weighted-votes) u0),
                false-percentage: (if (> total-weighted-votes u0) (/ (* (get false-votes article) u100) total-weighted-votes) u0),
                disputed-percentage: (if (> total-weighted-votes u0) (/ (* (get disputed-votes article) u100) total-weighted-votes) u0),
                voting-active: (is-voting-active article-id),
                status: (get status article)
            })
        )
        ERR_ARTICLE_NOT_FOUND
    )
)

(define-read-only (get-user-submissions (user principal))
    (default-to (list) (map-get? user-submissions user))
)

(define-read-only (get-user-votes (user principal))
    (default-to (list) (map-get? user-votes user))
)

(define-read-only (get-contract-stats)
    (ok {
        total-articles: (var-get total-articles),
        total-stakes: (var-get total-stakes),
        contract-balance: (var-get contract-balance),
        next-article-id: (var-get next-article-id),
        min-stake-amount: MIN_STAKE_AMOUNT,
        voting-period: VOTING_PERIOD,
        consensus-threshold: CONSENSUS_THRESHOLD
    })
)

(define-read-only (is-user-moderator (user principal))
    (default-to false (map-get? moderators user))
)

(define-read-only (get-contract-owner)
    CONTRACT_OWNER
)
