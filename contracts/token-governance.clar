;; Token Governance Contract - Manages governance tokens and reputation system
;; This contract handles token distribution, voting weight calculation, and reputation scoring

;; Token definition
(define-fungible-token governance-token)

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INSUFFICIENT_BALANCE (err u201))
(define-constant ERR_INVALID_AMOUNT (err u202))
(define-constant ERR_USER_NOT_FOUND (err u203))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u204))
(define-constant ERR_INVALID_REPUTATION_SCORE (err u205))
(define-constant ERR_TOKEN_TRANSFER_FAILED (err u206))
(define-constant ERR_ALREADY_CLAIMED (err u207))
(define-constant ERR_STAKING_PERIOD_ACTIVE (err u208))
(define-constant ERR_NO_TOKENS_TO_UNSTAKE (err u209))
(define-constant ERR_INVALID_MODERATOR_ACTION (err u210))

;; Token and reputation parameters
(define-constant INITIAL_TOKEN_ALLOCATION u100000000) ;; 100 tokens with 6 decimals
(define-constant VOTING_REWARD_AMOUNT u1000000) ;; 1 token reward
(define-constant ACCURACY_BONUS_AMOUNT u2000000) ;; 2 token bonus
(define-constant MISINFORMATION_PENALTY u5000000) ;; 5 token penalty
(define-constant MIN_REPUTATION_SCORE u0)
(define-constant MAX_REPUTATION_SCORE u1000)
(define-constant INITIAL_REPUTATION_SCORE u500)
(define-constant MIN_VOTING_WEIGHT u1)
(define-constant MAX_VOTING_WEIGHT u10)
(define-constant MIN_MODERATOR_REPUTATION u750)
(define-constant STAKING_PERIOD u2880) ;; ~20 days in blocks
(define-constant MIN_STAKE_FOR_VOTING u10000000) ;; 10 tokens minimum

;; Data structures
(define-map user-balances
    principal
    {
        total-tokens: uint,
        staked-tokens: uint,
        available-tokens: uint,
        reputation-score: uint,
        accuracy-streak: uint,
        votes-cast: uint,
        correct-votes: uint,
        last-activity-block: uint,
        moderator-status: bool
    }
)

(define-map staking-records
    principal
    {
        staked-amount: uint,
        stake-block: uint,
        unstake-block: uint,
        reward-accumulated: uint
    }
)

(define-map voting-rewards
    { user: principal, article-id: uint }
    {
        reward-amount: uint,
        claimed: bool,
        reward-block: uint
    }
)

(define-map reputation-history
    { user: principal, block: uint }
    {
        old-score: uint,
        new-score: uint,
        reason: (string-ascii 100)
    }
)

(define-map user-claims
    principal
    bool
)

;; Data variables
(define-data-var total-supply uint u0)
(define-data-var total-staked uint u0)
(define-data-var total-users uint u0)
(define-data-var reward-pool uint u0)
(define-data-var moderator-count uint u0)

;; Authorization functions
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-moderator (user principal))
    (match (map-get? user-balances user)
        user-data (get moderator-status user-data)
        false
    )
)

;; Utility functions
(define-private (calculate-voting-weight (tokens uint) (reputation uint))
    (let
        (
            (token-weight (if (>= tokens MIN_STAKE_FOR_VOTING) 
                            (+ MIN_VOTING_WEIGHT (/ tokens u10000000))
                            u0))
            (reputation-multiplier (/ reputation u100))
        )
        (if (> token-weight MAX_VOTING_WEIGHT)
            MAX_VOTING_WEIGHT
            (if (> reputation-multiplier u0)
                (+ token-weight (/ reputation-multiplier u2))
                token-weight
            )
        )
    )
)

(define-private (update-reputation (user principal) (score-change int) (reason (string-ascii 100)))
    (let
        (
            (user-data (unwrap-panic (map-get? user-balances user)))
            (current-score (get reputation-score user-data))
            (new-score 
                (if (> score-change 0)
                    (if (> (+ current-score (to-uint score-change)) MAX_REPUTATION_SCORE)
                        MAX_REPUTATION_SCORE
                        (+ current-score (to-uint score-change))
                    )
                    (if (> current-score (to-uint (- 0 score-change)))
                        (- current-score (to-uint (- 0 score-change)))
                        MIN_REPUTATION_SCORE
                    )
                )
            )
        )
        
        ;; Update user reputation
        (map-set user-balances user
            (merge user-data {
                reputation-score: new-score,
                moderator-status: (>= new-score MIN_MODERATOR_REPUTATION)
            })
        )
        
        ;; Record reputation change
        (map-set reputation-history
            { user: user, block: stacks-block-height }
            {
                old-score: current-score,
                new-score: new-score,
                reason: reason
            }
        )
        
        new-score
    )
)

