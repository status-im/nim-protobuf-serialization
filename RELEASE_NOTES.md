# Unreleased

- Added opt-in decoding work limits: `maxDecodeFields`, `maxItems`, and shared
  `DecodeLimits`. Import `results` explicitly to construct optional limit values.
- Custom extension readers must accept and forward `DecodeBudget` before shared
  limits can be enabled, including extensions that only decode scalar values.
  Packed extension readers must also accept and charge `itemsLeft` when shared
  limits or `maxItems` are used. Existing extensions remain usable without limits.
- `maxItems` includes existing sequence entries and elements discarded within
  each message occurrence. Discarded counts reset across nested-message merges;
  use `maxRepeatedElements` to bound that work across the full decode.
- These limits do not bound nesting depth or individual payload allocations.
  See [decode limits](book/src/tutorials/decode-limits.md) for details and migration
  examples.
