# Limiting decoding work

Input-size limits alone do not bound the number of protobuf fields or repeated
elements the decoder processes. Decoding is unlimited by default; use message
annotations, a call-site budget, or both to bound this work.

```nim
import protobuf_serialization, results

type
  Entry {.proto3, maxDecodeFields: 32.} = object
    name {.fieldNumber: 1.}: string
    payload {.fieldNumber: 2.}: seq[byte]

  Batch {.proto3.} = object
    entries {.fieldNumber: 1, maxItems: 1000.}: seq[Entry]
    labels {.fieldNumber: 2, maxItems: 100.}: seq[string]

let batch = Protobuf.decode(encoded, Batch,
  limits = DecodeLimits(
    maxFields: Opt.some(10_000),
    maxRepeatedElements: Opt.some(2_000),
  ))
```

- `maxDecodeFields` counts every wire field in each message occurrence, including
  unknown fields, duplicate singular fields, and mismatched wire types. Packed
  fields count as one field; their elements have a separate allowance.
- `maxItems` counts repeated elements across packed and unpacked occurrences in
  the same message, including values discarded by closed-enum extensions.
  Existing sequence entries also use the allowance, including values retained
  from earlier merged occurrences of a nested message. Discarded-element counts
  reset for each nested message occurrence. Use `maxRepeatedElements` to bound
  all repeated-element work across merges, including discarded packed elements.
  The annotation is rejected on scalar fields, oneof members, and `seq[byte]`
  (`bytes`, not a repeated field).
- `DecodeLimits.maxFields` and `maxRepeatedElements` share their allowances across
  the entire decode, including nested, optional, and oneof messages. Each
  repeated message consumes one element in addition to its nested work.
- Absent limits are unlimited. Zero allows no work of that kind; an empty packed
  field has no repeated elements. Negative limits are rejected.

Exhaustion raises `ProtobufLimitError`, a subtype of `ProtobufReadError`, before
reading the excess field header or decoding the excess repeated element. A
failed read can leave a partially populated destination and consumed budget;
there is no rollback. These work limits complement input-size limits: a single
string, byte field, or packed payload may still require a large allocation.
Nesting depth is not limited. Nested messages copy their payloads and use the
call stack; deeply nested input can exhaust resources even with field limits.
A separate nesting-depth limit remains future work.

A reader owns its budget for its lifetime. To share an allowance across separate
calls, pass the same `newDecodeBudget(limits)` result as `budget = budget` to
`decode` or `ProtobufReader.init`. Each `decode`, reader `readValue`, or public
`readFieldInto` call for a nested message starts independent message-local
accounting, including calls made inside an extension; only the shared field and
repeated-element allowances carry over.

## Custom extensions

The decoder charges a field before invoking an extension. Extensions used with
shared limits must accept a final `budget: DecodeBudget` argument in
`readFieldInto` and forward it to any nested protobuf decoding. A nil budget
means unlimited decoding. For example:

```nim
proc readFieldInto(stream: InputStream, value: var WrappedMessage,
                   header: FieldHeader, ProtoType: type ProtobufExt,
                   budget: DecodeBudget = nil): bool =
  stream.readFieldInto(value.inner, header, pbytes, budget)
```

Legacy extension overloads are rejected when a shared budget is active.
An extension can also call
`Protobuf.decode(bytes, Message, budget = budget)`. It must not start a fresh
budget or omit the argument. Built-in `PBOption`, `Opt`, enum, and generated
`extensionDefaults` sequence readers forward the budget.

For an unpacked repeated field, the decoder charges one element before calling
the extension; its reader must process at most one element per call. Because
extensions determine their own wire representation, even a rejected unpacked
extension occurrence uses an element allowance.

Packed extensions must add `budget: DecodeBudget, itemsLeft: var int` arguments
to `readFieldPackedInto`. `itemsLeft` is the remaining per-field allowance shared
across occurrences; `-1` means unlimited. Use the budget-aware helper to charge
before each element, even if the extension later discards the value:

```nim
proc readFieldPackedInto(stream: InputStream, value: var seq[WrappedInt],
                         header: FieldHeader, ProtoType: type ProtobufExt,
                         budget: DecodeBudget, itemsLeft: var int): bool =
  readFieldPackedIntoIt(stream, header, pint32, budget, itemsLeft):
    value.add WrappedInt(value: it)
```

Custom packed loops can call `budget.consumeRepeatedElement(itemsLeft)` before
each element instead. Legacy packed extensions are rejected before invocation
when either a shared budget or `maxItems` is active. Legacy extensions remain
usable without limits. Extension implementations are responsible for honoring
these contracts; the library cannot bound arbitrary work in custom callbacks.