;; Public functions for token management
(define-public (claim-initial-tokens)
    (let
        (
            (user tx-sender)
        )
        (asserts! (is-none (map-get? user-claims user)) ERR_ALREADY_CLAIMED)
        
        ;; Mint initial tokens
        (try! (ft-mint? governance-token INITIAL_TOKEN_ALLOCATION user))
        
        ;; Initialize user data
        (map-set user-balances user
            {
                total-tokens: INITIAL_TOKEN_ALLOCATION,
                staked-tokens: u0,
                available-tokens: INITIAL_TOKEN_ALLOCATION,
                reputation-score: INITIAL_REPUTATION_SCORE,
                accuracy-streak: u0,
                votes-cast: u0,
                correct-votes: u0,
                last-activity-block: stacks-block-height,
                moderator-status: false
            }
        )
        
        ;; Mark as claimed
        (map-set user-claims user true)
        
        ;; Update totals
        (var-set total-supply (+ (var-get total-supply) INITIAL_TOKEN_ALLOCATION))
        (var-set total-users (+ (var-get total-users) u1))
        
        (ok INITIAL_TOKEN_ALLOCATION)
    )
)

(define-public (stake-tokens (amount uint))
    (let
        (
            (user tx-sender)
            (user-data (unwrap! (map-get? user-balances user) ERR_USER_NOT_FOUND))
            (available-tokens (get available-tokens user-data))
        )
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= available-tokens amount) ERR_INSUFFICIENT_BALANCE)
        
        ;; Update user balances
        (map-set user-balances user
            (merge user-data {
                staked-tokens: (+ (get staked-tokens user-data) amount),
                available-tokens: (- available-tokens amount)
            })
        )
        
        ;; Create staking record
        (map-set staking-records user
            {
                staked-amount: amount,
                stake-block: stacks-block-height,
                unstake-block: u0,
                reward-accumulated: u0
            }
        )
        
        ;; Update total staked
        (var-set total-staked (+ (var-get total-staked) amount))
        
        (ok amount)
    )
)

(define-public (unstake-tokens (amount uint))
    (let
        (
            (user tx-sender)
            (user-data (unwrap! (map-get? user-balances user) ERR_USER_NOT_FOUND))
            (staking-record (unwrap! (map-get? staking-records user) ERR_NO_TOKENS_TO_UNSTAKE))
            (staked-tokens (get staked-tokens user-data))
        )
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= staked-tokens amount) ERR_INSUFFICIENT_BALANCE)
        (asserts! (> stacks-block-height (+ (get stake-block staking-record) STAKING_PERIOD)) ERR_STAKING_PERIOD_ACTIVE)
        
        ;; Update user balances
        (map-set user-balances user
            (merge user-data {
                staked-tokens: (- staked-tokens amount),
                available-tokens: (+ (get available-tokens user-data) amount)
            })
        )
        
        ;; Update staking record
        (map-set staking-records user
            (merge staking-record {
                staked-amount: (- (get staked-amount staking-record) amount),
                unstake-block: stacks-block-height
            })
        )
        
        ;; Update total staked
        (var-set total-staked (- (var-get total-staked) amount))
        
        (ok amount)
    )
)

(define-public (record-vote-outcome (user principal) (article-id uint) (was-correct bool))
    (let
        (
            (user-data (unwrap! (map-get? user-balances user) ERR_USER_NOT_FOUND))
            (votes-cast (get votes-cast user-data))
            (correct-votes (get correct-votes user-data))
            (accuracy-streak (get accuracy-streak user-data))
        )
        ;; Only contract owner or moderators can record outcomes
        (asserts! (or (is-contract-owner) (is-moderator tx-sender)) ERR_UNAUTHORIZED)
        
        ;; Update voting statistics
        (map-set user-balances user
            (merge user-data {
                votes-cast: (+ votes-cast u1),
                correct-votes: (if was-correct (+ correct-votes u1) correct-votes),
                accuracy-streak: (if was-correct (+ accuracy-streak u1) u0),
                last-activity-block: stacks-block-height
            })
        )
        
        ;; Calculate and apply reputation change
        (let
            (
                (reputation-change 
                    (if was-correct 
                        (if (> accuracy-streak u4) 20 10) ;; Bonus for streak
                        -15 ;; Penalty for incorrect vote
                    )
                )
                (reward-amount
                    (if was-correct
                        (+ VOTING_REWARD_AMOUNT 
                            (if (> accuracy-streak u4) ACCURACY_BONUS_AMOUNT u0)
                        )
                        u0
                    )
                )
            )
            
            ;; Update reputation
            (update-reputation user reputation-change 
                (if was-correct "Correct vote" "Incorrect vote")
            )
            
            ;; Record reward if applicable
            (if (> reward-amount u0)
                (begin
                    (map-set voting-rewards
                        { user: user, article-id: article-id }
                        {
                            reward-amount: reward-amount,
                            claimed: false,
                            reward-block: stacks-block-height
                        }
                    )
                    (var-set reward-pool (+ (var-get reward-pool) reward-amount))
                )
                true
            )
        )
        
        (ok was-correct)
    )
)

