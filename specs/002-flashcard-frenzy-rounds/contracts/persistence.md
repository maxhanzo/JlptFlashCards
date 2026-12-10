# Practice Persistence Contract

JLPTDomain defines narrow publisher-based contracts; JLPTData implements them with SwiftData;
App constructs and injects them. The operation that finalizes a session owns the session result,
attempt records, and eligible per-deck tier progression.

```text
PracticeHistoryRepository
  history(deck) -> AnyPublisher<PracticeHistory, RepositoryError>
  recordScoredAttempt(_ event) -> AnyPublisher<Void, RepositoryError>
  finalize(_ snapshot, attempts, progression) -> AnyPublisher<Void, RepositoryError>
  correct(_ correction) -> AnyPublisher<CorrectedSessionSnapshot, RepositoryError>

DeckPracticeProgressRepository
  progress(deck) -> AnyPublisher<PracticeTierProgress, RepositoryError>
```

`finalize` and `correct` are idempotent by session/attempt ID and version. Implementations use
a SwiftData transaction or equivalent serialized write. If a write fails, return
`RepositoryError.persistence` with its cause, do not advance tier, and leave retryable data
identified by the same IDs. Cancellation maps separately to `RepositoryError.cancelled`.

Persist first/retry kind, correct/missed result, miss reason, timestamps, correction metadata,
active duration, Max Combo, result outcome, actual target, and finalization version. Do not
persist microphone audio, transcript text, or recognized strings.

For Spec 003, any persisted scored first/retry attempt counts as practice for that local day,
including one from a stopped-early session. An unanswered card caused by pause, stop, or round
deadline counts neither as a miss nor as a word attempt.
