# External API Contract: JLPT Vocabulary Service

Base URL:

`https://jlpt-vocabulary-api.max-ueda.workers.dev/api/v1`

## GET `/levels`

The complete response is a top-level JSON array:

```json
[
  { "level": "N1", "count": 2699 },
  { "level": "N2", "count": 1905 },
  { "level": "N3", "count": 2140 },
  { "level": "N4", "count": 668 },
  { "level": "N5", "count": 718 }
]
```

The picker must still render all five canonical levels if this endpoint is unavailable. Counts
from this endpoint are metadata only until a complete deck is saved.

## GET `/levels/{level}/words`

The response is an object:

```json
{
  "level": "N1",
  "words": [
    {
      "id": "source-id",
      "writtenForm": "現像",
      "reading": "げんぞう",
      "meaning": "developing (film)"
    }
  ]
}
```

`reading` is nullable. The mapper must preserve `null` as a nil domain reading. Source `id`,
`writtenForm`, and Japanese text are not normalized or replaced.

## Implementation contract

- Only GET requests are used by Spec 001.
- Non-success responses, invalid JSON, an empty word list, or a level mismatch are failures and
  must not replace an existing saved deck.
- Cancellation is not presented as a successful download and is handled separately from ordinary
  failure.
- The API client is injectable so tests can use a mock transport without making network requests.