(define-public (claim-voting-reward (article-id uint))
    (let
        (
            (user tx-sender)
            (reward-data (unwrap! (map-get? voting-rewards { user: user, article-id: article-id }) ERR_USER_NOT_FOUND))
            (user-data (unwrap! (map-get? user-balances user) ERR_USER_NOT_FOUND))
        )
        (asserts! (not (get claimed reward-data)) ERR_ALREADY_CLAIMED)
        
        ;; Mint reward tokens
        (try! (ft-mint? governance-token (get reward-amount reward-data) user))
        
        ;; Update user balance
        (map-set user-balances user
            (merge user-data {
                total-tokens: (+ (get total-tokens user-data) (get reward-amount reward-data)),
                available-tokens: (+ (get available-tokens user-data) (get reward-amount reward-data))
            })
        )
        
        ;; Mark as claimed
        (map-set voting-rewards { user: user, article-id: article-id }
            (merge reward-data { claimed: true })
        )
        
        ;; Update totals
        (var-set total-supply (+ (var-get total-supply) (get reward-amount reward-data)))
        (var-set reward-pool (- (var-get reward-pool) (get reward-amount reward-data)))
        
        (ok (get reward-amount reward-data))
    )
)

(define-public (penalize-user (user principal) (penalty-amount uint) (reason (string-ascii 100)))
    (let
        (
            (user-data (unwrap! (map-get? user-balances user) ERR_USER_NOT_FOUND))
            (available-tokens (get available-tokens user-data))
        )
        ;; Only contract owner or moderators can penalize
        (asserts! (or (is-contract-owner) (is-moderator tx-sender)) ERR_UNAUTHORIZED)
        (asserts! (> penalty-amount u0) ERR_INVALID_AMOUNT)
        
        ;; Apply token penalty
        (let
            (
                (tokens-to-burn (if (> penalty-amount available-tokens) available-tokens penalty-amount))
            )
            
            ;; Burn tokens
            (try! (ft-burn? governance-token tokens-to-burn user))
            
            ;; Update user balance
            (map-set user-balances user
                (merge user-data {
                    total-tokens: (- (get total-tokens user-data) tokens-to-burn),
                    available-tokens: (- available-tokens tokens-to-burn)
                })
            )
            
            ;; Apply reputation penalty
            (update-reputation user -50 reason)
            
            ;; Update total supply
            (var-set total-supply (- (var-get total-supply) tokens-to-burn))
            
            (ok tokens-to-burn)
        )
    )
)

;; Administrative functions
(define-public (mint-tokens (recipient principal) (amount uint))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (try! (ft-mint? governance-token amount recipient))
        (var-set total-supply (+ (var-get total-supply) amount))
        
        (ok amount)
    )
)

;; Read-only functions
(define-read-only (get-balance (user principal))
    (ft-get-balance governance-token user)
)

(define-read-only (get-user-data (user principal))
    (map-get? user-balances user)
)

(define-read-only (get-voting-weight (user principal))
    (match (map-get? user-balances user)
        user-data
        (calculate-voting-weight (get staked-tokens user-data) (get reputation-score user-data))
        u0
    )
)

(define-read-only (get-staking-info (user principal))
    (map-get? staking-records user)
)

(define-read-only (get-voting-reward (user principal) (article-id uint))
    (map-get? voting-rewards { user: user, article-id: article-id })
)

(define-read-only (get-reputation-history (user principal) (block uint))
    (map-get? reputation-history { user: user, block: block })
)

(define-read-only (get-contract-stats)
    (ok {
        total-supply: (var-get total-supply),
        total-staked: (var-get total-staked),
        total-users: (var-get total-users),
        reward-pool: (var-get reward-pool),
        moderator-count: (var-get moderator-count)
    })
)

(define-read-only (get-token-name)
    (ok "FactVote Governance Token")
)

(define-read-only (get-token-symbol)
    (ok "FACT")
)

(define-read-only (get-decimals)
    (ok u6)
)

(define-read-only (get-total-supply)
    (ok (var-get total-supply))
)

(define-read-only (get-contract-owner)
    CONTRACT_OWNER
)
